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
    app::Application* app;

    // The library.
    void* library; // From `Libraries.try_open`.
    gems::Description description;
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
    if (self.description.state.size && !self.state)
    {
        self.state = alloc::calloc(self.memory.allocator(DYNAMIC_LIBRARY), self.description.state.size);
    }
    if (self.description.hooks.on_load) self.description.hooks.on_load(self);
    gems::Description* about = &self.description;
    self.app.log.info("%s gem '%s' %s by %s.", verb, about.name, about.version, about.author);
}

<*
 Frees the assets that the gem loaded, runs `on_unload` and removes each thing that the gem replaced or registered. The
 state stays, and `load` can start the gem again. To remove the gem, call `Loader.unload`.

 @param [&inout] self
*>
fn void Gem.unload(&self)
{
    // Before `on_unload`, which can close the library that frees the assets.
    foreach_r (&made : self.registrations) if (made.kind == ASSET_SERIALIZER) made.undo(self.app);
    if (self.description.hooks.on_unload) self.description.hooks.on_unload(self);
    self.unbind();
    foreach_r (&made : self.registrations) if (made.kind != ASSET_SERIALIZER) made.undo(self.app);
    self.registrations.clear();
}

<*
 Frees the state, releases the library and frees the gem. Stops the app if the gem did not free all its memory.
 A game calls `Loader.unload`, because the loader must not keep a gem that is freed.

 @param [&inout] self : "unloaded, or never loaded; not to be used afterwards"
*>
fn void Gem.free(&self)
{
    if (self.state && self.description.state.size)
    {
        if (self.description.state.free) self.description.state.free(self.state);
        alloc::free(self.memory.allocator(DYNAMIC_LIBRARY), self.state);
    }

    Allocator allocator = self.app.memory.allocator(DYNAMIC_LIBRARY);
    self.release_library();
    self.memory.free(&self.app.log, self.path);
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
    app::Application* app = self.app;
    // A warm reload that is already due reloads this gem too.
    if (app.state == RELOADING) return WARM;

    if (self.description.reload == WARM)
    {
        app.request_warm_reload(string::tformat("gem '%s' can only be warm reloaded", self.description.name));
        return WARM;
    }
    // A gem that requires this gem can hold data that this gem gave it.
    gems::Gem* dependent = app.gems.dependent_of(self);
    if (dependent)
    {
        String needed_by = dependent.description.name;
        app.request_warm_reload(string::tformat("gem '%s' is required by '%s'", self.description.name, needed_by));
        return WARM;
    }
    return self.try_hot_reload();
}

<*
 Registers `hook` for the events of the type that it takes, or for each event if it takes an `events::Event`, until the
 gem unloads.

 @param [&inout] self
 @param listener : "given to the hook with each event; must stay in memory until the gem unloads"
 @param hook : "an `events::ListenerHook` for the type of `listener`"
*>
macro void Gem.register_listener(&self, listener, hook)
{
    events::Registration listening = events::registration(listener, hook);
    self.app.events.add_listener(listening);
    self.registrations.push({ .kind = LISTENING, .listening = listening });
}

<*
 Runs `hook` after each change of the file `path`, or of a file in the folder `path`, until the gem unloads.

 @param [&inout] self
 @param listener : "given to the hook with each change; must stay in memory until the gem unloads"
 @param hook : "a `platform::FileListenerHook` for the type of `listener`"
*>
macro void Gem.watch(&self, String path, listener, hook)
{
    platform::FileListenerHook{void} untyped = platform::untyped_file_hook(listener, hook);
    String kept = self.app.files.add_watch(path, listener, untyped);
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
    self.app.log.register_sink(sink);
    self.registrations.push({ .kind = LOG_SINK, .log_sink = sink });
}

<*
 Registers `thing` with the app until the gem unloads:

 - a `cli::Command`
 - an `assets::Serializer`. The engine frees the assets that it loaded before `on_unload`.
 - an `assets::Baker`, which gets the state of the gem in `bake.state`
 - an `assets::TraitType`, so that a meta file can name it
 - an `ecs::ComponentType`, so that an entity of a file can name it

     gem.register(assets::baker{assets::Model}(&try_make_levels));

 An asset bakes again after a change of the `source_version` of the gem that has its serializer or its baker.

 @param [&inout] self
 @return "false if the app refuses it, such as for a name that is taken; the log says why"
*>
macro bool Gem.register(&self, thing)
{
    $switch $Typeof(thing):
        $case cli::Command: return self.add_command(thing);
        $case assets::Serializer: return self.add_serializer(thing);
        $case assets::Baker: return self.add_baker(thing);
        $case assets::TraitType: return self.add_trait(thing);
        $case ecs::ComponentType: return self.add_component(thing);
        $default: $error "A gem registers a command, a serializer, a baker, a trait type or a component type.";
    $endswitch
}

// --- Private API ---

module magic::gems @private;
import std::collections::list, magic;

<*
 @param [&inout] self
 @require command.name.len > 0 : "a command has a name"
 @require command.has_action()
*>
fn bool Gem.add_command(&self, cli::Command command)
{
    if (!self.app.commands.registry.register(command, &self.app.log)) return false;
    self.registrations.push({ .kind = COMMAND, .command = command });
    return true;
}

<*
 @param [&inout] self
 @require serializer.load != null
*>
fn bool Gem.add_serializer(&self, assets::Serializer serializer)
{
    serializer.version = self.version_with(serializer.version);
    if (!self.app.assets.register_serializer(serializer)) return false;
    self.registrations.push({ .kind = ASSET_SERIALIZER, .asset_serializer = serializer });
    return true;
}

<*
 @param [&inout] self
 @require baker.bake != null
