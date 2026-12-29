<* The loader: it loads, reloads and unloads the gems of one app. *>
module magic::gems;
import std::collections::list, magic;

// --- Constants and faults ---

$featdef MAGIC_HOT_RELOAD_GEMS;

<* True if a gem loads from a copy and reloads when its file changes: with the compiler checks, or with the flag. *>
const bool HOT_RELOAD @private = env::COMPILER_SAFE_MODE || $feat(MAGIC_HOT_RELOAD_GEMS);

// --- Types ---

<* The gems of one app. *>
struct Loader
{
    List{gems::Gem*} loaded; // In the order of the loads.
    List{gems::UnusedLibrary} unused; // They close at the end of the frame.
    uint copies; // The number of the next hot reload copy, so that each copy has a different name.
}

<* An open library that no gem uses. *>
struct UnusedLibrary @private
{
    void* lib; // Null if the library did not open.
    String loaded_from; // The copy of the file that is open. Empty if the file itself is open. Owned.
}

// --- Public API ---

<*
 Loads each gem of the gem folder of `app`.

 @param [&inout] self
 @param [&inout] app : "the app that the gems load into"
*>
fn void Loader.init(&self, app::Application* app)
{
    *self = {};
    self.loaded.init(app.memory.allocator(DYNAMIC_LIBRARY), 0);
    self.unused.init(app.memory.allocator(DYNAMIC_LIBRARY), 0);

    // Before the gems open, so that a build that writes one of them now is a change.
    if (HOT_RELOAD && app.dirs.gem_folder.len) app.files.watch(app.dirs.gem_folder, app, &reload_changed);
    self.load_all(app, app.dirs.gem_folder);
    self.close_unused(app);
}

<*
 Loads each gem of `folder`, each one after the gems that it requires.

 @param [&inout] self
 @param [&inout] app
*>
fn void Loader.load_all(&self, app::Application* app, String folder)
{
    if (!folder.len) return; // An app can have no gem folder.
    platform::FileSystem* files = &app.files;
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
            if (name.len <= platform::LIBRARY_EXT.len || !name.ends_with(platform::LIBRARY_EXT))
            {
                continue;
            }
            if (try gem = try_open_gem(app, string::tformat("%s/%s", folder, name)))
            {
                pool.push(gem);
            }
        }
    };

    // Activate each gem whose requirements are loaded, until one pass activates no gem.
    for (bool took_one = true; took_one;)
    {
        took_one = false;
        foreach (i, gem : pool)
        {
            if (!gem || !self.has_requirements_of(gem)) continue;
            pool[i] = null; // Before on_load, which can look for the gem.
            took_one = true;
            self.start(gem);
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
        gem.free(); // The gem did not get on_load, so it gets no on_unload.
    }
}

<*
 Loads one gem from `path`, and does not look at its requirements.

 @param [&inout] self
 @param [&inout] app
 @return? NOT_A_GEM, WRONG_ABI, platform::FILE_NOT_FOUND, platform::LIBRARY_NOT_OPENED
*>
fn gems::Gem*? Loader.try_load(&self, app::Application* app, String path)
{
    gems::Gem* gem = try_open_gem(app, path)!;
    self.start(gem);
    return gem;
}

<*
 Unloads one gem and removes it from the loader. The library closes at the end of the frame, so a gem can unload
 itself from its own command.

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
    gem.owner.log.info("Unloading gem '%s' %s by %s.", gem.desc.name, gem.desc.version, gem.desc.author);
    if (gem.has_the_entities()) gem.owner.world.unload_all();
    gem.unload();
    gem.free();
}

<*
 Unloads each gem in the opposite order of the loads, so that a gem unloads before the gems that it requires.

 @param [&inout] self
 @param [&inout] app
*>
fn void Loader.unload_all(&self, app::Application* app)
{
    while (self.loaded.len()) self.unload(self.loaded[^1]);
    self.close_unused(app);
    self.loaded.free();
    self.unused.free();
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
 Runs the `on_update` of each loaded gem, in the order of the loads.

 @param [&inout] self
*>
fn void Loader.update_gems(&self)
{
    foreach (gem : self.loaded)
    {
        if (gem.desc.hooks.on_update) gem.desc.hooks.on_update(gem);
    }
}

<*
 Closes each library that no gem uses, one time each frame.

 @param [&inout] self
 @param [&inout] app
*>
fn void Loader.update(&self, app::Application* app) => self.close_unused(app);

// --- Private API ---

module magic::gems @private;
import std::collections::list, magic;

<*
 Reloads the gem whose file is at `path`. The folder also has files that are no gem, such as the copies.

 @param [&inout] app
*>
fn void reload_changed(app::Application* app, String path)
{
    foreach (gem : app.gems.loaded)
    {
        if (gem.path != path) continue;
        app.log.info("Gem file '%s' changed.", path);
        (void)gem.try_reload(); // The log says why it did not reload.
        return;
    }
}

<*
 @param [&inout] self
 @param [&inout] gem
*>
fn void Loader.start(&self, gems::Gem* gem)
{
    if (gem.has_the_entities()) gem.owner.world.unload_all();
    gem.load();
    self.loaded.push(gem);
}

<*
 Closes each library that no gem uses, and deletes its copy. No code of a gem can be running.

 @param [&inout] self
 @param [&inout] app
*>
fn void Loader.close_unused(&self, app::Application* app)
{
    foreach (library : self.unused)
    {
        if (library.lib) app.libraries.close(library.lib);
        if (!library.loaded_from) continue;
        app.files.delete_file(library.loaded_from);
        library.loaded_from.free(self.unused.allocator);
    }
    self.unused.clear();
}

<*
 Gives a loaded gem that requires `gem`, or null.

 @param [&in] self
 @param [&in] gem
*>
fn gems::Gem* Loader.dependent_of(&self, gems::Gem* gem)
{
    foreach (other : self.loaded)
    {
        if (other == gem) continue;
        foreach (needed : other.desc.requires())
        {
            if (needed == gem.desc.name) return other;
        }
    }
    return null;
}

<*
 Says if each gem that `gem` requires is loaded.

 @param [&in] self
 @param [&in] gem
*>
fn bool Loader.has_requirements_of(&self, gems::Gem* gem)
{
    foreach (needed : gem.desc.requires()) if (!self.find(needed)) return false;
    return true;
}

<*
 Opens the library of a gem and reads its description. `load` then starts the gem.

 @param [&inout] app
 @return? NOT_A_GEM, WRONG_ABI, platform::FILE_NOT_FOUND, platform::LIBRARY_NOT_OPENED
*>
fn gems::Gem*? try_open_gem(app::Application* app, String path)
{
    Allocator allocator = app.memory.allocator(DYNAMIC_LIBRARY);
    gems::Gem* gem = alloc::new(allocator, gems::Gem, { .owner = app, .path = path.copy(allocator) });
    gem.memory.init(allocator, allocator.type);
    gem.registrations.init(allocator, 0);

    defer catch gem.free();
    if (catch err = gem.try_open_lib())
    {
        app.log.error("Gem '%s' did not open: %s", path, err);
        return err~;
    }
    return gem;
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
