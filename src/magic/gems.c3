<*
 Gems: runtime-loaded plugins.

 A gem is a dynamic library that exports one function, `mg_gem_describe`,
 returning a `GemDesc`: its name and version, the gems it needs, its lifecycle
 hooks and the slots it fills.

 The engine core is compiled into every gem as well as the host, so its types
 and functions are identical on both sides. What must not be duplicated is
 state, so all of it is reached through pointers (the log in use, the event
 registry, the memory ledger, the slot tables...), and before a gem runs any
 code the loader hands it the host's: `GemDesc.bind_host`.

   fn void* describe() @export("mg_gem_describe")
   {
       static GemDesc desc;
       desc = gems::describe("my_gem", "1.0", "What it does", "Me",
           requires: { "SDL_base" },
           hooks: { .on_load = &on_load, .on_unload = &on_unload },
           fills: gems::@fills((PlatformApi){ .setup = &my_setup }),
           reload: WARM); // Only if the gem cannot be swapped while the app runs.
       return &desc;
   }
*>
module magic::gems;
import std::collections::list, std::os, magic, magic::app, magic::log, magic::memory;
import magic::events, magic::commands, magic::platform, magic::render, magic::input;

<* Bumped whenever GemDesc or Host change shape. *>
const uint ABI_VERSION = 4;
const ZString ENTRY_POINT = "mg_gem_describe";

<* @param [&in] owner *>
alias LoadHook = fn void(App* owner);
<*
 @param [&in] owner
 @param [&inout] state
*>
alias ReloadHook = fn void(App* owner, List{char}* state);
<* @param [&in] host *>
alias BindHostFn = fn void(Host* host);
<*
 The entry point's type. It answers `void*` (a `GemDesc*`) rather than the
 struct type itself so that c3c's C header generation for the gem library
 has no engine types to walk.
*>
alias DescribeFn = fn void*();

struct GemHooks
{
	LoadHook on_load;       // Stood up: every gem it requires is already loaded.
	ReloadHook on_reload;   // About to be replaced: write what the new image needs into the state.
	ReloadHook on_reloaded; // The new image, bound and ready: read the state back.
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

struct GemDesc
{
	uint abi_version; // First, so it can be checked before anything else is read.
	String name;
	String version;
	String description;
	String author;
	String[] dependencies;
	GemHooks hooks;
	Symbol[] symbols;
	BindHostFn bind_host;
	ReloadKind reload;
}

<*
 Every piece of engine state a gem's copy of the core has to share with the
 host. Filled by the host, installed by the gem's own `bind_host`.
*>
struct Host
{
	App* app;
	Ledger* memory;
	Log* log;
	EventRegistry* events;
	CmdRegistry* cmds;
	SlotRegistry* slots;
	PlatformApi* platform;
	RenderApi* render;
	InputHistory* input;
}

<* This image's state, as a Host for a gem to bind to. *>
fn Host host()
{
	return {
		.app = app::instance(),
		.memory = memory::current(),
		.log = log::current(),
		.events = events::current(),
		.cmds = commands::current(),
		.slots = slots(),
		.platform = platform::current(),
		.render = render::current(),
		.input = input::current(),
	};
}

<*
 Point every module of this image at `host`'s state.

 @param [&in] host
*>
fn void bind_host(Host* host)
{
	app::bind(host.app);
	memory::use(host.memory);
	log::use(host.log);
	events::use(host.events);
	commands::use(host.cmds);
	use_slots(host.slots);
	platform::use(host.platform);
	render::use(host.render);
	input::use(host.input);
}

const usz MAX_DEPENDENCIES = 8;

<*
 Builds a gem's description. Called by the gem, so `bind_host` is the gem's
 own copy of `gems::bind_host`. The dependency list is copied into static
 storage: a `{ "SDL_base" }` literal would otherwise not outlive the call.

 @require requires.len <= MAX_DEPENDENCIES : "too many dependencies"
*>
macro GemDesc describe(String name, String version, String description, String author,
	String[] requires = {}, GemHooks hooks = {}, Symbol[] fills = {}, ReloadKind reload = HOT)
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
 The symbols for every entry of a slot table (`PlatformApi`, `RenderApi`, or
 any struct of function pointers) that `api` sets, named as `register_api`
 names the slots: `PlatformApi.setup`. Each use of the macro gets its own
 static table.
*>
macro Symbol[] @fills(api)
{
	var $Type = $Typeof(api);
	static Symbol[$Type::members.len] table;
	usz count = 0;
	$foreach $member : $Type::members:
		if (api.$member) table[count++] = { $Type::name +++ "." +++ $member.name, (void*)api.$member };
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

struct SlotRegistry
{
	List{Slot} slots;
}

SlotRegistry own_slots @private;
SlotRegistry* active_slots @private = &own_slots;

fn SlotRegistry* slots() => active_slots;
<* @param [inout] registry : "null for this image's own" *>
fn void use_slots(SlotRegistry* registry) => active_slots = registry ?: &own_slots;

<*
 Register one slot. The same slot registered again is ignored; a different
 slot under a taken name is refused, with a warning.

 @param [&inout] address : "the function pointer a gem may fill"
*>
fn void register_slot(String name, void** address, void* fallback)
{
	if (!active_slots.slots.is_initialized()) active_slots.slots.init(memory::allocator(DYNAMIC_LIBRARY), 0);
	foreach (slot : active_slots.slots)
	{
		if (slot.name != name) continue;
		if (slot.address != address) log::warn("Slot '%s' is already registered elsewhere; this one is dropped.", name);
		return;
	}
	active_slots.slots.push({ name, address, fallback });
}

<*
 Register every entry of a table of function pointers as a slot named
 `Table.entry`, its current value the fallback restored on unload. This is
 what MG_REGISTER_GEM_SLOT did one stringized name at a time.
*>
macro void register_api(api)
{
	var $Type = $Typeof(*api);
	$foreach $member : $Type::members:
		register_slot($Type::name +++ "." +++ $member.name, (void**)&api.$member, (void*)api.$member);
	$endforeach
}

<*
 Every slot holding code from the image based at `base` goes back to its fallback.

 @return "how many slots were reset"
*>
fn sz reset_slots_in_image(void* base)
{
	sz reset = 0;
	foreach (slot : active_slots.slots)
	{
		if (!image::holds(base, *slot.address)) continue;
		*slot.address = slot.fallback;
		reset++;
	}
	return reset;
}

fn void clear_slots()
{
	active_slots.slots.free();
}

<* @return? NOT_FOUND *>
fn Slot*? find_slot(String name)
{
	foreach (&slot : active_slots.slots)
	{
		if (slot.name == name) return slot;
	}
	return NOT_FOUND~;
}
