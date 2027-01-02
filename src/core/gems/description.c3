<* The description that a gem gives of itself. *>
module magic::gems;
import std::collections::list, std::hash::fnv64a, magic;

// --- Constants and faults ---

<*
 The version of what a gem and the engine share: `Description`, `Hooks`, the `Api` tables and the layout of
 `Application`.
*>
const uint ABI_VERSION = 1;

<* The name of the function that each gem exports. *>
const ZString ENTRY_POINT @private = "mg_gem_describe";

const usz MAX_DEPENDENCIES = 8;

const usz MAX_ENTRIES = 32;

// --- Types ---

<* How the engine gives a gem a new library. *>
enum ReloadKind : char
{
    HOT,  // The engine swaps the library while the app runs. The state of the gem stays.
    WARM, // The engine closes the app and opens it again, for a gem with state outside the engine, such as a window.
          // A gem whose state has a new size also gets this one, and its state starts again.
}

<* The hooks of a gem. *>
struct Hooks
{
    gems::Hook on_load; // Runs when each gem that this gem requires is loaded.
    gems::Hook on_unload; // Runs while each gem that this gem requires is loaded.
    // Runs at the start of each frame. An event that the gem queues in `app.events` fires at the end of the frame.
    gems::Hook on_update; // It must not load or unload a gem.
}

<* The type of the state of a gem. The engine allocates the state and frees it. *>
struct State
{
    sz size; // 0 if the gem has no state.
    gems::FreeStateFn free; // Frees what the state holds. Null if it holds nothing.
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
    gems::Entry[MAX_ENTRIES] functions;
    usz count;
}

<* The description of a gem, which the gem fills in its entry point. *>
struct Description
{
    String name;
    String version;
    String description;
    String author;
    String[MAX_DEPENDENCIES] dependencies;
    usz dependency_count;
    gems::Hooks hooks;
    gems::Entries entries;
    gems::State state;
    gems::ReloadKind reload;
    ulong source_version; // New after a change of what the gem bakes or loads. See `gems::@source_version`.
}

<* @param [&inout] gem : "the gem of the hook, with its app in `app` and its state slot in `state`" *>
alias Hook = fn void(gems::Gem* gem);

<* @param [&inout] state : "the state slot of the gem" *>
alias FreeStateFn = fn void(void* state);

<*
 @param [&out] out : "a `Description`, as `void*` because c3c cannot write a C header for an engine type"
 @return "the ABI version of the gem"
*>
alias DescribeFn @private = fn uint(void* out, uint abi);

// --- Public API ---

<*
 Fills in the description of a gem, for the gem to call from its entry point.

 @param [&out] out : "the `Description` that the entry point got"
 @param abi : "the ABI version that the entry point got"
 @return "the ABI version of the gem; the macro fills in nothing if `abi` is different"
 @require requires.len <= MAX_DEPENDENCIES : "too many dependencies"
*>
macro uint describe(
    void* out,
    uint abi,
    String name,
    String version,
    String description,
    String author,
    String[] requires = {},
    gems::Hooks hooks = {},
    gems::Entries implements = {},
    gems::State state = {},
    gems::ReloadKind reload = HOT,
    ulong source_version = 0
)
{
    if (abi == ABI_VERSION)
    {
        gems::Description* filled = out;
        *filled = {
            .name = name, .version = version, .description = description, .author = author,
            .dependency_count = requires.len, .hooks = hooks, .entries = implements, .state = state,
            .reload = reload, .source_version = source_version
        };
        filled.dependencies[:requires.len] = requires[..];
    }

    return ABI_VERSION;
}

<* Describes the state type `$Type`. If it has a method `free`, the engine calls it before it frees the state. *>
macro gems::State @state($Type)
{
    $assert $Type::alignment <= mem::DEFAULT_MEM_ALIGNMENT : "the engine does not align the state for this type";
    $if $defined($Type.free):
        // Not a cast of the method, which would hide a parameter that the engine does not give.
        return { $Type::size, fn void(void* state) { (($Type*)state).free(); } };
    $else
        return { .size = $Type::size };
    $endif
}

<*
 Gives the `source_version` of a gem: the hash of each file that changes what its bakers and its serializers make. The
 assets then bake again after a change of a file, and nobody has to count up a number. Give the `deps.sh` of the gem
 too, because it has the version of a library. In a release, which bakes nothing, it gives 0 and keeps no file.

     source_version: gems::@source_version($embed("stones.c3"), $embed("deps.sh"))
*>
macro ulong @source_version(...)
{
    ulong version;
    $if build::CAN_BAKE:
        $for var $i = 0; $i < $vaarg.len; $i++:
            version = version * 31 + fnv64a::hash($vaarg[$i]);
        $endfor
    $endif
    return version;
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
                    entries.functions[entries.count++] = { $Type::qname +++ "." +++ $member.name, (void*)api.$member };
                }
            $endforeach
        }
    $endfor
    return entries;
}

<*
 Gives the names of the gems that this gem requires.

 @param [&in] self
*>
fn String[] Description.requires(&self) => self.dependencies[:self.dependency_count];

<*
 Gives the `Api` functions that this gem replaces.

 @param [&in] self
*>
fn gems::Entry[] Description.implements(&self) => self.entries.functions[:self.entries.count];
