<* One gem: its library, its description and its reload. *>
module magic::gems;
import std::collections::list, magic;

// --- Constants and faults ---

<* The library has no entry point or describes nothing, or it has a different ABI version. *>
excuse NOT_A_GEM, WRONG_ABI @private;

// --- Types ---

<* One gem of an app. *>
struct Gem
{
    app::Application* owner;

    // The library.
    void* lib; // From `Libraries.try_open`.
    gems::Desc desc;
    String path; // The file of the gem. Owned.
    String loaded_from; // The copy of the file that is open. Empty if the file itself is open. Owned.

    // The state that the gem describes with `gems::@state`, zero at the first `on_load`. It stays across a hot reload,
    // so it must not hold what closes with the library: a function, a constant text or type data of the gem. An `any`,
    // a `typeid` and an allocator that the gem makes have type data. The allocators of `memory` can stay.
    void* state;
    memory::Ledger memory; // What the gem allocates from. The gem must free all of it before it is gone.

    // What the gem registered. The gem core removes it, because a call to a function of a closed library is a crash.
    List{gems::Registration} registrations;
}

// --- Public API ---

<*
 Puts the functions of the gem in place, makes its state if there is none, and runs `on_load`.

 @param [&inout] self
 @param verb : "what occurred to the gem, for the log"
*>
fn void Gem.load(&self, String verb = "Loaded")
{
    self.bind();
    if (self.desc.state.size && !self.state)
    {
        self.state = alloc::calloc(self.memory.allocator(DYNAMIC_LIBRARY), self.desc.state.size);
    }
    if (self.desc.hooks.on_load) self.desc.hooks.on_load(self);
    self.owner.log.info("%s gem '%s' %s by %s.", verb, self.desc.name, self.desc.version, self.desc.author);
}

<*
 Frees the assets that the gem loaded, runs `on_unload` and removes each thing that the gem replaced or registered. The
 state stays, and `load` can start the gem again. To remove the gem, call `Loader.unload`.

 @param [&inout] self
*>
fn void Gem.unload(&self)
{
    // Before `on_unload`, which can close the library that frees the assets.
    foreach_r (&made : self.registrations) if (made.kind == ASSET_LOADER) made.undo(self.owner);
    if (self.desc.hooks.on_unload) self.desc.hooks.on_unload(self);
    self.unbind();
    foreach_r (&made : self.registrations) if (made.kind != ASSET_LOADER) made.undo(self.owner);
    self.registrations.clear();
}

<*
 Frees the state, releases the library and frees the gem. Stops the app if the gem did not free all its memory.
 A game calls `Loader.unload`, because the loader must not keep a gem that is freed.

 @param [&inout] self : "unloaded, or never loaded; not to be used afterwards"
*>
fn void Gem.free(&self)
{
    if (self.state && self.desc.state.size)
    {
        if (self.desc.state.free) self.desc.state.free(self.state);
        alloc::free(self.memory.allocator(DYNAMIC_LIBRARY), self.state);
    }

    Allocator allocator = self.owner.memory.allocator(DYNAMIC_LIBRARY);
    self.release_lib();
    self.memory.free(&self.owner.log, self.path);
    self.registrations.free();
    self.path.free(allocator);
    alloc::free(allocator, self);
}

<*
 Gives the gem a new library from its file, with a hot reload if that is possible. If the new library does not open,
 the gem stays as it is.

 @param [&inout] self
 @return "WARM if the reload waits for a warm reload of the app at the end of the frame"
 @return? NOT_A_GEM, WRONG_ABI, platform::FILE_NOT_FOUND, platform::LIBRARY_NOT_OPENED
*>
fn gems::ReloadKind? Gem.try_reload(&self) => @pool()
{
    app::Application* app = self.owner;
    // A warm reload that is already due reloads this gem too.
    if (app.state == RELOADING) return WARM;

    if (self.desc.reload == WARM)
    {
        app.request_warm_reload(string::tformat("gem '%s' can only be warm reloaded", self.desc.name));
        return WARM;
    }
    // A gem that requires this gem can hold data that this gem gave it.
    gems::Gem* dependent = app.gems.dependent_of(self);
    if (dependent)
    {
        app.request_warm_reload(string::tformat("gem '%s' is required by '%s'", self.desc.name, dependent.desc.name));
        return WARM;
    }
    return self.try_hot_reload();
}

