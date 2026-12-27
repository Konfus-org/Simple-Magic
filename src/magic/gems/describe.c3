<*
 Gems: runtime-loaded plugins.

 A gem is a dynamic library that exports one function, `mg_gem_describe`,
 returning a `Desc`: its name and version, the gems it needs, its lifecycle
 hooks and the engine functions it implements. The app's `Loader` loads, reloads and
 unloads them; every hook is handed the app, and through it the registries:

   fn void on_load(App* owner) => owner.events.listen(WINDOW_RESIZED, null, &on_resize);

   fn void* describe(void* log, void* memory) @export("mg_gem_describe")
   {
       static Desc desc;
       desc = gems::describe(log, memory, "my_gem", "1.0", "What it does", "Me",
           requires: { "SDL_base" },
           hooks: { .on_load = &on_load, .on_unload = &on_unload },
           implements: gems::@implements((platform::Api){ .setup = &my_setup }),
           reload: WARM); // Only if the gem cannot be swapped while the app runs.
       return &desc;
   }

 The engine core is compiled into every gem as well as the host. Everything a
 gem reaches through the app is the host's already; what is ambient (the log
 in use and the memory ledger) the loader passes to the gem's entry point,
 and `gems::describe` puts in use before any other gem code runs.
*>
module magic::gems;
import std::collections::list, magic::app, magic::log, magic::memory, magic::chrono;

<* Bumped whenever Desc or the entry point change shape. *>
const uint ABI_VERSION = 6;
const ZString ENTRY_POINT = "mg_gem_describe";

<* @param [&inout] owner : "the app the gem is loaded into" *>
alias LoadHook = fn void(App* owner);
<*
 @param [&inout] owner : "the app the gem is loaded into"
 @param [&inout] state : "what the old library hands the new one"
*>
alias ReloadHook = fn void(App* owner, List{char}* state);
<* @param [&inout] owner : "the app the gem is loaded into" *>
alias UpdateHook = fn void(App* owner, Millis dt);
<*
 The entry point's type. It is handed the host's `Log*` and `Ledger*` and
 answers a `Desc*`, all three as `void*`: c3c's C header generation for the
 gem library cannot walk engine types.
*>
alias DescribeFn = fn void*(void* log, void* memory);

struct Hooks
{
	LoadHook on_load;       // Stood up: every gem it requires is already loaded.
	ReloadHook on_reload;   // About to be replaced: write what the new library needs into the state.
	ReloadHook on_reloaded; // The new library, loaded: read the state back.
	LoadHook on_unload;     // Going away, while everything it requires is still up.
	UpdateHook on_update;   // Once a frame, after the program's own on_update.
}

<*
 How a gem takes a new library of itself.

 HOT swaps the library while the app runs: on_reload, on_unload, the new library,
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

<* One Api function the gem implements: the function's name and the gem's own. *>
struct Impl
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
	Impl[] impls;
	ReloadKind reload;
}

const usz MAX_DEPENDENCIES = 8;

<*
 Builds a gem's description. Called by the gem from its entry point with the
 log and memory ledger it was handed, which its copy of the core uses from
 here on. The dependency list is copied into static storage: a
 `{ "SDL_base" }` literal would otherwise not outlive the call.

 @param log : "the host's `Log*`, as the entry point was handed it"
 @param memory : "the host's `Ledger*`, likewise"
 @require requires.len <= MAX_DEPENDENCIES : "too many dependencies"
*>
macro Desc describe(void* log, void* memory, String name, String version, String description, String author,
	String[] requires = {}, Hooks hooks = {}, Impl[] implements = {}, ReloadKind reload = HOT)
{
	static String[MAX_DEPENDENCIES] dependencies;
	dependencies[:requires.len] = requires[..];
	log::use((Log*)log);
	memory::use((Ledger*)memory);
	return {
		.abi_version = ABI_VERSION,
		.name = name,
		.version = version,
		.description = description,
		.author = author,
		.dependencies = dependencies[:requires.len],
		.hooks = hooks,
		.impls = implements,
		.reload = reload,
	};
}

<*
 An Impl for every entry of an Api table (`platform::Api`, `graphics::Api`, or
 any struct of function pointers) that `api` sets, named as
 `Apis.register` names them: `magic::platform::Api.setup`. Each use of
 the macro gets its own static table.
*>
macro Impl[] @implements(api)
{
	var $Type = $Typeof(api);
	static Impl[$Type::members.len] table;
	usz count = 0;
	$foreach $member : $Type::members:
		if (api.$member) table[count++] = { $Type::qname +++ "." +++ $member.name, (void*)api.$member };
	$endforeach
	return table[:count];
}
