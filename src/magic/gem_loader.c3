<* Loading, reloading and unloading gems. *>
module magic::gems;
import std::io, std::io::path, std::os, std::collections::list;
import magic, magic::app, magic::log, magic::memory, magic::platform;

const String SHARED_LIB_EXT = env::WIN32 ? ".dll" : env::DARWIN ? ".dylib" : ".so";
$featdef MAGIC_HOT_RELOAD_GEMS;
const bool HOT_RELOAD = $feat(MAGIC_HOT_RELOAD_GEMS);

struct Gem
{
	DylibHandle lib;
	GemDesc desc;
	String path;        // The file the gem came from. Owned.
	String loaded_from; // With hot reload, the numbered copy actually opened. Owned.
	void* base;         // Where the image is mapped: what the sweep before unmapping looks for.
	App* owner;
}

alias GemList = List{Gem*};

uint generation @private;

<*
 Load one gem by path, straight through: no dependency ordering.

 @param [&inout] owner
 @return? open_gem!
*>
fn Gem*? load(String path, App* owner)
{
	Gem* gem = open_gem(path, owner)!;
	activate(gem);
	return gem;
}

<*
 Load every gem in `folder`, standing each up only once every gem it requires
 is up. Gems whose requirements never come up are reported and dropped.

 @param [&inout] owner
*>
fn GemList load_all(String folder, App* owner)
{
	GemList gems;
	gems.init(memory::allocator(DYNAMIC_LIBRARY), 0);
	if (!folder.len) return gems; // No gem folder is a legitimate configuration.

	// Every candidate opened before any is stood up: what a gem requires may
	// come later in the folder.
	GemList pool;
	pool.init(memory::allocator(DYNAMIC_LIBRARY), 0);
	defer pool.free();

	@pool()
	{
		foreach (file : scan_for_gems(folder))
		{
			if (try gem = open_gem(file, owner)) pool.push(gem);
		}
	};

	for (bool took_one = true; took_one;)
	{
		took_one = false;
		foreach (i, gem : pool)
		{
			if (!gem || !deps_met(gem, &gems)) continue;
			pool[i] = null; // Out of the pool before on_load, which may look for it.
			took_one = true;
			activate(gem);
			gems.push(gem);
		}
	}

	foreach (gem : pool)
	{
		if (!gem) continue;
		report_unmet_deps(gem, &gems, &pool);
		free_gem(gem); // Never stood up, so no on_unload is owed.
	}
	return gems;
}

<*
 Unload back to front: a gem goes while everything it requires is still up.

 @param [&inout] gems
*>
fn void unload_all(GemList* gems)
{
	foreach_r (gem : *gems) if (gem) unload(gem);
	gems.free();
}

<*
 Reload every gem. If any of them can only be warm reloaded, the app is
 asked for a warm reload instead, which reloads them all anyway.

 @param [&in] gems
 @return "how the gems are being reloaded"
*>
fn ReloadKind reload_all(GemList* gems)
{
	foreach (gem : *gems)
	{
		if (gem && wants_warm_reload(gem, gems)) return request_warm_reload(gem);
	}
	// In load order: a gem's requirements get their new images first.
	foreach (gem : *gems) if (gem) hot_reload(gem);
	return HOT;
}

<* @param [&inout] gem : "freed: not to be used afterwards" *>
fn void unload(Gem* gem)
{
	log::info("Unloading gem '%s' %s by %s.", gem.desc.name, gem.desc.version, gem.desc.author);
	if (gem.desc.hooks.on_unload) gem.desc.hooks.on_unload(gem.owner);
	unbind(gem);
	sweep(gem);
	free_gem(gem);
}

<*
 Give the gem a fresh image from the same file. A gem that can only be warm
 reloaded, or that other gems require, gets a warm reload of the whole app at
 the end of the frame; any other gem is hot reloaded on the spot, unless a
 warm reload is already due.

 @param [&inout] gem
 @return "how the gem is being reloaded"
*>
fn ReloadKind reload(Gem* gem)
{
	// A warm reload already due reloads this gem too.
	if (gem.owner && gem.owner.state == RELOADING) return WARM;
	if (gem.owner && wants_warm_reload(gem, &gem.owner.gems)) return request_warm_reload(gem);
	hot_reload(gem);
	return HOT;
}

<*
 Swap the gem's image while the app runs: a full unload and load, with
 on_reload and on_reloaded around it to carry state across.

 @param [&inout] gem
