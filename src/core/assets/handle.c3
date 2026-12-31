<* The name of an asset, for a component or a file to hold. *>
module magic::assets;
import std::collections::list, magic;

// --- Types ---

<*
 Names an asset of the type `Asset` by the `id` in its sidecar, so that its file can move. It holds no asset and no
 memory, so a component can have one. The `id` 0 names no asset.

     assets::Handle{Material} brass = { 300085 };
*>
struct Handle <Asset>
{
    ulong id;
}

<*
 For a field that the loader of its struct leaves alone. The loader of JSON loads the asset of each other handle:

     assets::Handle{assets::Domain} domain @Lazy;
*>
attrdef @Lazy = @tag("lazy", true);

// --- Public API ---

<* Gives the name of the asset type with its module, such as `magic.assets.Material`. No other type has this name. *>
macro String Handle.type_name(self) => Asset::cname;

<*
 Gives `asset` its type back.

 @param [in] asset
*>
macro Asset* Handle.typed(self, void* asset) => (Asset*)asset;

<*
 Adds a user to the asset of each handle in `value` that is not `@Lazy`. An asset that does not load gets its user too,
 so that it is there after a person made its file right. A handle that names no asset of its type gets the id 0.

 Two assets must not need each other. The log says that the second one needs itself. If it then loads after a file
 changed, the two keep each other loaded until the app closes.

 @param [&inout] registry
 @param [&inout] value
 @param [inout] loaded : "gets the id of each asset, for `unload_ids`; null if the handles stay in `value`"
 @return "the number of handles that name no asset of their type"
*>
fn uint load_handles(assets::Registry* registry, Holder* value, List{ulong}* loaded = null) <Holder>
{
    HandleUser user = { .registry = registry, .loaded = loaded };
    visit_handles{Holder}(value, &load_handle, &user);
    return user.failures;
}

<*
 Removes a user from the asset of each handle in `value` that is not `@Lazy`.

 @param [&inout] registry
 @param [&inout] value
*>
fn void unload_handles(assets::Registry* registry, Holder* value) <Holder>
{
    HandleUser user = { .registry = registry };
    visit_handles{Holder}(value, &unload_handle, &user);
}

<*
 Removes a user from each asset, for a part that no longer has the handles or their types.

 @param [&inout] registry
 @param [in] ids : "one for each user to remove"
*>
fn void unload_ids(assets::Registry* registry, ulong[] ids)
{
    foreach (id : ids) registry.remove_user(id, registry.type_of(id));
}

// --- Private API ---

module magic::assets @private;
import std::collections::list, magic;

<* What `load_handle` and `unload_handle` work with. *>
struct HandleUser
{
    assets::Registry* registry; // Not owned.
    List{ulong}* loaded; // Null if the caller does not need the ids. Not owned.
    uint failures; // The number of handles that name no asset of their type.
}

<*
 @param [inout] context
 @param [&inout] id : "of the handle"
 @param type_name : "of the asset type of the handle, with its module"
*>
alias VisitHandleFn = fn void(void* context, ulong* id, String type_name);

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
                if (value.id) visit(context, &value.id, value.type_name());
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

macro bool is_handle($Type) @const => $Type::kind == STRUCT &&& $defined(($Type){}.type_name());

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
fn void load_handle(void* context, ulong* id, String type_name)
{
    HandleUser* user = context;
    if (@ok(user.registry.try_link(*id, type_name)))
    {
        if (user.loaded) user.loaded.push(*id);
        return;
    }
    *id = 0;
    user.failures++;
}

<*
 @param [&inout] context : "the `HandleUser`"
 @param [&in] id
*>
fn void unload_handle(void* context, ulong* id, String type_name)
{
    ((HandleUser*)context).registry.remove_user(*id, type_name);
}
