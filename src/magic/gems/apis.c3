<* The engine functions gems may implement, by name, and what each goes back to. *>
module magic::gems;
import std::collections::list, magic::log, magic::platform;

<* One function of an Api table: where its pointer lives, and what to put back when the gem implementing it goes. *>
struct ApiFn
{
    String name;
    void** address;
    void* fallback;
}

<* Every Api function the app's gems may implement, by name. *>
struct Apis
{
    List{ApiFn} fns;
    Log* log; // Not owned.
}

<*
 @param [&inout] self
 @param [&in] log : "where a refused registration is warned about"
*>
fn void Apis.init(&self, Allocator allocator, Log* log)
{
    self.fns.init(allocator, 0);
    self.log = log;
}

<*
 Register every entry of a table of function pointers under the name
 `module::path::Table.entry` (the table's qualified name, so two modules'
 `Api` tables never share a name), its current value the fallback
 restored on unload.
*>
macro void Apis.register(&self, api)
{
    var $Type = $Typeof(*api);
    $foreach $member : $Type::members:
        register_fn(self, $Type::qname +++ "." +++ $member.name, (void**)&api.$member, (void*)api.$member);
    $endforeach
}

<*
 @param [&in] self
 @return? NOT_FOUND
*>
fn ApiFn*? Apis.find(&self, String name)
{
    foreach (&entry : self.fns)
    {
        if (entry.name == name) return entry;
    }
    return NOT_FOUND~;
}

<*
 Every function pointing into `library`, as `platform` tells it, goes back to its fallback.

 @param [&in] self
 @param [&inout] platform
 @return "how many were reset"
*>
fn sz Apis.reset_in_library(&self, Platform* platform, void* library)
{
    sz reset = 0;
    foreach (entry : self.fns)
    {
        if (!platform.library_holds(library, *entry.address)) continue;
        *entry.address = entry.fallback;
        reset++;
    }
    return reset;
}

<* @param [&inout] self *>
fn void Apis.free(&self) => self.fns.free();

module magic::gems @private;
import std::collections::list, magic::log, magic::platform;

<*
 Register one function. The same one registered again is ignored; a different
 one under a taken name is refused, with a warning.

 @param [&inout] self
 @param [&inout] address : "the function pointer a gem may implement"
*>
fn void register_fn(Apis* self, String name, void** address, void* fallback)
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
