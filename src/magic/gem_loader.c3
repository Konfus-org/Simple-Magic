<*
 Loading, reloading and unloading gems.
*>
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
	App* owner;
}

alias GemList = List{Gem*};

uint generation @private;

<*
 Load one gem by path, straight through: no dependency ordering.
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

<* Unload back to front: a gem goes while everything it requires is still up. *>
fn void unload_all(GemList* gems)
{
	foreach_r (gem : *gems) if (gem) unload(gem);
	gems.free();
}

<* Reload in load order: a gem's requirements get their new images first. *>
fn void reload_all(GemList* gems)
{
	foreach (gem : *gems) if (gem) reload(gem);
}

fn void unload(Gem* gem)
{
	log::info("Unloading gem '%s' %s by %s.", gem.desc.name, gem.desc.version, gem.desc.author);
	if (gem.desc.hooks.on_unload) gem.desc.hooks.on_unload(gem.owner);
	unbind(gem);
	free_gem(gem);
}

<*
 Swap the gem's image for a fresh one from the same file, carrying whatever
 state its hooks hand across.
*>
fn void reload(Gem* gem)
{
	List{char} state;
	state.init(memory::allocator(DYNAMIC_LIBRARY), 0);
	defer state.free();

	if (gem.desc.hooks.on_reload) gem.desc.hooks.on_reload(gem.owner, &state);
	unbind(gem);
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

	// Bound, but no on_load: a reload is the same gem carrying on.
	bind(gem);
	if (gem.desc.hooks.on_reloaded) gem.desc.hooks.on_reloaded(gem.owner, &state);
	log::info("Reloaded gem '%s' %s by %s.", gem.desc.name, gem.desc.version, gem.desc.author);
}

module magic::gems @private;
import std::io, std::io::path, std::os, std::collections::list;
import magic, magic::app, magic::log, magic::memory, magic::platform;

excuse NOT_A_GEM, WRONG_ABI;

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

fn void free_gem(Gem* gem)
{
	Allocator allocator = memory::allocator(DYNAMIC_LIBRARY);
	close_lib(gem);
	gem.path.free(allocator);
	alloc::free(allocator, gem);
}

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

fn void close_lib(Gem* gem)
{
	gem.lib.close();
	gem.desc = {};
	$if HOT_RELOAD:
		if (gem.loaded_from)
		{
			platform::delete_file(gem.loaded_from);
			gem.loaded_from.free(memory::allocator(DYNAMIC_LIBRARY));
			gem.loaded_from = {};
		}
	$endif
}

fn void? read_desc(Gem* gem)
{
	void*? describe_export = os::dlsym_try(gem.lib, ENTRY_POINT);
	if (catch describe_export)
	{
		log::error("'%s' is not a gem: no %s export.", gem.path, ENTRY_POINT);
		return NOT_A_GEM~;
	}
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

fn void activate(Gem* gem)
{
	bind(gem);
	if (gem.desc.hooks.on_load) gem.desc.hooks.on_load(gem.owner);
	log::info("Loaded gem '%s' %s by %s.", gem.desc.name, gem.desc.version, gem.desc.author);
}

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

<* Every slot still pointing into this gem goes back to its fallback. *>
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

fn Gem* named(GemList* gems, String name)
{
	foreach (gem : *gems) if (gem && gem.desc.name == name) return gem;
	return null;
}

fn bool deps_met(Gem* gem, GemList* loaded)
{
	foreach (needed : gem.desc.dependencies) if (!named(loaded, needed)) return false;
	return true;
}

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
