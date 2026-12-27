<* One loaded gem: its library, its description, and how it reloads. *>
module magic::gems;
import std::io, std::collections::list, magic::app, magic::memory, magic::platform;

excuse NOT_A_GEM, WRONG_ABI @private;

struct Gem
{
    void* lib;          // As the platform opened it; null while it is not loaded.
    Desc desc;
    String path;        // The file the gem came from. Owned.
    String loaded_from; // With hot reload, the numbered copy actually opened. Owned.
    void* state;        // The gem's own: its hooks are handed this slot.
    void* base;         // What the platform tells its code by: what the sweep before unmapping looks for.
    FileWatch watch;
    App* owner;
}

<*
 Give the gem a fresh library from its file. A gem that can only be warm
 reloaded, or that other gems require, gets a warm reload of the whole app at
 the end of the frame; any other gem is hot reloaded on the spot, unless a
 warm reload is already due.

 @param [&inout] self
 @return "how the gem is being reloaded"
*>
fn ReloadKind Gem.reload(&self) => @pool()
{
    App* app = self.owner;
    // A warm reload already due reloads this gem too.
    if (app.state == RELOADING) return WARM;

    if (self.desc.reload == WARM)
    {
        app.request_warm_reload(string::tformat("gem '%s' can only be warm reloaded", self.desc.name));
        return WARM;
    }
    // A gem another loaded gem requires is warm reloaded too: that gem may be
    // holding on to anything this one gave it.
    Gem* dependent = required_by(&app.gems, self);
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
fn bool is_loaded(Gem* self) => self.lib != null;

<*
 Swap the gem's library while the app runs: a full unload and load. The
 gem's state slot is kept, so the new library is handed what the old one left.

 @param [&inout] self
*>
fn void hot_reload(Gem* self)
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
            "Gem '%s' did not reload and is now unloaded. What it implemented is back to the defaults.", self.path);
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
 Run the gem's on_unload, take everything it implemented or left registered back,
 and free it.

 @param [&inout] self : "freed: not to be used afterwards"
*>
fn void unload_gem(Gem* self)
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
fn void free_gem(Gem* self)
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
fn void? open_lib(Gem* self) => @pool()
{
    String opened = self.path;
    $if HOT_RELOAD:
        // Opened from a numbered copy, so the original can be rebuilt while it is loaded.
        opened = string::tformat("%s.%d.tmp", self.path, self.owner.gems.copies++);
        if (!self.owner.platform.copy_file(self.path, opened)) return io::FILE_NOT_FOUND~;
    $endif

    // Stamped before opening: a rebuild landing after this is a change to pick up.
    self.watch = { .seen = self.owner.platform.modified_time(self.path) };
    self.lib = self.owner.platform.open_library(opened);
    $if HOT_RELOAD:
        self.loaded_from = opened.copy(self.owner.memory.allocator(DYNAMIC_LIBRARY));
    $endif
    if (!self.lib) return io::FILE_NOT_FOUND~;
}

<* @param [&inout] self *>
fn void close_lib(Gem* self)
{
    if (is_loaded(self)) self.owner.platform.close_library(self.lib);
    self.lib = null;
    self.desc = {};
    self.base = null;
    $if HOT_RELOAD:
        if (self.loaded_from)
        {
            self.owner.platform.delete_file(self.loaded_from);
            self.loaded_from.free(self.owner.memory.allocator(DYNAMIC_LIBRARY));
            self.loaded_from = {};
        }
    $endif
}

<*
 @param [&inout] self
 @return? NOT_A_GEM, WRONG_ABI
*>
fn void? read_desc(Gem* self)
{
    Platform* platform = &self.owner.platform;
    void* describe_export = platform.find_symbol(self.lib, ENTRY_POINT);
    if (!describe_export)
    {
        self.owner.log.error("'%s' is not a gem: no %s export.", self.path, ENTRY_POINT);
        return NOT_A_GEM~;
    }
    self.base = platform.library_of(describe_export);
    uint abi = ((DescribeFn)describe_export)(&self.desc, ABI_VERSION);
    if (abi != ABI_VERSION)
    {
        self.owner.log.error("Gem '%s' was built against gem ABI %d, this engine speaks %d.",
            self.path, abi, ABI_VERSION);
        return WRONG_ABI~;
    }
    if (!self.desc.name)
    {
        self.owner.log.error("'%s' is not a gem: %s described nothing.", self.path, ENTRY_POINT);
        return NOT_A_GEM~;
    }
}

<* @param [&in] self *>
fn void activate(Gem* self)
{
    bind(self);
    if (self.desc.hooks.on_load) self.desc.hooks.on_load(self.owner, &self.state);
    self.owner.log.info("Loaded gem '%s' %s by %s.", self.desc.name, self.desc.version, self.desc.author);
}

<* @param [&in] self *>
fn void bind(Gem* self)
{
    foreach (impl : self.desc.implements())
    {
        ApiFn*? entry = self.owner.apis.find(impl.name);
        if (catch entry)
        {
            self.owner.log.warn("Gem '%s' implements '%s', which no registered Api has.", self.desc.name, impl.name);
            continue;
        }
        void* bound = *entry.address;
        if (bound && bound != entry.fallback && bound != impl.address)
        {
            self.owner.log.warn("Gem '%s' is taking over '%s' from another provider.", self.desc.name, impl.name);
        }
        *entry.address = impl.address;
    }
}

<*
 Every Api function still pointing into this gem goes back to its fallback.

 @param [&in] self
*>
fn void unbind(Gem* self)
{
    foreach (impl : self.desc.implements())
    {
        if (try entry = self.owner.apis.find(impl.name))
        {
            if (*entry.address == impl.address) *entry.address = entry.fallback;
        }
    }
}

<*
 The safety net before the library goes: anything the gem left registered that
 still points into its code would be a call into unmapped memory. Dropped,
 and the gem named, so it can be fixed to clean up in on_unload.

 @param [&in] self
*>
fn void sweep(Gem* self)
{
    if (!self.base) return;
    App* app = self.owner;
    sz dropped = app.log.forget_library(&app.platform, self.base)
        + app.events.forget_library(&app.platform, self.base)
        + app.apis.reset_in_library(&app.platform, self.base);
    if (dropped)
    {
        self.owner.log.warn(
            "Gem '%s' left %d callback(s) registered after on_unload; they were dropped before it was unmapped.",
            self.desc.name, dropped);
    }
}
