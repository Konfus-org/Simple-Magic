<* The `Api` functions that a gem can replace, by name. *>
module magic::gems;
import std::collections::list, magic;

// --- Types ---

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
    List{gems::ApiFn} functions;
}

// --- Public API ---

<*
 Registers each `Api` table of `app`, with its values as the fallbacks.

 @param [&inout] self
 @param [&inout] app
*>
fn void Apis.init(&self, app::Application* app)
{
    self.functions.init(app.memory.allocator(DYNAMIC_LIBRARY), 0);
    self.register(&app.window.api, &app.log);
    self.register(&app.input.api, &app.log);
    self.register(&app.clock.api, &app.log);
    self.register(&app.files.api, &app.log);
    self.register(&app.libraries.api, &app.log);
    self.register(&app.threads.api, &app.log);
    self.register(&app.shader_compiler.api, &app.log);
    self.register(&app.simplifier.api, &app.log);
    self.register(&app.renderer.api, &app.log);
    self.register(&app.world.entities, &app.log);
}

<*
 Registers each entry of the table `api`, with its value as the fallback.

 @param [&inout] self
 @param [&inout] api
 @param [&inout] log : "gets a warning for an entry that is refused"
*>
macro void Apis.register(&self, api, debug::Log* log)
{
    // The name has the module of the table, such as `magic::platform::WindowApi.open`, so two tables share no name.
    var $Type = $Typeof(*api);
    $foreach $member : $Type::members:
        self.register_fn($Type::qname +++ "." +++ $member.name, (void**)&api.$member, (void*)api.$member, log);
    $endforeach
}

<*
 @param [&in] self
 @return? NOT_FOUND
*>
fn gems::ApiFn*? Apis.try_find(&self, String name)
{
    foreach (&entry : self.functions) if (entry.name == name) return entry;
    return NOT_FOUND~;
}

<* @param [&inout] self *>
fn void Apis.free(&self) => self.functions.free();

// --- Private API ---

module magic::gems @private;
import std::collections::list, magic;

<*
 Registers one function, and refuses a different function with a name that is taken.

 @param [&inout] self
 @param [&inout] address : "the entry of the table"
 @param [in] fallback
 @param [&inout] log
*>
fn void Apis.register_fn(&self, String name, void** address, void* fallback, debug::Log* log)
{
    foreach (entry : self.functions)
    {
        if (entry.name != name) continue;
        if (entry.address != address)
        {
            log.warn("Api function '%s' is already registered elsewhere; this one is dropped.", name);
        }
        return;
    }

    self.functions.push({ name, address, fallback });
}
