<* One gem: its library, its description and its reload. *>
module magic::gems;
import std::collections::list, magic;

<* The library has no entry point or describes nothing, or it has a different ABI version. *>
excuse NOT_A_GEM, WRONG_ABI @private;

<* One registration for events. *>
struct Listening @private
{
    void* listener;
    events::Hook hook;
    events::Code code;
    bool hears_each_event; // `code` has no meaning.
}

<* One gem of an app. *>
struct Gem
{
    void* lib; // From `Libraries.open`. Null while the gem is not loaded.
    gems::Desc desc;
    String path; // The file of the gem. Owned.
    String loaded_from; // With hot reload, the copy of the file that is open. Owned.
    void* state; // The state slot, for the gem to use. It stays across a hot reload.
    memory::Ledger memory; // What the gem allocates from. The gem must free all of it before it is gone.
    // What the gem registered. The gem core removes it, because a call to a function of a closed library is a crash.
    List{gems::Listening} listenings;
    List{debug::Logger} loggers;
    List{cli::Command} commands;
    List{assets::Loader} asset_loaders;
    gems::FileWatch watch;
    app::Application* owner;
}

<*
 Gives the gem a new library from its file, with a hot reload if that is possible.

 @param [&inout] self
 @return "WARM if the reload waits for a warm reload of the app at the end of the frame"
*>
fn gems::ReloadKind Gem.reload(&self) => @pool()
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
    gems::Gem* dependent = required_by(&app.gems, self);
    if (dependent)
    {
        app.request_warm_reload(string::tformat("gem '%s' is required by '%s'", self.desc.name, dependent.desc.name));
        return WARM;
    }
    hot_reload(self);
    return HOT;
}

<*
 Registers `hook` for the events of `code`, or for each event if there is no `code`, until the gem unloads.

 @param [&inout] self
 @param [in] listener : "given to the hook with each event"
 @require hook != null
*>
macro void Gem.listen(&self, void* listener, events::Hook hook, events::Code code = ...)
{
    $if $defined(code):
        self.owner.events.listen(listener, hook, code);
        self.listenings.push({ .listener = listener, .hook = hook, .code = code });
    $else
        self.owner.events.listen(listener, hook);
        self.listenings.push({ .listener = listener, .hook = hook, .hears_each_event = true });
    $endif
}

<*
 Registers `logger` with the log of the app until the gem unloads.

 @param [&inout] self
 @param [in] context : "given to the logger with each line"
 @require logger != null
*>
fn void Gem.register_logger(&self, debug::Logger logger, void* context = null)
{
    self.owner.log.register(logger, context);
    self.loggers.push(logger);
}

<*
 Registers `command` with the app until the gem unloads.

 @param [&inout] self
 @return "true if the command is registered"
 @require command.name.len > 0 : "a command has a name"
 @require command.action != null
*>
fn bool Gem.register_command(&self, cli::Command command)
{
    if (!self.owner.commands.registry.register(command, &self.owner.log)) return false;
    self.commands.push(command);
    return true;
}

<*
 Makes `loader` the loader of its asset type until the gem unloads. The engine then frees the assets that it loaded.

 @param [&inout] self
 @return "false if a different type with the same name has a loader, or if a loader calls this"
 @require loader.load != null
*>
fn bool Gem.register_asset_loader(&self, assets::Loader loader)
{
    if (!self.owner.assets.register(loader)) return false;
    self.asset_loaders.push(loader);
    return true;
}

module magic::gems @private;
import std::collections::list, magic;

<* @param [&in] self *>
fn bool is_loaded(gems::Gem* self) => self.lib != null;

<*
 Unloads the library of the gem and loads the new one while the app runs, and keeps the state slot.

 @param [&inout] self
*>
fn void hot_reload(gems::Gem* self)
{
    if (is_loaded(self)) deactivate(self);
    close_lib(self);

    if (catch err = open_lib(self))
    {
        close_lib(self); // The copy of the file is there, also when the library did not open.
        self.owner.log.error(
            "Gem '%s' did not reload and is now unloaded: %s. What it implemented is back to the defaults.",
            self.path,
            err
        );
        return;
    }
    if (catch read_desc(self))
    {
        close_lib(self);
        self.owner.log.error("Gem '%s' reopened but did not attach, and is now unloaded.", self.path);
        return;
    }

    activate(self, "Hot reloaded");
}

<*
 Runs `on_unload`, removes each thing that the gem replaced or registered, and frees the gem.

 @param [&inout] self : "freed: not to be used afterwards"
