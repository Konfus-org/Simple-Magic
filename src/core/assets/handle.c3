<* The name of an asset, for a component or a file to hold. *>
module magic::assets;
import std::collections::list, magic;

// --- Constants and faults ---

<* The bit that `load` sets in the id of a handle that failed. No meta file can have an id with it. *>
const ulong FAILED_BIT @private = 1UL << 63;

// --- Types ---

<*
 Names an asset of the type `Asset` by the `id` in its meta file, so that its file can move. It holds no asset and no
 memory, so a component can have one. The `id` 0 names no asset.

     assets::Handle{Material} brass = { 300085 };
*>
struct Handle <Asset>
{
    ulong id;
}

<*
 For a field that the serializer of its struct leaves alone. The serializer of JSON loads the asset of each other
 handle:

     assets::Handle{assets::Domain} domain @Lazy;
*>
attrdef @Lazy = @tag("lazy", true);

// --- Public API ---

<* Gives the name of the asset type with its module, such as `magic.assets.Material`. No other type has this name. *>
macro String Handle.asset_type(self) => Asset::cname;

<* Says if `load` found no asset for the handle. It then gives no asset, but it is not the same as an empty handle. *>
fn bool Handle.has_failed(self) => (self.id & FAILED_BIT) != 0;

<* Gives the id that a person wrote, also for a handle that failed. *>
fn ulong Handle.asset_id(self) => self.id & ~FAILED_BIT;

// --- Private API ---

module magic::assets @private;
import std::collections::list, magic;

<* What `load_handle` and `unload_handle` work with. *>
struct HandleUser
{
    assets::Registry* registry; // Not owned.
    List{ulong}* loaded; // Null if the caller does not need the ids. Not owned.
    uint failures; // The number of handles that got no asset, for one of the reasons that `load` lists.
}

<*
 @param [inout] context
 @param [&inout] id : "of the handle"
 @param asset_type : "of the asset type of the handle, with its module"
*>
alias VisitHandleFn = fn void(void* context, ulong* id, String asset_type);

<*
 Calls `visit` for each handle in `value` that names an asset and is not `@Lazy`.

 @param [&inout] value
 @param [inout] context
*>
fn void visit_handles(Holder* value, VisitHandleFn visit, void* context) <Holder>
{
    // The check keeps a loop over the vertices of a mesh, which have no handle, out of the app.
    $if has_handles(Holder):
        $switch:
            $case is_handle(Holder):
                if (value.id) visit(context, &value.id, value.asset_type());
            $case Holder::kind == STRUCT:
                $foreach $member : Holder::members:
                    $if !$member.has_tag("lazy"):
                        visit_handles{$member.type}(&value.$member, visit, context);
                    $endif
                $endforeach
            $default:
                foreach (&item : *value) visit_handles{Holder::inner}(item, visit, context);
        $endswitch
    $endif
}

macro bool is_handle($Type) @const => $Type::kind == STRUCT &&& $defined(($Type){}.asset_type());

macro bool has_handles($Type) @const
{
    $switch $Type::kind:
        $case ARRAY:
        $case SLICE:
            return has_handles($Type::inner);
        $case STRUCT:
            $if is_handle($Type): return true; $endif
            $foreach $member : $Type::members:
                $if !$member.has_tag("lazy") &&& has_handles($member.type): return true; $endif
            $endforeach
            return false;
        $default:
            return false;
    $endswitch
}

<*
 @param [&inout] context : "the `HandleUser`"
 @param [&inout] id
*>
fn void load_handle(void* context, ulong* id, String asset_type)
{
    HandleUser* user = context;
    *id &= ~FAILED_BIT; // The asset can be there now.
    if (@ok(user.registry.try_add_dependency(*id, asset_type)))
    {
        if (user.loaded) user.loaded.push(*id);
        return;
    }
    *id |= FAILED_BIT; // An `unload` thus takes no user from an asset that gets the id later.
    user.failures++;
}

<*
 @param [&inout] context : "the `HandleUser`"
 @param [&in] id
*>
fn void unload_handle(void* context, ulong* id, String asset_type)
{
    ((HandleUser*)context).registry.unload(*id, asset_type);
}
