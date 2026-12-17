<*
 Loading, reloading and unloading gems, and watching their files.

 The app owns a `GemLoader`. With hot reload on (debug builds, or the
 MAGIC_HOT_RELOAD_GEMS feature), gems are opened from numbered copies, so the
 originals can be rebuilt while the app runs, and the loader's `GemWatcher`
 reloads any gem whose file changes. The app pumps it once a frame.
*>
module magic::gems;
import std::io, std::os, std::collections::list;
import magic, magic::app, magic::log, magic::memory, magic::platform;

const String SHARED_LIB_EXT = env::WIN32 ? ".dll" : env::DARWIN ? ".dylib" : ".so";
$featdef MAGIC_HOT_RELOAD_GEMS;
<* Gems open from numbered copies and are watched: in debug builds, or with MAGIC_HOT_RELOAD_GEMS. *>
const bool HOT_RELOAD = env::COMPILER_SAFE_MODE || $feat(MAGIC_HOT_RELOAD_GEMS);

<* What the watcher last saw of one file. *>
struct FileWatch
{
	long seen;            // The stamp of the file the gem was loaded from.
	long changed;         // A newer stamp, waiting to settle; 0 if none.
	Millis changed_since; // When `changed` was first seen.
}

struct Gem
{
	DylibHandle lib;
	GemDesc desc;
	String path;        // The file the gem came from. Owned.
	String loaded_from; // With hot reload, the numbered copy actually opened. Owned.
	void* base;         // Where the image is mapped: what the sweep before unmapping looks for.
	FileWatch watch;
	App* owner;
}

alias GemList = List{Gem*};

<*
 Polls the files of the loaded gems and reloads any that changed. A change is
 only acted on once the file has stayed the same for `settle_time`, so a
 build still writing the file is left to finish.
*>
struct GemWatcher
{
	bool enabled;
	Millis poll_interval;
	Millis settle_time;
	Millis next_poll;
	ModifiedTimeFn clock; // What the stamps in hand were taken with.
}

const Millis WATCH_POLL_INTERVAL = 250;
const Millis WATCH_SETTLE_TIME = 250;

<* The gems of one app. *>
struct GemLoader
{
	App* owner;
	GemList loaded;   // In load order.
	GemWatcher watcher;
	uint copies;      // Numbers the hot reload copies, so no two collide.
}

<*
 @param [&out] self
 @param [&inout] owner : "the app every gem is loaded into"
*>
fn void GemLoader.init(&self, App* owner)
{
	*self = {
		.owner = owner,
		.watcher = { .enabled = HOT_RELOAD, .poll_interval = WATCH_POLL_INTERVAL, .settle_time = WATCH_SETTLE_TIME },
	};
}

<*
 Load every gem in `folder`, standing each up only once every gem it requires
 is up. Gems whose requirements never come up are reported and dropped.

 @param [&inout] self
*>
fn void GemLoader.load_all(&self, String folder)
{
	if (!self.loaded.is_initialized()) self.loaded.init(memory::allocator(DYNAMIC_LIBRARY), 0);
	if (!folder.len) return; // No gem folder is a legitimate configuration.

	// Every candidate opened before any is stood up: what a gem requires may
	// come later in the folder.
	GemList pool;
	pool.init(memory::allocator(DYNAMIC_LIBRARY), 0);
	defer pool.free();

	@pool()
	{
		foreach (file : self.scan(folder))
		{
			if (try gem = self.open_gem(file)) pool.push(gem);
		}
	};

	for (bool took_one = true; took_one;)
	{
		took_one = false;
		foreach (i, gem : pool)
		{
			if (!gem || !self.deps_met(gem)) continue;
			pool[i] = null; // Out of the pool before on_load, which may look for it.
			took_one = true;
			gem.activate();
			self.loaded.push(gem);
		}
	}

	foreach (gem : pool)
	{
		if (!gem) continue;
		self.report_unmet_deps(gem, &pool);
		gem.free(); // Never stood up, so no on_unload is owed.
	}
}

<*
 Load one gem by path, straight through: no dependency ordering.

 @param [&inout] self
 @return? NOT_A_GEM, WRONG_ABI, io::FILE_NOT_FOUND
*>
fn Gem*? GemLoader.load(&self, String path)
{
	if (!self.loaded.is_initialized()) self.loaded.init(memory::allocator(DYNAMIC_LIBRARY), 0);
	Gem* gem = self.open_gem(path)!;
	gem.activate();
	self.loaded.push(gem);
	return gem;
}

<*
 Unload one gem and forget it.

 @param [&inout] self
 @param [&inout] gem : "freed: not to be used afterwards"
*>
fn void GemLoader.unload(&self, Gem* gem)
{
	foreach (i, loaded : self.loaded)
	{
		if (loaded != gem) continue;
		self.loaded.remove_at(i);
		break;
	}
	gem.unload();
}

