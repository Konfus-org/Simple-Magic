<*
 Gems: runtime-loaded plugins.

 A gem is a dynamic library that exports one function, `mg_gem_describe`,
 returning a `Desc`: its name and version, the gems it needs, its lifecycle
 hooks and the slots it fills. The app's `Loader` loads, reloads and
 unloads them; every hook is handed the app, and through it the registries:

   fn void on_load(App* owner) => owner.events.listen(WINDOW_RESIZED, null, &on_resize);

   fn void* describe() @export("mg_gem_describe")
   {
       static Desc desc;
       desc = gems::describe("my_gem", "1.0", "What it does", "Me",
           requires: { "SDL_base" },
           hooks: { .on_load = &on_load, .on_unload = &on_unload },
           fills: gems::@fills((platform::Api){ .setup = &my_setup }),
           reload: WARM); // Only if the gem cannot be swapped while the app runs.
       return &desc;
   }

 The engine core is compiled into every gem as well as the host. Everything a
 gem reaches through the app is the host's already; what is ambient (the log
 in use and the memory ledger) the loader binds before any gem code runs:
 `Desc.bind_host`.
*>
module magic::gems;
import std::collections::list, magic, magic::app, magic::log, magic::memory;

<* Bumped whenever Desc or Host change shape. *>
const uint ABI_VERSION = 5;
const ZString ENTRY_POINT = "mg_gem_describe";

<* @param [&inout] owner : "the app the gem is loaded into" *>
alias LoadHook = fn void(App* owner);
<*
 @param [&inout] owner : "the app the gem is loaded into"
 @param [&inout] state : "what the old image hands the new one"
*>
alias ReloadHook = fn void(App* owner, List{char}* state);
<* @param [&in] host *>
alias BindHostFn = fn void(Host* host);
<*
 The entry point's type. It answers `void*` (a `Desc*`) rather than the
 struct type itself so that c3c's C header generation for the gem library
 has no engine types to walk.
*>
alias DescribeFn = fn void*();

struct Hooks
{
	LoadHook on_load;       // Stood up: every gem it requires is already loaded.
	ReloadHook on_reload;   // About to be replaced: write what the new image needs into the state.
	ReloadHook on_reloaded; // The new image, loaded: read the state back.
	LoadHook on_unload;     // Going away, while everything it requires is still up.
}

<*
 How a gem takes a new image of itself.

 HOT swaps the image while the app runs: on_reload, on_unload, the new image,
 on_load, on_reloaded. A gem whose state lives outside the engine (a window,
 a GPU device, a C library holding pointers into its code) cannot be swapped
 like that, and asks for WARM: the whole app closes, every engine allocation
 is freed and checked, and the app opens again with every gem loaded fresh.
*>
enum ReloadKind : char
{
	HOT,
	WARM,
}

<* A slot the gem fills: the slot's name and the gem's implementation. *>
struct Symbol
{
	String name;
	void* address;
}

struct Desc
{
	uint abi_version; // First, so it can be checked before anything else is read.
	String name;
	String version;
	String description;
	String author;
	String[] dependencies;
	Hooks hooks;
	Symbol[] symbols;
	BindHostFn bind_host;
	ReloadKind reload;
}

<*
 The ambient state a gem's copy of the core shares with the host: the log the
 level macros write to and the memory ledger. Everything else a gem reaches
 through the app it is handed.
*>
struct Host
{
	Ledger* memory;
	Log* log;
}

<* This image's ambient state, as a Host for a gem to bind to. *>
fn Host host() => { .memory = memory::current(), .log = log::current() };

<*
 Point this image's ambient state at `host`'s.

 @param [&in] host
*>
fn void bind_host(Host* host)
{
	memory::use(host.memory);
	log::use(host.log);
}

const usz MAX_DEPENDENCIES = 8;

<*
 Builds a gem's description. Called by the gem, so `bind_host` is the gem's
 own copy of `gems::bind_host`. The dependency list is copied into static
 storage: a `{ "SDL_base" }` literal would otherwise not outlive the call.

 @require requires.len <= MAX_DEPENDENCIES : "too many dependencies"
*>
macro Desc describe(String name, String version, String description, String author,
	String[] requires = {}, Hooks hooks = {}, Symbol[] fills = {}, ReloadKind reload = HOT)
{
	static String[MAX_DEPENDENCIES] dependencies;
	dependencies[:requires.len] = requires[..];
	return {
		.abi_version = ABI_VERSION,
		.name = name,
		.version = version,
		.description = description,
		.author = author,
		.dependencies = dependencies[:requires.len],
		.hooks = hooks,
		.symbols = fills,
		.bind_host = &bind_host,
		.reload = reload,
	};
}

<*
 The symbols for every entry of a slot table (`platform::Api`, `render::Api`, or
 any struct of function pointers) that `api` sets, named as
 `SlotRegistry.register_api` names the slots: `magic::platform::Api.setup`. Each use of
 the macro gets its own static table.
*>
macro Symbol[] @fills(api)
{
	var $Type = $Typeof(api);
	static Symbol[$Type::members.len] table;
	usz count = 0;
	$foreach $member : $Type::members:
		if (api.$member) table[count++] = { $Type::qname +++ "." +++ $member.name, (void*)api.$member };
	$endforeach
	return table[:count];
}

module magic::gems;
import std::collections::list, magic::log, magic::memory, magic::image;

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
 Every slot holding code from the image based at `base` goes back to its fallback.

 @param [&in] self
 @return "how many slots were reset"
*>
fn sz SlotRegistry.reset_in_image(&self, void* base)
{
	sz reset = 0;
	foreach (slot : self.slots)
	{
		if (!image::holds(base, *slot.address)) continue;
		*slot.address = slot.fallback;
		reset++;
	}
	return reset;
}

<* @param [&inout] self *>
fn void SlotRegistry.free(&self) => self.slots.free();