*>
fn bool Gem.add_baker(&self, assets::Baker baker)
{
    baker.version = self.version_with(baker.version);
    baker.state = self.state;
    self.app.assets.register_baker(baker);
    self.registrations.push({ .kind = BAKER, .baker = baker });
    return true;
}

<* @param [&inout] self *>
fn bool Gem.add_trait(&self, assets::TraitType type)
{
    if (!self.app.assets.register_trait(type)) return false;
    self.registrations.push({ .kind = ASSET_TRAIT, .asset_trait = type });
    return true;
}

<* @param [&inout] self *>
fn bool Gem.add_component(&self, ecs::ComponentType type)
{
    if (!self.app.world.register_component(type)) return false;
    self.registrations.push({ .kind = COMPONENT_TYPE, .component_type = type });
    return true;
}

<*
 Gives the version of a thing that the gem registers, which is new after a change of the thing or of the gem.

 @param [&in] self
*>
fn ulong Gem.version_with(&self, ulong version) => version * 31 + self.description.source_version;

<*
 Swaps the library of the gem for the new one while the app runs, and keeps the state.

 @param [&inout] self
 @return "WARM if the old state does not fit the new library"
 @return? NOT_A_GEM, WRONG_ABI, platform::FILE_NOT_FOUND, platform::LIBRARY_NOT_OPENED
*>
fn gems::ReloadKind? Gem.try_hot_reload(&self) => @pool()
{
    debug::Log* log = &self.app.log;
    gems::Gem next = { .app = self.app, .path = self.path };
    // From a copy in each build, because a second open of the same file gives the library that is open.
    if (catch err = next.try_open_library(from_copy: true))
    {
        next.release_library(); // The copy of the file is there, also when the library did not open.
        log.error("Gem '%s' did not reload, so the old one stays: %s", self.path, err);
        return err~;
    }
    if (next.description.state.size != self.description.state.size)
    {
        next.release_library();
        self.app.request_warm_reload(string::tformat("the state of gem '%s' has a new size", self.description.name));
        return WARM;
    }

    // While the old functions of the entities are there. If both builds have them, the state keeps the entities.
    if (self.has_entities_api() != next.has_entities_api()) self.app.world.unload_all();
    self.unload();
    self.release_library();
    self.library = next.library;
    self.description = next.description;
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
fn void? Gem.try_open_library(&self, bool from_copy = build::HOT_RELOAD) => @pool()
{
    String opened = self.path;
    // An app that bakes is there while the one that a person looks at runs, which has copies with the same names.
    if (from_copy && !self.app.bake.is_due)
    {
        opened = string::tformat("%s.%d.tmp", self.path, self.app.gems.copies++);
        if (!self.app.files.copy_file(self.path, opened))
        {
            return platform::FILE_NOT_FOUND~;
        }
        self.loaded_from = opened.copy(self.app.memory.allocator(DYNAMIC_LIBRARY));
    }

    self.library = self.app.libraries.try_open(opened)!;
    return self.try_read_description();
}

<*
 Gives the library to the loader, which closes it at the end of the frame. The code that calls this can be in it.

 @param [&inout] self
*>
fn void Gem.release_library(&self)
{
    self.app.gems.unused_libraries.push({ .library = self.library, .loaded_from = self.loaded_from });
    self.library = null;
    self.loaded_from = {};
    self.description = {};
}

<*
 @param [&inout] self
 @return? NOT_A_GEM, WRONG_ABI
*>
fn void? Gem.try_read_description(&self)
{
    void* describe_export = self.app.libraries.find_symbol(self.library, ENTRY_POINT);
    if (!describe_export)
    {
        self.app.log.error("'%s' is not a gem: no %s export.", self.path, ENTRY_POINT);
        return NOT_A_GEM~;
    }

    uint abi = ((gems::DescribeFn)describe_export)(&self.description, ABI_VERSION);
    if (abi != ABI_VERSION)
    {
        self.app.log.error(
            "Gem '%s' was built against gem ABI %d, this engine speaks %d.",
            self.path,
            abi,
            ABI_VERSION
        );
        return WRONG_ABI~;
    }

    if (!self.description.name)
    {
        self.app.log.error("'%s' is not a gem: %s described nothing.", self.path, ENTRY_POINT);
        return NOT_A_GEM~;
    }
}

<*
 Puts each function of the gem into the `Api` entry that it replaces.

 @param [&in] self
*>
fn void Gem.bind(&self)
{
    foreach (entry : self.description.implements())
    {
        gems::ApiFn*? api_fn = self.app.apis.try_find(entry.name);
        if (catch api_fn)
        {
            self.app.log.warn(
                "Gem '%s' implements '%s', which no registered Api has.",
                self.description.name,
                entry.name
            );
            continue;
        }
        void* bound = *api_fn.address;
        if (bound && bound != api_fn.fallback && bound != entry.address)
        {
            self.app.log.warn("Gem '%s' is taking over '%s' from another provider.", self.description.name, entry.name);
        }
        *api_fn.address = entry.address;
    }
}

<*
 Says if the gem replaces the functions of the entities. The world must have no domain when they change, because the
 id of an entity can name a different one after it.

 @param [&in] self
*>
fn bool Gem.has_entities_api(&self)
{
    foreach (entry : self.description.implements()) if (entry.name.starts_with(ecs::EntitiesApi::qname)) return true;
    return false;
}

<*
 Gives its fallback back to each `Api` entry that has a function of this gem.

 @param [&in] self
*>
fn void Gem.unbind(&self)
{
    foreach (entry : self.description.implements())
    {
        gems::ApiFn*? api_fn = self.app.apis.try_find(entry.name);
        if (try api_fn && *api_fn.address == entry.address)
        {
            *api_fn.address = api_fn.fallback;
        }
    }
}