<*
 Unload every gem, back to front: a gem goes while everything it requires is
 still up.

 @param [&inout] self
*>
fn void GemLoader.unload_all(&self)
{
	foreach_r (gem : self.loaded) if (gem) gem.unload();
	self.loaded.free();
}

<*
 Reload every gem. If any of them can only be warm reloaded, the app is
 asked for a warm reload instead, which reloads them all anyway.

 @param [&inout] self
 @return "how the gems are being reloaded"
*>
fn ReloadKind GemLoader.reload_all(&self)
{
	foreach (gem : self.loaded)
	{
		if (gem && self.wants_warm_reload(gem)) return self.request_warm_reload(gem);
	}
	// In load order: a gem's requirements get their new images first.
	foreach (gem : self.loaded) if (gem) gem.hot_reload();
	return HOT;
}

<*
 The loaded gem called `name`, or null if none is.

 @param [&in] self
*>
fn Gem* GemLoader.find(&self, String name)
{
	foreach (gem : self.loaded) if (gem && gem.desc.name == name) return gem;
	return null;
}

<*
 Once a frame: let the watcher look for changed gem files.

 @param [&inout] self
*>
fn void GemLoader.pump(&self, Millis now) => self.watcher.pump(self, now);

<*
 Reload every gem whose file changed and has settled, at most every
 `poll_interval`. A gem that needs a warm reload ends the pass: the whole app
 reloads at the end of the frame.

 @param [&inout] self
 @param [&inout] gems
*>
fn void GemWatcher.pump(&self, GemLoader* gems, Millis now)
{
	if (!self.enabled || now < self.next_poll) return;
	self.next_poll = now + self.poll_interval;

	// Stamps from different clocks do not compare: a platform gem's may be
	// finer than the standard library's seconds. Whenever the clock changes
	// (the first poll included), what the files are now is the baseline.
	Platform* platform = &gems.owner.platform;
	if (platform.api.modified_time != self.clock)
	{
		self.clock = platform.api.modified_time;
		foreach (gem : gems.loaded) if (gem) gem.watch = { .seen = platform.modified_time(gem.path) };
		return;
	}

	foreach (gem : gems.loaded)
	{
		if (!gem) continue;
		long stamp = platform.modified_time(gem.path);
		if (!gem.watch.settled_change(stamp, now, self.settle_time)) continue;
		log::info("Gem file '%s' changed.", gem.path);
		if (gem.reload() == WARM) return;
	}
}

<*
 True once the file's stamp has moved on from what was loaded and then held
 still for `settle_time`. A missing file (stamp 0) is a build mid-write.

 @param [&inout] self
*>
fn bool FileWatch.settled_change(&self, long stamp, Millis now, Millis settle_time)
{
	if (!stamp || stamp == self.seen)
	{
		self.changed = 0;
		return false;
	}
	if (stamp != self.changed)
	{
		self.changed = stamp;
		self.changed_since = now;
		return false;
	}
	if (now - self.changed_since < settle_time) return false;
	self.seen = stamp;
	self.changed = 0;
	return true;
}

<*
 Give the gem a fresh image from its file. A gem that can only be warm
 reloaded, or that other gems require, gets a warm reload of the whole app at
 the end of the frame; any other gem is hot reloaded on the spot, unless a
 warm reload is already due.

 @param [&inout] self
 @return "how the gem is being reloaded"
*>
fn ReloadKind Gem.reload(&self)
{
	// A warm reload already due reloads this gem too.
	if (self.owner.state == RELOADING) return WARM;
	if (self.owner.gems.wants_warm_reload(self)) return self.owner.gems.request_warm_reload(self);
	self.hot_reload();
	return HOT;
}

<* @param [&in] self *>
fn bool Gem.is_loaded(&self) => (void*)self.lib != null;

module magic::gems @private;
import std::io, std::os, std::collections::list;
import magic, magic::app, magic::log, magic::memory, magic::platform, magic::image;

excuse NOT_A_GEM, WRONG_ABI;

<*
 @param [&inout] self
 @return? NOT_A_GEM, WRONG_ABI, io::FILE_NOT_FOUND
*>
fn Gem*? GemLoader.open_gem(&self, String path)
{
	Allocator allocator = memory::allocator(DYNAMIC_LIBRARY);
	Gem* gem = alloc::new(allocator, Gem, { .owner = self.owner, .path = path.copy(allocator) });

	if (catch err = gem.open_lib())
	{
		log::error("Gem '%s' did not open: %s", path, err);
		gem.free();
		return err~;
	}
	if (catch err = gem.read_desc())
	{
		gem.free();
		return err~;
	}
	return gem;
}

