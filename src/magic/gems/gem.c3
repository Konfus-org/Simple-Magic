<* One loaded gem: its library, its description, and how it reloads. *>
module magic::gems;
import std::os, magic::app;

struct Gem
{
	DylibHandle lib;
	Desc desc;
	String path;        // The file the gem came from. Owned.
	String loaded_from; // With hot reload, the numbered copy actually opened. Owned.
	void* base;         // Where the library is mapped: what the sweep before unmapping looks for.
	FileWatch watch;
	App* owner;
}

<*
 Give the gem a fresh library from its file. A gem that can only be warm
 reloaded, or that other gems require, gets a warm reload of the whole app at
 the end of the frame; any other gem is hot reloaded on the spot, unless a
 warm reload is already due.

 @param [&inout] self
 @return "how the gem is being reloaded"
*>
fn ReloadKind Gem.reload(&self) => @pool()
{
	App* app = self.owner;
	// A warm reload already due reloads this gem too.
	if (app.state == RELOADING) return WARM;

	if (self.desc.reload == WARM)
	{
		app.request_warm_reload(string::tformat("gem '%s' can only be warm reloaded", self.desc.name));
		return WARM;
	}
	// A gem another loaded gem requires is warm reloaded too: that gem may be
	// holding on to anything this one gave it.
	Gem* dependent = app.gems.required_by(self);
	if (dependent)
	{
		app.request_warm_reload(string::tformat("gem '%s' is required by '%s'", self.desc.name, dependent.desc.name));
		return WARM;
	}
	self.hot_reload();
	return HOT;
}

<* @param [&in] self *>
fn bool Gem.is_loaded(&self) => (void*)self.lib != null;

module magic::gems @private;
import std::io, std::os, std::collections::list;
import magic::app, magic::log, magic::memory, magic::library;

excuse NOT_A_GEM, WRONG_ABI;

<*
 Swap the gem's library while the app runs: a full unload and load, with
 on_reload and on_reloaded around it to carry state across.

 @param [&inout] self
*>
fn void Gem.hot_reload(&self)
{
	List{char} state;
	state.init(memory::allocator(DYNAMIC_LIBRARY), 0);
	defer state.free();

	if (self.is_loaded())
	{
		if (self.desc.hooks.on_reload) self.desc.hooks.on_reload(self.owner, &state);
		if (self.desc.hooks.on_unload) self.desc.hooks.on_unload(self.owner);
		self.unbind();
		self.sweep();
		self.close_lib();
	}

	if (catch self.open_lib())
	{
		log::error("Gem '%s' did not reload and is now unloaded. What it implemented is back to the defaults.", self.path);
		return;
	}
	if (catch self.read_desc())
	{
		self.close_lib();
		log::error("Gem '%s' reopened but did not attach, and is now unloaded.", self.path);
		return;
	}

	self.bind();
	if (self.desc.hooks.on_load) self.desc.hooks.on_load(self.owner);
	if (self.desc.hooks.on_reloaded) self.desc.hooks.on_reloaded(self.owner, &state);
	log::info("Hot reloaded gem '%s' %s by %s.", self.desc.name, self.desc.version, self.desc.author);
}

<*
 Run the gem's on_unload, take everything it implemented or left registered back,
 and free it.

 @param [&inout] self : "freed: not to be used afterwards"
*>
fn void Gem.unload(&self)
{
	if (self.is_loaded())
	{
		log::info("Unloading gem '%s' %s by %s.", self.desc.name, self.desc.version, self.desc.author);
		if (self.desc.hooks.on_unload) self.desc.hooks.on_unload(self.owner);
		self.unbind();
		self.sweep();
	}
	self.free();
}

<* @param [&inout] self : "freed: not to be used afterwards" *>
fn void Gem.free(&self)
{
	Allocator allocator = memory::allocator(DYNAMIC_LIBRARY);
	self.close_lib();
	self.path.free(allocator);
	alloc::free(allocator, self);
}

<*
 @param [&inout] self
 @return? io::FILE_NOT_FOUND, os::dlopen_try!
