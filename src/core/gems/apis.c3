<* The `Api` functions that a gem can replace, by name. *>
module magic::gems;
import std::collections::list, magic;

<* One function of an `Api` table. *>
struct ApiFn
{
    String name;
    void** address; // The entry of the table.
    void* fallback; // The function that the entry gets back when the gem that replaced it unloads.
}

<* Each `Api` function that the gems of the app can replace. *>
struct Apis
{
    List{gems::ApiFn} fns;
    debug::Log* log; // Not owned.
}

<*
 Registers each `Api` table of `app`, with its values as the fallbacks.

 @param [&inout] self
 @param [&inout] app
*>
fn void Apis.init(&self, app::Application* app)
{
    self.fns.init(app.memory.allocator(DYNAMIC_LIBRARY), 0);
    self.log = &app.log;
    self.register(&app.window.api);
    self.register(&app.input.api);
    self.register(&app.clock.api);
    self.register(&app.files.api);
    self.register(&app.libraries.api);
    self.register(&app.renderer.api);
}

<*
 Registers each entry of the table `api`, with its value as the fallback.

 @param [&inout] self
 @param [&inout] api
*>
macro void Apis.register(&self, api)
{
    // The name has the module of the table, such as `magic::platform::WindowApi.open`, so two tables share no name.
    var $Type = $Typeof(*api);
    $foreach $member : $Type::members:
        register_fn(self, $Type::qname +++ "." +++ $member.name, (void**)&api.$member, (void*)api.$member);
    $endforeach
}

<*
 @param [&in] self
 @return? NOT_FOUND
*>
fn gems::ApiFn*? Apis.find(&self, String name)
{
    foreach (&entry : self.fns)
    {
        if (entry.name == name) return entry;
    }
    return NOT_FOUND~;
}

<*
 Gives its fallback back to each entry that points into `library`.

 @param [&in] self
 @param [&inout] libraries
 @param [in] library : "a result of `Libraries.library_of`"
 @return "the number of entries that it changed"
*>
fn sz Apis.reset_in_library(&self, platform::Libraries* libraries, void* library)
{
    sz reset = 0;
    foreach (entry : self.fns)
    {
        if (!libraries.has_address(library, *entry.address)) continue;
        *entry.address = entry.fallback;
        reset++;
    }
    return reset;
}

<* @param [&inout] self *>
fn void Apis.free(&self) => self.fns.free();

module magic::gems @private;
import std::collections::list, magic;

<*
 Registers one function, and refuses a different function with a name that is taken.

 @param [&inout] self
 @param [&inout] address : "the entry of the table"
 @param [in] fallback
*>
fn void register_fn(gems::Apis* self, String name, void** address, void* fallback)
{
    foreach (entry : self.fns)
    {
        if (entry.name != name) continue;
        if (entry.address != address)
        {
            self.log.warn("Api function '%s' is already registered elsewhere; this one is dropped.", name);
        }
        return;
    }
    self.fns.push({ name, address, fallback });
}
