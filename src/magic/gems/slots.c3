<* Slots: the function pointers gems fill, by name, and what each goes back to. *>
module magic::gems;
import std::collections::list, magic::log, magic::memory, magic::library;

<* A function pointer somewhere that a gem may fill, and what to put back when it goes. *>
struct Slot
{
	String name;
	void** address;
	void* fallback;
}

<* Every slot the app's gems may fill, by name. *>
struct SlotRegistry
{
	List{Slot} slots;
}

<* @param [&inout] self *>
fn void SlotRegistry.init(&self) => self.slots.init(memory::allocator(DYNAMIC_LIBRARY), 0);

<*
 Register one slot. The same slot registered again is ignored; a different
 slot under a taken name is refused, with a warning.

 @param [&inout] self
 @param [&inout] address : "the function pointer a gem may fill"
*>
fn void SlotRegistry.register(&self, String name, void** address, void* fallback)
{
	foreach (slot : self.slots)
	{
		if (slot.name != name) continue;
		if (slot.address != address) log::warn("Slot '%s' is already registered elsewhere; this one is dropped.", name);
		return;
	}
	self.slots.push({ name, address, fallback });
}

<*
 Register every entry of a table of function pointers as a slot named
 `module::path::Table.entry` (the table's qualified name, so two modules'
 `Api` tables never share a slot name), its current value the fallback
 restored on unload. This is what MG_REGISTER_GEM_SLOT did one stringized
 name at a time.
*>
macro void SlotRegistry.register_api(&self, api)
{
	var $Type = $Typeof(*api);
	$foreach $member : $Type::members:
		self.register($Type::qname +++ "." +++ $member.name, (void**)&api.$member, (void*)api.$member);
	$endforeach
}

<*
 @param [&in] self
 @return? NOT_FOUND
*>
fn Slot*? SlotRegistry.find(&self, String name)
{
	foreach (&slot : self.slots)
	{
		if (slot.name == name) return slot;
	}
	return NOT_FOUND~;
}

<*
 Every slot holding code from the library based at `base` goes back to its fallback.

 @param [&in] self
 @return "how many slots were reset"
*>
fn sz SlotRegistry.reset_in_library(&self, void* base)
{
	sz reset = 0;
	foreach (slot : self.slots)
	{
		if (!library::holds(base, *slot.address)) continue;
		*slot.address = slot.fallback;
		reset++;
	}
	return reset;
}

<* @param [&inout] self *>
fn void SlotRegistry.free(&self) => self.slots.free();
