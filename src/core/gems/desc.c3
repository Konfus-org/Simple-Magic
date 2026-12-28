<* The description that a gem gives of itself. *>
module magic::gems;
import std::collections::list;

<* The version of what a gem and the engine share: `Desc`, `Hooks`, the `Api` tables and the layout of `Application`. *>
const uint ABI_VERSION = 21;

<* The name of the function that each gem exports. *>
const ZString ENTRY_POINT @private = "mg_gem_describe";

<* @param [&inout] gem : "the gem of the hook, with its app in `owner` and its state slot in `state`" *>
alias Hook = fn void(gems::Gem* gem);

<*
 @param [&out] desc : "a `Desc`, as `void*` because c3c cannot write a C header for an engine type"
 @return "the ABI version of the gem"
*>
alias DescribeFn @private = fn uint(void* desc, uint abi);

const usz MAX_DEPENDENCIES = 8;

const usz MAX_ENTRIES = 32;

<* The hooks of a gem. *>
struct Hooks
{
    gems::Hook on_load; // Runs when each gem that this gem requires is loaded.
    gems::Hook on_unload; // Runs while each gem that this gem requires is loaded.
    // Runs at the start of each frame. The gem puts its events in `owner.events`, which fire at the end of the frame.
    gems::Hook on_poll_events; // It must not load or unload a gem.
}

<* How the engine gives a gem a new library. *>
enum ReloadKind : char
{
    HOT,  // The engine swaps the library while the app runs. The state slot stays.
    WARM, // The engine closes the app and opens it again, for a gem with state outside the engine, such as a window.
}

<* One `Api` function that a gem replaces: the name of the function and the function of the gem. *>
struct Entry
{
    String name;
    void* address;
}

<* The `Api` functions that a gem replaces. *>
struct Entries
{
    gems::Entry[MAX_ENTRIES] fns;
    usz count;
}

<* The description of a gem, which the gem fills in its entry point. *>
struct Desc
{
    String name;
    String version;
    String description;
    String author;
    String[MAX_DEPENDENCIES] dependencies;
    usz dependency_count;
    gems::Hooks hooks;
    gems::Entries entries;
    gems::ReloadKind reload;
}

<*
 Gives the names of the gems that this gem requires.

 @param [&in] self
*>
fn String[] Desc.requires(&self) => self.dependencies[:self.dependency_count];

<*
 Gives the `Api` functions that this gem replaces.

 @param [&in] self
*>
fn gems::Entry[] Desc.implements(&self) => self.entries.fns[:self.entries.count];

<*
 Fills in the description of a gem, for the gem to call from its entry point.

 @param [&out] desc : "the `Desc` that the entry point got"
 @param abi : "the ABI version that the entry point got"
 @return "the ABI version of the gem; the macro fills in nothing if `abi` is different"
 @require requires.len <= MAX_DEPENDENCIES : "too many dependencies"
*>
macro uint describe(
    void* desc,
    uint abi,
    String name,
    String version,
    String description,
    String author,
    String[] requires = {},
    gems::Hooks hooks = {},
    gems::Entries implements = {},
    gems::ReloadKind reload = HOT
)
{
    if (abi == ABI_VERSION)
    {
        gems::Desc* out = desc;
        *out = {
            .name = name, .version = version, .description = description, .author = author,
            .dependency_count = requires.len, .hooks = hooks, .entries = implements, .reload = reload
        };
        out.dependencies[:requires.len] = requires[..];
    }
    return ABI_VERSION;
}

<* Gives the entries that the given `Api` tables set, with the names that `Apis.register` gives them. *>
macro gems::Entries @implements(...)
{
    gems::Entries entries;
    $for var $i = 0; $i < $vaarg.len; $i++:
        {
            var api = $vaarg[$i];
            var $Type = $Typeof(api);
            $foreach $member : $Type::members:
                if (api.$member)
                {
                    entries.fns[entries.count++] = { $Type::qname +++ "." +++ $member.name, (void*)api.$member };
                }
            $endforeach
        }
    $endfor
    return entries;
}
