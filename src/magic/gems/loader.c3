<*
 Loading, reloading and unloading the gems of one app.

 The app owns a `Loader`. With hot reload on (debug builds, or the
 MAGIC_HOT_RELOAD_GEMS feature), gems are opened from numbered copies, so the
 originals can be rebuilt while the app runs, and the loader's `Watcher`
 reloads any gem whose file changes. The app pumps it once a frame.
*>
module magic::gems;
import std::io, std::collections::list;
import magic;

const String SHARED_LIB_EXT = env::WIN32 ? ".dll" : env::DARWIN ? ".dylib" : ".so";
$featdef MAGIC_HOT_RELOAD_GEMS;
<* Gems open from numbered copies and are watched: in debug builds, or with MAGIC_HOT_RELOAD_GEMS. *>
const bool HOT_RELOAD = env::COMPILER_SAFE_MODE || $feat(MAGIC_HOT_RELOAD_GEMS);

<* The gems of one app. *>
struct Loader
{
	App* owner;
	List{Gem*} loaded;   // In load order.
	Watcher watcher;
	uint copies;      // Numbers the hot reload copies, so no two collide.
}

<*
 @param [&out] self
 @param [&inout] owner : "the app every gem is loaded into"
*>
fn void Loader.init(&self, App* owner)
{
	*self = {
		.owner = owner,
		.watcher = { .enabled = HOT_RELOAD, .poll_interval = WATCH_POLL_INTERVAL, .settle_time = WATCH_SETTLE_TIME },
	};
	self.loaded.init(memory::allocator(DYNAMIC_LIBRARY), 0);
}

<*
 Load every gem in `folder`, standing each up only once every gem it requires
 is up. Gems whose requirements never come up are reported and dropped.

 @param [&inout] self
*>
fn void Loader.load_all(&self, String folder)
{
	if (!folder.len) return; // No gem folder is a legitimate configuration.

	// Every candidate opened before any is stood up: what a gem requires may
	// come later in the folder.
	List{Gem*} pool;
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
fn Gem*? Loader.load(&self, String path)
{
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
fn void Loader.unload(&self, Gem* gem)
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
fn void Loader.unload_all(&self)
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
fn ReloadKind Loader.reload_all(&self)
{
	foreach (gem : self.loaded)
	{
		if (gem && self.wants_warm_reload(gem)) return self.request_warm_reload(gem);
	}
	// In load order: a gem's requirements get their new libraries first.
	foreach (gem : self.loaded) if (gem) gem.hot_reload();
	return HOT;
}

<*
 The loaded gem called `name`, or null if none is.

 @param [&in] self
*>
fn Gem* Loader.find(&self, String name)
{
	foreach (gem : self.loaded) if (gem && gem.desc.name == name) return gem;
	return null;
}

<*
 Once a frame: let the watcher look for changed gem files.

 @param [&inout] self
*>
fn void Loader.pump(&self, Millis now) => self.watcher.pump(self, now);

module magic::gems @private;
import std::io, std::collections::list;
import magic::log, magic::memory, magic::platform;

<*
 @param [&inout] self
 @return? NOT_A_GEM, WRONG_ABI, io::FILE_NOT_FOUND
*>
fn Gem*? Loader.open_gem(&self, String path)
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
fn bool Loader.wants_warm_reload(&self, Gem* gem)
{
	if (gem.desc.reload == WARM) return true;
	return self.required_by(gem) != null;
}

<*
 A loaded gem that requires `gem`, or null if none does.

 @param [&in] self
 @param [&in] gem
*>
fn Gem* Loader.required_by(&self, Gem* gem)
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
fn ReloadKind Loader.request_warm_reload(&self, Gem* gem) => @pool()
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
fn bool Loader.deps_met(&self, Gem* gem)
{
	foreach (needed : gem.desc.dependencies) if (!self.find(needed)) return false;
	return true;
}

<*
 @param [&in] self
 @param [&in] gem
 @param [&in] stuck : "the gems still waiting on their requirements"
*>
fn void Loader.report_unmet_deps(&self, Gem* gem, List{Gem*}* stuck)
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
fn String[] Loader.scan(&self, String folder)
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