*>
fn void unload_gem(gems::Gem* self)
{
    if (is_loaded(self))
    {
        self.owner.log.info("Unloading gem '%s' %s by %s.", self.desc.name, self.desc.version, self.desc.author);
        deactivate(self);
    }
    free_gem(self);
}

<* @param [&inout] self : "freed: not to be used afterwards" *>
fn void free_gem(gems::Gem* self)
{
    Allocator allocator = self.owner.memory.allocator(DYNAMIC_LIBRARY);
    close_lib(self);
    self.memory.free(&self.owner.log, self.path);
    self.listenings.free();
    self.loggers.free();
    self.commands.free();
    self.asset_loaders.free();
    self.path.free(allocator);
    alloc::free(allocator, self);
}

<*
 @param [&inout] self
 @return? platform::FILE_NOT_FOUND, platform::LIBRARY_NOT_OPENED
*>
fn void? open_lib(gems::Gem* self) => @pool()
{
    String opened = self.path;
    $if HOT_RELOAD:
        // The gem opens from a copy, so that a build can write the file while the gem is loaded.
        opened = string::tformat("%s.%d.tmp", self.path, self.owner.gems.copies++);
        if (!self.owner.files.copy_file(self.path, opened)) return platform::FILE_NOT_FOUND~;
        self.loaded_from = opened.copy(self.owner.memory.allocator(DYNAMIC_LIBRARY));
    $endif

    // The stamp comes before the open, so that a later build is a change.
    self.watch = { .seen = self.owner.files.modified_time(self.path) };
    self.lib = self.owner.libraries.open(opened)!;
}

<* @param [&inout] self *>
fn void close_lib(gems::Gem* self)
{
    if (is_loaded(self)) self.owner.libraries.close(self.lib);
    self.lib = null;
    self.desc = {};
    $if HOT_RELOAD:
        if (self.loaded_from)
        {
            self.owner.files.delete_file(self.loaded_from);
            self.loaded_from.free(self.owner.memory.allocator(DYNAMIC_LIBRARY));
            self.loaded_from = {};
        }
    $endif
}

<*
 @param [&inout] self
 @return? NOT_A_GEM, WRONG_ABI
*>
fn void? read_desc(gems::Gem* self)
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
 Puts the functions of the gem in place and runs `on_load`.

 @param [&inout] self
 @param verb : "what occurred to the gem, for the log"
*>
fn void activate(gems::Gem* self, String verb = "Loaded")
{
    bind(self);
    if (self.desc.hooks.on_load) self.desc.hooks.on_load(self);
    self.owner.log.info("%s gem '%s' %s by %s.", verb, self.desc.name, self.desc.version, self.desc.author);
}

<*
 Runs `on_unload` and removes each thing that the gem replaced or registered.

 @param [&inout] self
*>
fn void deactivate(gems::Gem* self)
{
    if (self.desc.hooks.on_unload) self.desc.hooks.on_unload(self);
    unbind(self);
    unregister(self);
}

<*
 Puts each function of the gem into the `Api` entry that it replaces.

 @param [&in] self
*>
fn void bind(gems::Gem* self)
{
    foreach (entry : self.desc.implements())
    {
        gems::ApiFn*? api_fn = self.owner.apis.find(entry.name);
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
 Gives its fallback back to each `Api` entry that has a function of this gem.

 @param [&in] self
*>
fn void unbind(gems::Gem* self)
{
    foreach (entry : self.desc.implements())
    {
        gems::ApiFn*? api_fn = self.owner.apis.find(entry.name);
        if (try api_fn && *api_fn.address == entry.address) *api_fn.address = api_fn.fallback;
    }
}

<*
 Removes each thing that the gem registered with its `Gem`.

 @param [&inout] self
*>
fn void unregister(gems::Gem* self)
{
    app::Application* app = self.owner;
    foreach (listening : self.listenings)
    {
        if (listening.hears_each_event)
        {
            app.events.stop_listening(listening.listener, listening.hook);
            continue;
        }
        app.events.stop_listening(listening.listener, listening.hook, listening.code);
    }
    foreach (logger : self.loggers) app.log.unregister(logger);
    foreach (loader : self.asset_loaders) app.assets.unregister(loader);
    foreach (command : self.commands)
    {
        // The gem can remove its command early, and then the name can belong to a different command.
        cli::Command*? registered = app.commands.registry.find(command.name);
        if (try registered && registered.action == command.action) app.commands.registry.unregister(command.name);
    }
    self.listenings.clear();
    self.loggers.clear();
    self.commands.clear();
    self.asset_loaders.clear();
}