*>
fn void? Gem.open_lib(&self) => @pool()
{
	String opened = self.path;
	$if HOT_RELOAD:
		// Opened from a numbered copy, so the original can be rebuilt while it is loaded.
		opened = string::tformat("%s.%d.tmp", self.path, self.owner.gems.copies++);
		if (!self.owner.platform.copy_file(self.path, opened)) return io::FILE_NOT_FOUND~;
	$endif

	// Stamped before opening: a rebuild landing after this is a change to pick up.
	self.watch = { .seen = self.owner.platform.modified_time(self.path) };
	self.lib = os::dlopen_try(opened.zstr_tcopy(), { .resolve_now = true })!;
	$if HOT_RELOAD:
		self.loaded_from = opened.copy(memory::allocator(DYNAMIC_LIBRARY));
	$endif
}

<* @param [&inout] self *>
fn void Gem.close_lib(&self)
{
	if (self.is_loaded()) self.lib.close();
	self.lib = {};
	self.desc = {};
	self.base = null;
	$if HOT_RELOAD:
		if (self.loaded_from)
		{
			self.owner.platform.delete_file(self.loaded_from);
			self.loaded_from.free(memory::allocator(DYNAMIC_LIBRARY));
			self.loaded_from = {};
		}
	$endif
}

<*
 @param [&inout] self
 @return? NOT_A_GEM, WRONG_ABI
*>
fn void? Gem.read_desc(&self)
{
	void*? describe_export = os::dlsym_try(self.lib, ENTRY_POINT);
	if (catch describe_export)
	{
		log::error("'%s' is not a gem: no %s export.", self.path, ENTRY_POINT);
		return NOT_A_GEM~;
	}
	self.base = library::base_of(describe_export);
	Desc* desc = (Desc*)((DescribeFn)describe_export)();
	if (!desc)
	{
		log::error("'%s' is not a gem: %s described nothing.", self.path, ENTRY_POINT);
		return NOT_A_GEM~;
	}
	// Checked before any other field is read: a different ABI is a different layout.
	if (desc.abi_version != ABI_VERSION)
	{
		log::error("Gem '%s' was built against gem ABI %d, this engine speaks %d.", self.path, desc.abi_version, ABI_VERSION);
		return WRONG_ABI~;
	}
	self.desc = *desc;

	// Before the gem's code runs at all, its copy of the core joins the host's ambient state.
	Host bindings = host();
	self.desc.bind_host(&bindings);
}

<* @param [&in] self *>
fn void Gem.activate(&self)
{
	self.bind();
	if (self.desc.hooks.on_load) self.desc.hooks.on_load(self.owner);
	log::info("Loaded gem '%s' %s by %s.", self.desc.name, self.desc.version, self.desc.author);
}

<* @param [&in] self *>
fn void Gem.bind(&self)
{
	foreach (impl : self.desc.impls)
	{
		ApiFn*? entry = self.owner.apis.find(impl.name);
		if (catch entry)
		{
			log::warn("Gem '%s' implements '%s', which no registered Api has.", self.desc.name, impl.name);
			continue;
		}
		void* bound = *entry.address;
		if (bound && bound != entry.fallback && bound != impl.address)
		{
			log::warn("Gem '%s' is taking over '%s' from another provider.", self.desc.name, impl.name);
		}
		*entry.address = impl.address;
	}
}

<*
 Every Api function still pointing into this gem goes back to its fallback.

 @param [&in] self
*>
fn void Gem.unbind(&self)
{
	foreach (impl : self.desc.impls)
	{
		if (try entry = self.owner.apis.find(impl.name))
		{
			if (*entry.address == impl.address) *entry.address = entry.fallback;
		}
	}
}

<*
 The safety net before the library goes: anything the gem left registered that
 still points into its code would be a call into unmapped memory. Dropped,
 and the gem named, so it can be fixed to clean up in on_unload.

 @param [&in] self
*>
fn void Gem.sweep(&self)
{
	if (!self.base) return;
	App* app = self.owner;
	sz dropped = app.log.forget_library(self.base)
		+ app.events.forget_library(self.base)
		+ app.cmds.forget_library(self.base)
		+ app.apis.reset_in_library(self.base);
	if (dropped)
	{
		log::warn("Gem '%s' left %d callback(s) registered after on_unload; they were dropped before it was unmapped.",
			self.desc.name, dropped);
	}
}
