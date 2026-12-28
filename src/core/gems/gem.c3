<* One gem: its library, its description and its reload. *>
module magic::gems;
import std::io, std::collections::list, magic::app, magic::memory, magic::platform;

<* The library has no entry point or describes nothing, or it has a different ABI version. *>
excuse NOT_A_GEM, WRONG_ABI @private;

<* One gem of an app. *>
struct Gem
{
    void* lib; // From `Libraries.open`. Null while the gem is not loaded.
    gems::Desc desc;
    String path; // The file of the gem. Owned.
    String loaded_from; // With hot reload, the copy of the file that is open. Owned.
    void* state; // The state slot that the hooks of the gem get.
    void* base; // From `Libraries.library_of`, for the sweep before the library closes.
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

module magic::gems @private;
import std::io, std::collections::list, magic::app, magic::memory, magic::platform;

<* @param [&in] self *>
fn bool is_loaded(gems::Gem* self) => self.lib != null;

<*
 Unloads the library of the gem and loads the new one while the app runs, and keeps the state slot.

 @param [&inout] self
*>
fn void hot_reload(gems::Gem* self)
{
    if (is_loaded(self))
    {
        if (self.desc.hooks.on_unload) self.desc.hooks.on_unload(self.owner, &self.state);
        unbind(self);
        sweep(self);
        close_lib(self);
    }

    if (catch open_lib(self))
    {
        self.owner.log.error(
            "Gem '%s' did not reload and is now unloaded. What it implemented is back to the defaults.",
            self.path
        );
        return;
    }
    if (catch read_desc(self))
    {
        close_lib(self);
        self.owner.log.error("Gem '%s' reopened but did not attach, and is now unloaded.", self.path);
        return;
    }

    bind(self);
    if (self.desc.hooks.on_load) self.desc.hooks.on_load(self.owner, &self.state);
    self.owner.log.info("Hot reloaded gem '%s' %s by %s.", self.desc.name, self.desc.version, self.desc.author);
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
        if (self.desc.hooks.on_unload) self.desc.hooks.on_unload(self.owner, &self.state);
        unbind(self);
        sweep(self);
    }
    free_gem(self);
}

<* @param [&inout] self : "freed: not to be used afterwards" *>
fn void free_gem(gems::Gem* self)
{
    Allocator allocator = self.owner.memory.allocator(DYNAMIC_LIBRARY);
    close_lib(self);
    self.path.free(allocator);
    alloc::free(allocator, self);
}

<*
 @param [&inout] self
 @return? io::FILE_NOT_FOUND
*>
fn void? open_lib(gems::Gem* self) => @pool()
{
    String opened = self.path;
    $if HOT_RELOAD:
        // The gem opens from a copy, so that a build can write the file while the gem is loaded.
        opened = string::tformat("%s.%d.tmp", self.path, self.owner.gems.copies++);
        if (!self.owner.files.copy_file(self.path, opened)) return io::FILE_NOT_FOUND~;
    $endif

    // The stamp comes before the open, so that a later build is a change.
    self.watch = { .seen = self.owner.files.modified_time(self.path) };
    self.lib = self.owner.libraries.open(opened);
    $if HOT_RELOAD:
        self.loaded_from = opened.copy(self.owner.memory.allocator(DYNAMIC_LIBRARY));
    $endif
    if (!self.lib) return io::FILE_NOT_FOUND~;
}

<* @param [&inout] self *>
fn void close_lib(gems::Gem* self)
{
    if (is_loaded(self)) self.owner.libraries.close(self.lib);
    self.lib = null;
    self.desc = {};
    self.base = null;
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
    platform::Libraries* libraries = &self.owner.libraries;
    void* describe_export = libraries.find_symbol(self.lib, ENTRY_POINT);
    if (!describe_export)
    {
        self.owner.log.error("'%s' is not a gem: no %s export.", self.path, ENTRY_POINT);
        return NOT_A_GEM~;
    }
    self.base = libraries.library_of(describe_export);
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

<* @param [&inout] self *>
fn void activate(gems::Gem* self)
{
    bind(self);
    if (self.desc.hooks.on_load) self.desc.hooks.on_load(self.owner, &self.state);
    self.owner.log.info("Loaded gem '%s' %s by %s.", self.desc.name, self.desc.version, self.desc.author);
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
        if (catch api_fn) continue;
        if (*api_fn.address == entry.address) *api_fn.address = api_fn.fallback;
    }
}

<*
 Removes each thing that the gem left registered, and warns about it.

 @param [&in] self
*>
fn void sweep(gems::Gem* self)
{
    // A call to a function of a closed library is a crash.
    if (!self.base) return;
    app::Application* app = self.owner;
    sz dropped = app.log.forget_library(
        &app.libraries,
        self.base
    ) + app.events.forget_library(
        &app.libraries,
        self.base
    ) + app.commands.registry.forget_library(
        &app.libraries,
        self.base
    ) + app.apis.reset_in_library(&app.libraries, self.base);
    if (dropped)
    {
        self.owner.log.warn(
            "Gem '%s' left %d callback(s) registered after on_unload; they were dropped before it was unmapped.",
            self.desc.name,
            dropped
        );
    }
}
