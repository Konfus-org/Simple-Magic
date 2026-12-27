<*
 Gems: runtime-loaded plugins.

 A gem is a dynamic library that exports one function, `mg_gem_describe`,
 returning a `Desc`: its name and version, the gems it needs, its lifecycle
 hooks and the engine functions it implements. The app's `Loader` loads, reloads and
 unloads them; every hook is handed the app, and through it the registries:

   fn void on_load(App* owner, void** state) => owner.events.listen(WINDOW_RESIZED, null, &on_resize);

   fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
   {
       return gems::describe(desc, abi, "my_gem", "1.0", "What it does", "Me",
           requires: { "SDL_base" },
           hooks: { .on_load = &on_load, .on_unload = &on_unload },
           implements: gems::@implements((platform::Api){ .setup = &my_setup }),
           reload: WARM); // Only if the gem cannot be swapped while the app runs.
   }

 The engine core is compiled into every gem as well as the host, and a gem
 has nothing of its own to reach the engine with: everything comes through
 the app its hooks are handed (`owner.log`, `owner.memory`, ...) or the
 `Platform` or `Renderer` its Api functions are handed. What a gem keeps
 between calls goes in the state slot its hooks are handed, allocated from
 `owner.memory`.
*>
module magic::gems;
import std::collections::list, magic::app;

<* Bumped whenever Desc or the entry point change shape. *>
const uint ABI_VERSION = 8;

const ZString ENTRY_POINT @private = "mg_gem_describe";

<*
 @param [&inout] owner : "the app the gem is loaded into"
 @param [&inout] state : "the gem's own to keep: null until the gem sets it"
*>
alias Hook = fn void(App* owner, void** state);

<*
 The entry point's type. It is handed a `Desc*` to fill (as `void*`: c3c's C
 header generation for the gem library cannot walk engine types) and the
 host's ABI version; it answers its own, and fills nothing if they differ.
*>
alias DescribeFn @private = fn uint(void* desc, uint abi);

const usz MAX_DEPENDENCIES = 8;

const usz MAX_IMPLS = 32;

struct Hooks
{
    Hook on_load;   // Stood up: every gem it requires is already loaded.
    Hook on_unload; // Going away, while everything it requires is still up.
}

<*
 How a gem takes a new library of itself.

 HOT swaps the library while the app runs: on_unload, the new library, on_load.
 The gem's state slot is kept across the swap, so the new library's on_load is
 handed whatever the old one's on_unload left there. A gem whose state lives
 outside the engine (a window,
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

<* The Api functions a gem implements. *>
struct Impls
{
    Impl[MAX_IMPLS] fns;
    usz count;
}

struct Desc
{
    String name;
    String version;
    String description;
    String author;
    String[MAX_DEPENDENCIES] dependencies;
    usz dependency_count;
    Hooks hooks;
    Impls impls;
    ReloadKind reload;
}

<* The names of the gems this one requires. @param [&in] self *>
fn String[] Desc.requires(&self) => self.dependencies[:self.dependency_count];

<* The Api functions this gem implements. @param [&in] self *>
fn Impl[] Desc.implements(&self) => self.impls.fns[:self.impls.count];

<*
 Fills in a gem's description. Called by the gem from its entry point with
 what it was handed.

 @param desc : "the host's `Desc*`, as the entry point was handed it"
 @param abi : "the host's ABI version, likewise"
 @return "this gem's ABI version; nothing is filled in if it is not the host's"
 @require requires.len <= MAX_DEPENDENCIES : "too many dependencies"
*>
macro uint describe(void* desc, uint abi, String name, String version, String description, String author,
    String[] requires = {}, Hooks hooks = {}, Impls implements = {}, ReloadKind reload = HOT)
{
    if (abi == ABI_VERSION)
    {
        Desc* out = desc;
        *out = { .name = name, .version = version, .description = description, .author = author,
            .dependency_count = requires.len, .hooks = hooks, .impls = implements, .reload = reload };
        out.dependencies[:requires.len] = requires[..];
    }
    return ABI_VERSION;
}

<*
 The entries of an Api table (`platform::Api`, `graphics::Api`, or any struct
 of function pointers) that `api` sets, named as `Apis.register` names them:
 `magic::platform::Api.setup`.
*>
macro Impls @implements(api)
{
    var $Type = $Typeof(api);
    Impls impls;
    $foreach $member : $Type::members:
        if (api.$member) impls.fns[impls.count++] = { $Type::qname +++ "." +++ $member.name, (void*)api.$member };
    $endforeach
    return impls;
}
