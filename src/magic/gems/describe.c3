<*
 Gems: runtime-loaded plugins.

 A gem is a dynamic library that exports one function, `mg_gem_describe`,
 returning a `Desc`: its name and version, the gems it needs, its lifecycle
 hooks and the engine functions it implements. The app's `Loader` loads, reloads and
 unloads them; every hook is handed the app, and through it the registries:

   fn void on_load(App* owner) => owner.events.listen(WINDOW_RESIZED, null, &on_resize);

   fn void* describe() @export("mg_gem_describe")
   {
       static Desc desc;
       desc = gems::describe("my_gem", "1.0", "What it does", "Me",
           requires: { "SDL_base" },
           hooks: { .on_load = &on_load, .on_unload = &on_unload },
           implements: gems::@implements((platform::Api){ .setup = &my_setup }),
           reload: WARM); // Only if the gem cannot be swapped while the app runs.
       return &desc;
   }

 The engine core is compiled into every gem as well as the host. Everything a
 gem reaches through the app is the host's already; what is ambient (the log
 in use and the memory ledger) the loader binds before any gem code runs:
 `Desc.bind_host`.
*>
module magic::gems;
import std::collections::list, magic::app, magic::log, magic::memory;

<* Bumped whenever Desc or Host change shape. *>
const uint ABI_VERSION = 5;
const ZString ENTRY_POINT = "mg_gem_describe";

<* @param [&inout] owner : "the app the gem is loaded into" *>
alias LoadHook = fn void(App* owner);
<*
 @param [&inout] owner : "the app the gem is loaded into"
 @param [&inout] state : "what the old library hands the new one"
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
	ReloadHook on_reload;   // About to be replaced: write what the new library needs into the state.
	ReloadHook on_reloaded; // The new library, loaded: read the state back.
	LoadHook on_unload;     // Going away, while everything it requires is still up.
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

<* This library's ambient state, as a Host for a gem to bind to. *>
fn Host host() => { .memory = memory::current(), .log = log::current() };

<*
 Point this library's ambient state at `host`'s.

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
	String[] requires = {}, Hooks hooks = {}, Impl[] implements = {}, ReloadKind reload = HOT)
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
		.impls = implements,
		.bind_host = &bind_host,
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