<*
 Registers `hook` for the events of `code`, or for each event if there is no `code`, until the gem unloads.

 @param [&inout] self
 @param listener : "given to the hook with each event; must stay in memory until the gem unloads"
 @param hook : "an `events::ListenerHook` for the type of `listener`"
*>
macro void Gem.register_listener(&self, listener, hook, events::Code code = ...)
{
    events::Hook untyped = events::untyped_hook(listener, hook);
    $if $defined(code):
        self.owner.events.register(listener, hook, code);
        self.registrations.push({ .kind = LISTENING, .listening = { listener, untyped, code, false } });
    $else
        self.owner.events.register(listener, hook);
        self.registrations.push({ .kind = LISTENING, .listening = { listener, untyped, {}, true } });
    $endif
}

<*
 Runs `hook` after each change of the file `path`, or of a file in the folder `path`, until the gem unloads.

 @param [&inout] self
 @param listener : "given to the hook with each change; must stay in memory until the gem unloads"
 @param hook : "a `platform::FileListenerHook` for the type of `listener`"
*>
macro void Gem.watch(&self, String path, listener, hook)
{
    platform::FileHook untyped = platform::untyped_file_hook(listener, hook);
    String kept = self.owner.files.add_watch(path, listener, untyped);
    self.registrations.push({ .kind = FILE_WATCH, .file_watch = { kept, listener, untyped } });
}

<*
 Gives each log line of the app to `sink` until the gem unloads.

 @param [&inout] self
 @param sink : "must stay in memory until the gem unloads, such as in its state"
 @require sink != null
*>
fn void Gem.register_log_sink(&self, debug::LogSink sink)
{
    self.owner.log.register_sink(sink);
    self.registrations.push({ .kind = LOG_SINK, .log_sink = sink });
}

<*
 Registers `command` with the app until the gem unloads.

 @param [&inout] self
 @return "true if the command is registered"
 @require command.name.len > 0 : "a command has a name"
 @require command.has_action()
*>
fn bool Gem.register_command(&self, cli::Command command)
{
    if (!self.owner.commands.registry.register(command, &self.owner.log))
    {
        return false;
    }
    self.registrations.push({ .kind = COMMAND, .command = command });
    return true;
}

<*
 Registers `loader` until the gem unloads. The engine then frees the assets that it loaded, before `on_unload`.

 @param [&inout] self
 @return "false if a loader calls this"
 @require loader.load != null
*>
fn bool Gem.register_asset_loader(&self, assets::Loader loader)
{
    if (!self.owner.assets.register_loader(loader)) return false;
    self.registrations.push({ .kind = ASSET_LOADER, .asset_loader = loader });
    return true;
}

<*
 Lets a file name the component type until the gem unloads.

 @param [&inout] self
 @return "false if a type with the same name in a different module is there"
*>
fn bool Gem.register_component(&self, ecs::ComponentType type)
{
    if (!self.owner.world.register(type)) return false;
    self.registrations.push({ .kind = COMPONENT_TYPE, .component_type = type });
    return true;
}

// --- Private API ---

module magic::gems @private;
import std::collections::list, magic;

<*
 Swaps the library of the gem for the new one while the app runs, and keeps the state.

 @param [&inout] self
 @return "WARM if the old state does not fit the new library"
 @return? NOT_A_GEM, WRONG_ABI, platform::FILE_NOT_FOUND, platform::LIBRARY_NOT_OPENED
*>
fn gems::ReloadKind? Gem.try_hot_reload(&self) => @pool()
{
    debug::Log* log = &self.owner.log;
    gems::Gem next = { .owner = self.owner, .path = self.path };
    // From a copy in each build, because a second open of the same file gives the library that is open.
    if (catch err = next.try_open_lib(from_copy: true))
    {
        next.release_lib(); // The copy of the file is there, also when the library did not open.
        log.error("Gem '%s' did not reload, so the old one stays: %s", self.path, err);
        return err~;
    }
    if (next.desc.state.size != self.desc.state.size)
    {
        next.release_lib();
        self.owner.request_warm_reload(string::tformat("the state of gem '%s' has a new size", self.desc.name));
        return WARM;
    }

    // While the old functions of the entities are there. If both builds have them, the state keeps the entities.
    if (self.has_the_entities() != next.has_the_entities()) self.owner.world.unload_all();
    self.unload();
    self.release_lib();
    self.lib = next.lib;
    self.desc = next.desc;
    self.loaded_from = next.loaded_from;
    self.load("Hot reloaded");
    return HOT;
}