*>
fn void hot_reload(Gem* gem)
{
	List{char} state;
	state.init(memory::allocator(DYNAMIC_LIBRARY), 0);
	defer state.free();

	if (gem.desc.hooks.on_reload) gem.desc.hooks.on_reload(gem.owner, &state);
	if (gem.desc.hooks.on_unload) gem.desc.hooks.on_unload(gem.owner);
	unbind(gem);
	sweep(gem);
	close_lib(gem);

	if (catch open_lib(gem, gem.path))
	{
		log::error("Gem '%s' did not reload and is now unloaded. Its slots are back to their defaults.", gem.path);
		return;
	}
	if (catch read_desc(gem))
	{
		close_lib(gem);
		log::error("Gem '%s' reopened but did not attach, and is now unloaded.", gem.path);
		return;
	}

	bind(gem);
	if (gem.desc.hooks.on_load) gem.desc.hooks.on_load(gem.owner);
	if (gem.desc.hooks.on_reloaded) gem.desc.hooks.on_reloaded(gem.owner, &state);
	log::info("Hot reloaded gem '%s' %s by %s.", gem.desc.name, gem.desc.version, gem.desc.author);
}

module magic::gems @private;
import std::io, std::io::path, std::os, std::collections::list;
import magic, magic::app, magic::log, magic::memory, magic::platform, magic::events, magic::commands, magic::image;

excuse NOT_A_GEM, WRONG_ABI;

<*
 @param [&inout] owner
 @return? NOT_A_GEM, WRONG_ABI, open_lib!
*>
fn Gem*? open_gem(String path, App* owner)
{
	Allocator allocator = memory::allocator(DYNAMIC_LIBRARY);
	Gem* gem = alloc::new(allocator, Gem, { .owner = owner, .path = path.copy(allocator) });

	if (catch err = open_lib(gem, path))
	{
		log::error("Gem '%s' did not open: %s", path, err);
		free_gem(gem);
		return err~;
	}
	if (catch err = read_desc(gem))
	{
		free_gem(gem);
		return err~;
	}
	return gem;
}

<* @param [&inout] gem *>
fn void free_gem(Gem* gem)
{
	Allocator allocator = memory::allocator(DYNAMIC_LIBRARY);
	close_lib(gem);
	gem.path.free(allocator);
	alloc::free(allocator, gem);
}

<*
 @param [&inout] gem
 @return? io::FILE_NOT_FOUND, os::dlopen_try!
*>
fn void? open_lib(Gem* gem, String path) => @pool()
{
	String opened = path;
	$if HOT_RELOAD:
		// Opened from a numbered copy, so the original can be rebuilt while it is loaded.
		opened = string::tformat("%s.%d.tmp", path, generation++);
		if (!platform::copy_file(path, opened)) return io::FILE_NOT_FOUND~;
	$endif

	gem.lib = os::dlopen_try(opened.zstr_tcopy(), { .resolve_now = true })!;
	$if HOT_RELOAD:
		gem.loaded_from = opened.copy(memory::allocator(DYNAMIC_LIBRARY));
	$endif
}

<* @param [&inout] gem *>
fn void close_lib(Gem* gem)
{
	gem.lib.close();
	gem.desc = {};
	gem.base = null;
	$if HOT_RELOAD:
		if (gem.loaded_from)
		{
			platform::delete_file(gem.loaded_from);
			gem.loaded_from.free(memory::allocator(DYNAMIC_LIBRARY));
			gem.loaded_from = {};
		}
	$endif
}

<*
 @param [&inout] gem
 @return? NOT_A_GEM, WRONG_ABI
*>
fn void? read_desc(Gem* gem)
{
	void*? describe_export = os::dlsym_try(gem.lib, ENTRY_POINT);
	if (catch describe_export)
	{
		log::error("'%s' is not a gem: no %s export.", gem.path, ENTRY_POINT);
		return NOT_A_GEM~;
	}
	gem.base = image::base_of(describe_export);
	GemDesc* desc = (GemDesc*)((DescribeFn)describe_export)();
	if (!desc)
	{
		log::error("'%s' is not a gem: %s described nothing.", gem.path, ENTRY_POINT);
		return NOT_A_GEM~;
	}
	// Checked before any other field is read: a different ABI is a different layout.
	if (desc.abi_version != ABI_VERSION)
	{
		log::error("Gem '%s' was built against gem ABI %d, this engine speaks %d.", gem.path, desc.abi_version, ABI_VERSION);
		return WRONG_ABI~;
	}
	gem.desc = *desc;

	// Before the gem's code runs at all, its copy of the core joins the host's state.
	Host bindings = host();
	gem.desc.bind_host(&bindings);
}

<* @param [&in] gem *>
fn void activate(Gem* gem)
{
	bind(gem);
	if (gem.desc.hooks.on_load) gem.desc.hooks.on_load(gem.owner);
	log::info("Loaded gem '%s' %s by %s.", gem.desc.name, gem.desc.version, gem.desc.author);
}