<*
 A gem is warm reloaded if it says so, or if another loaded gem requires it:
 that gem may be holding on to anything this one gave it.

 @param [&in] self
 @param [&in] gem
*>
fn bool GemLoader.wants_warm_reload(&self, Gem* gem)
{
	if (gem.desc.reload == WARM) return true;
	return self.required_by(gem) != null;
}

<*
 A loaded gem that requires `gem`, or null if none does.

 @param [&in] self
 @param [&in] gem
*>
fn Gem* GemLoader.required_by(&self, Gem* gem)
{
	foreach (other : self.loaded)
	{
		if (!other || other == gem) continue;
		foreach (needed : other.desc.dependencies) if (needed == gem.desc.name) return other;
	}
	return null;
}

<*
 @param [&in] self
 @param [&in] gem
*>
fn ReloadKind GemLoader.request_warm_reload(&self, Gem* gem) => @pool()
{
	Gem* dependent = self.required_by(gem);
	String reason = gem.desc.reload == WARM || !dependent
		? string::tformat("gem '%s' can only be warm reloaded", gem.desc.name)
		: string::tformat("gem '%s' is required by '%s'", gem.desc.name, dependent.desc.name);
	self.owner.request_warm_reload(reason);
	return WARM;
}

<*
 @param [&in] self
 @param [&in] gem
*>
fn bool GemLoader.deps_met(&self, Gem* gem)
{
	foreach (needed : gem.desc.dependencies) if (!self.find(needed)) return false;
	return true;
}

<*
 @param [&in] self
 @param [&in] gem
 @param [&in] stuck : "the gems still waiting on their requirements"
*>
fn void GemLoader.report_unmet_deps(&self, Gem* gem, GemList* stuck)
{
	foreach (needed : gem.desc.dependencies)
	{
		if (self.find(needed)) continue;
		bool waiting = false;
		foreach (other : *stuck) if (other && other.desc.name == needed) waiting = true;
		log::error("Gem '%s' is not loaded: it requires '%s', which %s.", gem.desc.name, needed,
			waiting ? "is itself waiting on a dependency cycle" : "no gem in the folder provides");
	}
}

<*
 The shared libraries in `folder`, as temp-allocated paths.

 @param [&in] self
*>
fn String[] GemLoader.scan(&self, String folder)
{
	Platform* platform = &self.owner.platform;
	if (!platform.dir_exists(folder))
	{
		log::warn("No gems found in '%s': the folder did not open.", folder);
		return {};
	}
	List{String} found;
	found.tinit();
	foreach (name : platform.read_dir(tmem, folder))
	{
		if (name.len <= SHARED_LIB_EXT.len || !name.ends_with(SHARED_LIB_EXT)) continue;
		found.push(string::tformat("%s/%s", folder, name));
	}
	return found.array_view();
}

<*
 Swap the gem's image while the app runs: a full unload and load, with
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
		log::error("Gem '%s' did not reload and is now unloaded. Its slots are back to their defaults.", self.path);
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
 Run the gem's on_unload, take everything it filled or left registered back,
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
	self.base = image::base_of(describe_export);
	GemDesc* desc = (GemDesc*)((DescribeFn)describe_export)();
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
	foreach (symbol : self.desc.symbols)
	{
		Slot*? slot = self.owner.slots.find(symbol.name);
		if (catch slot)
		{
			log::warn("Gem '%s' fills '%s', which no registered slot answers to.", self.desc.name, symbol.name);
			continue;
		}
		void* bound = *slot.address;
		if (bound && bound != slot.fallback && bound != symbol.address)
		{
			log::warn("Gem '%s' is taking over '%s' from another provider.", self.desc.name, symbol.name);
		}
		*slot.address = symbol.address;
	}
}

<*
 Every slot still pointing into this gem goes back to its fallback.

 @param [&in] self
*>
fn void Gem.unbind(&self)
{
	foreach (symbol : self.desc.symbols)
	{
		if (try slot = self.owner.slots.find(symbol.name))
		{
			if (*slot.address == symbol.address) *slot.address = slot.fallback;
		}
	}
}

<*
 The safety net before the image goes: anything the gem left registered that
 still points into its code would be a call into unmapped memory. Dropped,
 and the gem named, so it can be fixed to clean up in on_unload.

 @param [&in] self
*>
fn void Gem.sweep(&self)
{
	if (!self.base) return;
	App* app = self.owner;
	sz dropped = app.log.forget_image(self.base)
		+ app.events.forget_image(self.base)
		+ app.cmds.forget_image(self.base)
		+ app.slots.reset_in_image(self.base);
	if (dropped)
	{
		log::warn("Gem '%s' left %d callback(s) registered after on_unload; they were dropped before it was unmapped.",
			self.desc.name, dropped);
	}
}