<*
 Opens the library and reads its description.

 @param [&inout] self
 @param from_copy : "so that a build can write the file while the gem is loaded"
 @return? NOT_A_GEM, WRONG_ABI, platform::FILE_NOT_FOUND, platform::LIBRARY_NOT_OPENED
*>
fn void? Gem.try_open_lib(&self, bool from_copy = app::HOT_RELOAD) => @pool()
{
    String opened = self.path;
    if (from_copy)
    {
        opened = string::tformat("%s.%d.tmp", self.path, self.owner.gems.copies++);
        if (!self.owner.files.copy_file(self.path, opened))
        {
            return platform::FILE_NOT_FOUND~;
        }
        self.loaded_from = opened.copy(self.owner.memory.allocator(DYNAMIC_LIBRARY));
    }

    self.lib = self.owner.libraries.try_open(opened)!;
    return self.try_read_desc();
}

<*
 Gives the library to the loader, which closes it at the end of the frame. The code that calls this can be in it.

 @param [&inout] self
*>
fn void Gem.release_lib(&self)
{
    self.owner.gems.unused.push({ .lib = self.lib, .loaded_from = self.loaded_from });
    self.lib = null;
    self.loaded_from = {};
    self.desc = {};
}

<*
 @param [&inout] self
 @return? NOT_A_GEM, WRONG_ABI
*>
fn void? Gem.try_read_desc(&self)
{
    void* describe_export = self.owner.libraries.find_symbol(self.lib, ENTRY_POINT);
    if (!describe_export)
    {
        self.owner.log.error("'%s' is not a gem: no %s export.", self.path, ENTRY_POINT);
        return NOT_A_GEM~;
    }

    uint abi = ((gems::DescribeFn)describe_export)(&self.desc, ABI_VERSION);
    if (abi != ABI_VERSION)
    {
        self.owner.log.error(
            "Gem '%s' was built against gem ABI %d, this engine speaks %d.",
            self.path,
            abi,
            ABI_VERSION
        );
        return WRONG_ABI~;
    }

    if (!self.desc.name)
    {
        self.owner.log.error("'%s' is not a gem: %s described nothing.", self.path, ENTRY_POINT);
        return NOT_A_GEM~;
    }
}

<*
 Puts each function of the gem into the `Api` entry that it replaces.

 @param [&in] self
*>
fn void Gem.bind(&self)
{
    foreach (entry : self.desc.implements())
    {
        gems::ApiFn*? api_fn = self.owner.apis.try_find(entry.name);
        if (catch api_fn)
        {
            self.owner.log.warn("Gem '%s' implements '%s', which no registered Api has.", self.desc.name, entry.name);
            continue;
        }
        void* bound = *api_fn.address;
        if (bound && bound != api_fn.fallback && bound != entry.address)
        {
            self.owner.log.warn("Gem '%s' is taking over '%s' from another provider.", self.desc.name, entry.name);
        }
        *api_fn.address = entry.address;
    }
}

<*
 Says if the gem replaces the functions of the entities. The world must have no domain when they change, because the
 id of an entity can name a different one after it.

 @param [&in] self
*>
fn bool Gem.has_the_entities(&self)
{
    foreach (entry : self.desc.implements()) if (entry.name.starts_with(ecs::EntitiesApi::qname)) return true;
    return false;
}

<*
 Gives its fallback back to each `Api` entry that has a function of this gem.

 @param [&in] self
*>
fn void Gem.unbind(&self)
{
    foreach (entry : self.desc.implements())
    {
        gems::ApiFn*? api_fn = self.owner.apis.try_find(entry.name);
        if (try api_fn && *api_fn.address == entry.address)
        {
            *api_fn.address = api_fn.fallback;
        }
    }
}