<* @param [&in] gem *>
fn void bind(Gem* gem)
{
	foreach (symbol : gem.desc.symbols)
	{
		Slot*? slot = find_slot(symbol.name);
		if (catch slot)
		{
			log::warn("Gem '%s' fills '%s', which no registered slot answers to.", gem.desc.name, symbol.name);
			continue;
		}
		void* bound = *slot.address;
		if (bound && bound != slot.fallback && bound != symbol.address)
		{
			log::warn("Gem '%s' is taking over '%s' from another provider.", gem.desc.name, symbol.name);
		}
		*slot.address = symbol.address;
	}
}

<*
 Every slot still pointing into this gem goes back to its fallback.

 @param [&in] gem
*>
fn void unbind(Gem* gem)
{
	foreach (symbol : gem.desc.symbols)
	{
		if (try slot = find_slot(symbol.name))
		{
			if (*slot.address == symbol.address) *slot.address = slot.fallback;
		}
	}
}

<*
 The safety net before the image goes: anything the gem left registered that
 still points into its code would be a call into unmapped memory. Dropped,
 and the gem named, so it can be fixed to clean up in on_unload.

 @param [&in] gem
*>
fn void sweep(Gem* gem)
{
	if (!gem.base) return;
	sz dropped;
	if (Log* l = log::current()) dropped += l.forget_image(gem.base);
	if (EventRegistry* e = events::current()) dropped += e.forget_image(gem.base);
	if (CmdRegistry* c = commands::current()) dropped += c.forget_image(gem.base);
	dropped += reset_slots_in_image(gem.base);
	if (dropped)
	{
		log::warn("Gem '%s' left %d callback(s) registered after on_unload; they were dropped before it was unmapped.",
			gem.desc.name, dropped);
	}
}

<*
 A gem is warm reloaded if it says so, or if another loaded gem requires it:
 that gem may be holding on to anything this one gave it.

 @param [&in] gem
 @param [&in] loaded
*>
fn bool wants_warm_reload(Gem* gem, GemList* loaded)
{
	if (gem.desc.reload == WARM) return true;
	return required_by(gem, loaded) != null;
}

<*
 @param [&in] gem
 @param [&in] loaded
*>
fn Gem* required_by(Gem* gem, GemList* loaded)
{
	foreach (other : *loaded)
	{
		if (!other || other == gem) continue;
		foreach (needed : other.desc.dependencies) if (needed == gem.desc.name) return other;
	}
	return null;
}

<* @param [&in] gem *>
fn ReloadKind request_warm_reload(Gem* gem) => @pool()
{
	Gem* dependent = gem.owner ? required_by(gem, &gem.owner.gems) : null;
	String reason = gem.desc.reload == WARM || !dependent
		? string::tformat("gem '%s' can only be warm reloaded", gem.desc.name)
		: string::tformat("gem '%s' is required by '%s'", gem.desc.name, dependent.desc.name);
	app::request_warm_reload(gem.owner, reason);
	return WARM;
}

<* @param [&in] gems *>
fn Gem* named(GemList* gems, String name)
{
	foreach (gem : *gems) if (gem && gem.desc.name == name) return gem;
	return null;
}

<*
 @param [&in] gem
 @param [&in] loaded
*>
fn bool deps_met(Gem* gem, GemList* loaded)
{
	foreach (needed : gem.desc.dependencies) if (!named(loaded, needed)) return false;
	return true;
}

<*
 @param [&in] gem
 @param [&in] loaded
 @param [&in] stuck
*>
fn void report_unmet_deps(Gem* gem, GemList* loaded, GemList* stuck)
{
	foreach (needed : gem.desc.dependencies)
	{
		if (named(loaded, needed)) continue;
		log::error("Gem '%s' is not loaded: it requires '%s', which %s.", gem.desc.name, needed,
			named(stuck, needed) ? "is itself waiting on a dependency cycle" : "no gem in the folder provides");
	}
}

<* The shared libraries in `folder`, as temp-allocated paths. *>
fn String[] scan_for_gems(String folder)
{
	if (!platform::dir_exists(folder))
	{
		log::warn("No gems found in '%s': the folder did not open.", folder);
		return {};
	}
	List{String} found;
	found.tinit();
	foreach (name : platform::read_dir(tmem, folder))
	{
		if (name.len <= SHARED_LIB_EXT.len || !name.ends_with(SHARED_LIB_EXT)) continue;
		found.push(string::tformat("%s/%s", folder, name));
	}
	return found.array_view();
}
