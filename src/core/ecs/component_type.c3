<* The component types that a file can name, and how an entity of a file gets its components. *>
module magic::ecs;
import std::collections::list, magic;

// --- Types ---

<* How the world makes a component from a file. Make one with `ecs::component_type`. *>
struct ComponentType
{
    String name; // In a file, such as `Transform`. Not owned.
    String full_name; // With the module of the type. Not owned.
    ecs::ReadComponentFn read;
    void* defaults; // What the component starts as. Null for a component that is all zero. Not owned.
}

<*
 Gives `entity` the component in `text`.

 @param [&inout] world
 @param [in] defaults
 @param [&inout] loaded : "gets the ids of the assets that the component uses"
*>
alias ReadComponentFn @private = fn void?(
    ecs::World* world,
    ecs::Entity entity,
    String text,
    void* defaults,
    List{ulong}* loaded
);

// --- Public API ---

<*
 Describes the component type `Component`, for `World.register` or `Gem.register_component`.
 `assets::try_read_json` says how a field gets its value.

     struct Spin { float speed; }

     app.world.register(ecs::component_type{Spin}()); // An entity of a file can now have "Spin": { "speed": 45 }

 @param [in] defaults : "the value of each field that a file leaves out; null for zero"
*>
fn ecs::ComponentType component_type(Component* defaults = null) <Component>
{
    $assert !has_slice(Component) : "A component from a file must not have a slice or a text, because nothing frees it.";
    return {
        .name = Component::name,
        .full_name = Component::cname,
        .read = &try_read_component{Component},
        .defaults = defaults,
    };
}

<*
 Lets a file name the component type. Register a type before the world loads a realm that has it. A gem calls
 `Gem.register_component`.

 @param [&inout] self
 @return "false if a type with the same name in a different module is there"
*>
fn bool World.register(&self, ecs::ComponentType type)
{
    foreach (known : self.types)
    {
        if (known.name != type.name || known.full_name == type.full_name) continue;
        self.log.error("The component '%s' is not registered: '%s' has its name.", type.full_name, known.full_name);
        return false;
    }
    self.types.push(type);
    return true;
}

<*
 Removes the component type. The entities that have the component keep it.

 @param [&inout] self
*>
fn void World.unregister(&self, ecs::ComponentType type)
{
    foreach_r (i, known : self.types)
    {
        if (known.read != type.read) continue;
        self.types.remove_at(i);
        return;
    }
}

// --- Private API ---

module magic::ecs @private;
import std::collections::list, magic;

<*
 @param [&inout] world
 @param [in] defaults
 @param [&inout] loaded
*>
fn void? try_read_component(
    ecs::World* world,
    ecs::Entity entity,
    String text,
    void* defaults,
    List{ulong}* loaded
) <Component> => @pool()
{
    Component component;
    if (defaults) component = *(Component*)defaults;
    assets::try_read_json{Component}(tmem, text, &component)!;
    // The log of the assets has each one that does not load. The entity stays without it, because one bad file must not
    // take a part of the realm away.
    assets::load_handles{Component}(world.assets, &component, loaded);
    world.set(entity, component);
}

macro bool has_slice($Type) @const
{
    $switch $Type::kind:
        $case SLICE:
            return true;
        $case TYPEDEF:
        $case ARRAY:
            return has_slice($Type::inner);
        $case STRUCT:
            $foreach $member : $Type::members:
                $if has_slice($member.type): return true; $endif
            $endforeach
            return false;
        $default:
            return false;
    $endswitch
}

<*
 Gives the last type with the name, or null.

 @param [&in] self
*>
fn ecs::ComponentType* World.find_type(&self, String name)
{
    foreach_r (&type : self.types)
    {
        if (type.name == name) return type;
    }
    return null;
}

<*
 Makes an entity from the JSON of a file. A component that does not read gets a line in the log, and the entity stays
 without it.

 @param [&inout] self
 @param source : "the file, for the log"
 @param [&inout] loaded : "gets the ids of the assets that the entity uses"
 @return "NO_ENTITY if no ECS gem is loaded"
*>
fn ecs::Entity World.create_from(&self, String text, String source, List{ulong}* loaded) => @pool()
{
    ecs::Entity entity = self.create();
    assets::JsonEntry[]? entries = assets::try_split_json(text);
    if (catch err = entries)
    {
        self.log.error("%s: an entity is not JSON: %s.", source, err);
        return entity;
    }
    foreach (entry : entries)
    {
        if (entry.name == "tags")
        {
            if (catch err = self.try_add_tags(entity, entry.value)) log_bad(self.log, source, entry.name, err);
            continue;
        }
        ecs::ComponentType* type = self.find_type(entry.name);
        if (!type)
        {
            self.log.error("%s: an entity has the component '%s', which nothing registered.", source, entry.name);
            continue;
        }
        if (catch err = type.read(self, entity, entry.value, type.defaults, loaded))
        {
            log_bad(self.log, source, entry.name, err);
        }
    }
    return entity;
}

<* @param [&inout] self *>
fn void? World.try_add_tags(&self, ecs::Entity entity, String text)
{
    String[] tags;
    assets::try_read_json{String[]}(tmem, text, &tags)!;
    foreach (tag : tags) if (tag.len) self.add_tag(entity, tag);
}

<* @param [&inout] log *>
fn void log_bad(debug::Log* log, String source, String name, fault reason)
{
    log.error("%s: the '%s' of an entity did not read: %s.", source, name, reason);
}
