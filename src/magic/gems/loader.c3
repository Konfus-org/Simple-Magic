<*
 Loading, reloading and unloading the gems of one app.

 The app owns a `Loader`. With hot reload on (debug builds, or the
 MAGIC_HOT_RELOAD_GEMS feature), gems are opened from numbered copies, so the
 originals can be rebuilt while the app runs, and the loader's `Watcher`
 reloads any gem whose file changes. The app updates it once a frame.
*>
module magic::gems;
import std::io, std::collections::list;
import magic;

const String SHARED_LIB_EXT = env::WIN32 ? ".dll" : env::DARWIN ? ".dylib" : ".so";
$featdef MAGIC_HOT_RELOAD_GEMS;
<* Gems open from numbered copies and are watched: in debug builds, or with MAGIC_HOT_RELOAD_GEMS. *>
const bool HOT_RELOAD @private = env::COMPILER_SAFE_MODE || $feat(MAGIC_HOT_RELOAD_GEMS);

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
    self.loaded.init(owner.memory.allocator(DYNAMIC_LIBRARY), 0);
}

<*
 Load every gem in `folder`, standing each up only once every gem it requires
 is up. Gems whose requirements never come up are reported and dropped.

 @param [&inout] self
*>
fn void Loader.load_all(&self, String folder)
{
    if (!folder.len) return; // No gem folder is a legitimate configuration.
    Platform* platform = &self.owner.platform;
    if (!platform.dir_exists(folder))
    {
        self.owner.log.warn("No gems found in '%s': the folder did not open.", folder);
        return;
    }

    // Step 1: open every shared library in the folder. Every candidate is
    // opened before any is stood up: what a gem requires may come later.
    List{Gem*} pool;
    pool.init(self.owner.memory.allocator(DYNAMIC_LIBRARY), 0);
    defer pool.free();
    @pool()
    {
        foreach (name : platform.read_dir(tmem, folder))
        {
            if (name.len <= SHARED_LIB_EXT.len || !name.ends_with(SHARED_LIB_EXT)) continue;
            if (try gem = open_gem(self, string::tformat("%s/%s", folder, name))) pool.push(gem);
        }
    };

    // Step 2: stand up whichever gems have everything they require, until a pass stands up none.
    for (bool took_one = true; took_one;)
    {
        took_one = false;
        foreach (i, gem : pool)
        {
            if (!gem || !deps_met(self, gem)) continue;
            pool[i] = null; // Out of the pool before on_load, which may look for it.
            took_one = true;
            activate(gem);
            self.loaded.push(gem);
        }
    }

    // Step 3: whatever is left never had its requirements met. Say why, and drop it.
    foreach (gem : pool)
    {
        if (!gem) continue;
        foreach (needed : gem.desc.requires())
        {
            if (self.find(needed)) continue;
            bool waiting = false;
            foreach (other : pool) if (other && other.desc.name == needed) waiting = true;
            self.owner.log.error("Gem '%s' is not loaded: it requires '%s', which %s.", gem.desc.name, needed,
                waiting ? "is itself waiting on a dependency cycle" : "no gem in the folder provides");
        }
        free_gem(gem); // Never stood up, so no on_unload is owed.
    }
}

<*
 Load one gem by path, straight through: no dependency ordering.

 @param [&inout] self
 @return? NOT_A_GEM, WRONG_ABI, io::FILE_NOT_FOUND
*>
fn Gem*? Loader.load(&self, String path)
{
    Gem* gem = open_gem(self, path)!;
    activate(gem);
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
    unload_gem(gem);
}

<*
 Unload every gem, back to front: a gem goes while everything it requires is
 still up.

 @param [&inout] self
*>
fn void Loader.unload_all(&self)
{
    foreach_r (gem : self.loaded) if (gem) unload_gem(gem);
    self.loaded.free();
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
fn void Loader.update(&self, Millis now) => self.watcher.update(self, now);

module magic::gems @private;
import std::io, std::collections::list;
import magic::memory, magic::platform;

<*
 @param [&inout] self
 @return? NOT_A_GEM, WRONG_ABI, io::FILE_NOT_FOUND
*>
fn Gem*? open_gem(Loader* self, String path)
{
    Allocator allocator = self.owner.memory.allocator(DYNAMIC_LIBRARY);
    Gem* gem = alloc::new(allocator, Gem, { .owner = self.owner, .path = path.copy(allocator) });

    if (catch err = open_lib(gem))
    {
        self.owner.log.error("Gem '%s' did not open: %s", path, err);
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

<*
 A loaded gem that requires `gem`, or null if none does.

 @param [&in] self
 @param [&in] gem
*>
fn Gem* required_by(Loader* self, Gem* gem)
{
    foreach (other : self.loaded)
    {
        if (!other || other == gem) continue;
        foreach (needed : other.desc.requires()) if (needed == gem.desc.name) return other;
    }
    return null;
}

<*
 @param [&in] self
 @param [&in] gem
*>
fn bool deps_met(Loader* self, Gem* gem)
{
    foreach (needed : gem.desc.requires()) if (!self.find(needed)) return false;
    return true;
}
