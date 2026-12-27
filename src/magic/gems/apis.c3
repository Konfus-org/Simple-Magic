<* The engine functions gems may implement, by name, and what each goes back to. *>
module magic::gems;
import std::collections::list, magic::log, magic::memory, magic::library;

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
}

<* @param [&inout] self *>
fn void Apis.init(&self) => self.fns.init(memory::allocator(DYNAMIC_LIBRARY), 0);

<*
 Register one function. The same one registered again is ignored; a different
 one under a taken name is refused, with a warning.

 @param [&inout] self
 @param [&inout] address : "the function pointer a gem may implement"
*>
fn void Apis.register_fn(&self, String name, void** address, void* fallback) @private
{
	foreach (entry : self.fns)
	{
		if (entry.name != name) continue;
		if (entry.address != address) log::warn("Api function '%s' is already registered elsewhere; this one is dropped.", name);
		return;
	}
	self.fns.push({ name, address, fallback });
}

<*
 Register every entry of a table of function pointers under the name
 `module::path::Table.entry` (the table's qualified name, so two modules'
 `Api` tables never share a name), its current value the fallback
 restored on unload. This is what MG_REGISTER_GEM_SLOT did one stringized
 name at a time.
*>
macro void Apis.register(&self, api)
{
	var $Type = $Typeof(*api);
	$foreach $member : $Type::members:
		self.register_fn($Type::qname +++ "." +++ $member.name, (void**)&api.$member, (void*)api.$member);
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
 Every function pointing into the library based at `base` goes back to its fallback.

 @param [&in] self
 @return "how many were reset"
*>
fn sz Apis.reset_in_library(&self, void* base)
{
	sz reset = 0;
	foreach (entry : self.fns)
	{
		if (!library::holds(base, *entry.address)) continue;
		*entry.address = entry.fallback;
		reset++;
	}
	return reset;
}

<* @param [&inout] self *>
fn void Apis.free(&self) => self.fns.free();
