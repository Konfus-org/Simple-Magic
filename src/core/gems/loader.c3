<* The loader: it loads, reloads and unloads the gems of one app. *>
module magic::gems;
import std::collections::list, magic;

$featdef MAGIC_HOT_RELOAD_GEMS;

<* True if gems open from copies and the watcher is on: in a debug build, or with MAGIC_HOT_RELOAD_GEMS. *>
const bool HOT_RELOAD @private = env::COMPILER_SAFE_MODE || $feat(MAGIC_HOT_RELOAD_GEMS);

<* The gems of one app. *>
struct Loader
{
    List{gems::Gem*} loaded; // In the order of the loads.
    gems::Watcher watcher;
    uint copies; // The number of the next hot reload copy, so that each copy has a different name.
}

<*
 Loads each gem of the gem folder of `app`.

 @param [&inout] self
 @param [&inout] app : "the app that the gems load into"
*>
fn void Loader.init(&self, app::Application* app)
{
    *self = {
        .watcher = { .enabled = HOT_RELOAD, .poll_interval = WATCH_POLL_INTERVAL, .settle_time = WATCH_SETTLE_TIME },
    };
    self.loaded.init(app.memory.allocator(DYNAMIC_LIBRARY), 0);

    self.load_all(app, app.dirs.gem_folder);
}

<*
 Loads each gem of `folder`, each one after the gems that it requires.

 @param [&inout] self
 @param [&inout] app
*>
fn void Loader.load_all(&self, app::Application* app, String folder)
{
    if (!folder.len) return; // An app can have no gem folder.
    platform::Files* files = &app.files;
    if (!files.has_dir(folder))
    {
        app.log.warn("No gems found in '%s': the folder did not open.", folder);
        return;
    }

    // Open each library first, because a gem can require a gem that comes later in the folder.
    List{gems::Gem*} pool;
    pool.init(app.memory.allocator(DYNAMIC_LIBRARY), 0);
    defer pool.free();
    @pool()
    {
        foreach (name : files.read_dir(tmem, folder))
        {
            if (name.len <= platform::LIBRARY_EXT.len || !name.ends_with(platform::LIBRARY_EXT)) continue;
            if (try gem = open_gem(app, string::tformat("%s/%s", folder, name))) pool.push(gem);
        }
    };

    // Activate each gem whose requirements are loaded, until one pass activates no gem.
    for (bool took_one = true; took_one;)
    {
        took_one = false;
        foreach (i, gem : pool)
        {
            if (!gem || !has_requirements(self, gem)) continue;
            pool[i] = null; // Before on_load, which can look for the gem.
            took_one = true;
            activate(gem);
            self.loaded.push(gem);
        }
    }

    // A gem that stays in the pool has a requirement that did not load.
    foreach (gem : pool)
    {
        if (!gem) continue;
        foreach (needed : gem.desc.requires())
        {
            if (self.find(needed)) continue;
            app.log.error(
                "Gem '%s' is not loaded: it requires '%s', which %s.",
                gem.desc.name,
                needed,
                is_waiting(pool.array_view(), needed)
                    ? "is itself waiting on a dependency cycle"
                    : "no gem in the folder provides"
            );
        }
        free_gem(gem); // The gem did not get on_load, so it gets no on_unload.
    }
}

<*
 Loads one gem from `path`, and does not look at its requirements.

 @param [&inout] self
 @param [&inout] app
 @return? NOT_A_GEM, WRONG_ABI, platform::FILE_NOT_FOUND, platform::LIBRARY_NOT_OPENED
*>
fn gems::Gem*? Loader.load(&self, app::Application* app, String path)
{
    gems::Gem* gem = open_gem(app, path)!;
    activate(gem);
    self.loaded.push(gem);
    return gem;
}

<*
 Unloads one gem and removes it from the loader.

 @param [&inout] self
 @param [&inout] gem : "freed: not to be used afterwards"
*>
fn void Loader.unload(&self, gems::Gem* gem)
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
 Unloads each gem in the opposite order of the loads, so that a gem unloads before the gems that it requires.

 @param [&inout] self
*>
fn void Loader.unload_all(&self)
{
    foreach_r (gem : self.loaded) unload_gem(gem);
    self.loaded.free();
}

<*
 Gives the loaded gem with the name `name`, or null.

 @param [&in] self
*>
fn gems::Gem* Loader.find(&self, String name)
{
    foreach (gem : self.loaded) if (gem.desc.name == name) return gem;
    return null;
}

<*
 Lets each loaded gem queue its events, in the order of the loads.

 @param [&inout] self
*>
fn void Loader.poll_events(&self)
{
    foreach (gem : self.loaded) if (gem.desc.hooks.on_poll_events) gem.desc.hooks.on_poll_events(gem);
}

<*
 Lets the watcher look for a gem file that changed, one time each frame.

 @param [&inout] self
 @param [&inout] app
*>
fn void Loader.update(&self, app::Application* app, chrono::Millis now) => self.watcher.update(app, now);

module magic::gems @private;
import std::collections::list, magic;

<*
 @param [&inout] app
 @return? NOT_A_GEM, WRONG_ABI, platform::FILE_NOT_FOUND, platform::LIBRARY_NOT_OPENED
*>
fn gems::Gem*? open_gem(app::Application* app, String path)
{
    // A gem can call this. An allocator that its code makes has the type data of its library, which can close before
    // the new gem unloads. The engine made this one.
    Allocator allocator = app.gems.loaded.allocator;
    gems::Gem* gem = alloc::new(allocator, gems::Gem, { .owner = app, .path = path.copy(allocator) });
    gem.memory.init(allocator);
    gem.listenings.init(allocator, 0);
    gem.loggers.init(allocator, 0);
    gem.commands.init(allocator, 0);
    gem.asset_loaders.init(allocator, 0);

    if (catch err = open_lib(gem))
    {
        app.log.error("Gem '%s' did not open: %s", path, err);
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
 Gives a loaded gem that requires `gem`, or null.

 @param [&in] self
 @param [&in] gem
*>
fn gems::Gem* required_by(gems::Loader* self, gems::Gem* gem)
{
    foreach (other : self.loaded)
    {
        if (other == gem) continue;
        foreach (needed : other.desc.requires()) if (needed == gem.desc.name) return other;
    }
    return null;
}

<*
 Says if a gem with the name `name` is in `pool`.

 @param [in] pool : "a gem that is activated is null"
*>
fn bool is_waiting(gems::Gem*[] pool, String name)
{
    foreach (gem : pool) if (gem && gem.desc.name == name) return true;
    return false;
}

<*
 Says if each gem that `gem` requires is loaded.

 @param [&in] self
 @param [&in] gem
*>
fn bool has_requirements(gems::Loader* self, gems::Gem* gem)
{
    foreach (needed : gem.desc.requires()) if (!self.find(needed)) return false;
    return true;
}
