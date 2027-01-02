<* The component types that a file can name, and how an entity of a file gets its components. *>
module magic::ecs;
import magic;

// --- Types ---

<* How the world makes a component from a file. Make one with `ecs::component_type`. *>
struct ComponentType
{
    TypeId type;
    String name; // With the module of the type. Not owned.
    String short_name; // In a file, such as `Transform` or `Crate{Mark}`. Not owned.
    ecs::ReadComponentFn read;
    void* defaults; // What the component starts as. Null for a component that is all zero. Not owned.
}

<*
 Gives `entity` the component in `text`.

 @param [&inout] world
 @param [in] defaults
 @param [&inout] domain : "gets the ids of the assets that the component uses"
*>
alias ReadComponentFn @private = fn void?(
    ecs::World* world,
    ecs::Entity entity,
    String text,
    void* defaults,
    ecs::DomainEntities* domain
);

// --- Public API ---

<*
 Describes the component type `Component`, for `World.register_component` or `Gem.register`.
 `assets::try_read_json` says how a field gets its value.

     struct Spin { float speed; }

     // An entity of a file can then have "Spin": { "speed": 45 }.
     app.world.register_component(ecs::component_type{Spin}());

 @param [in] defaults : "the value of each field that a file leaves out; null for zero"
*>
fn ecs::ComponentType component_type(Component* defaults = null) <Component>
{
    $assert !has_slice(Component) : "Nothing frees a component, so one from a file cannot have a slice.";
    return {
        .type = type_id(Component),
        .name = Component::cname,
        .short_name = Component::name, // Not from `name`, which has the parameter of a generic type in another form.
        .read = &try_read_component{Component},
        .defaults = defaults,
    };
}

<*
 Lets a file name the component type. Register a type before the world loads a domain that has it. A gem calls
 `Gem.register`.

 @param [&inout] self
 @return "false if a type with the same name in a different module, or with the same type id, is there"
*>
fn bool World.register_component(&self, ecs::ComponentType type)
{
    ecs::ComponentType* known = self.find_type(type.short_name);
    if (known && known.type != type.type)
    {
        self.log.error("The component '%s' is not registered: '%s' has its name.", type.name, known.name);
        return false;
    }
    if (ecs::ComponentType* other = self.component_types.find_clash(&type))
    {
        self.log.error("The component '%s' is not registered: '%s' has its type id.", type.name, other.name);
        return false;
    }
    self.component_types.register(type);
    return true;
}

<*
 Removes the component type. The entities that have the component keep it.

 @param [&inout] self
*>
fn void World.unregister_component(&self, ecs::ComponentType type) => self.component_types.unregister(type);

// --- Private API ---

module magic::ecs @private;
import magic, magic::ecs::components;

<*
 @param [&in] self
 @param [&in] other
*>
fn bool ComponentType.is_same(&self, ecs::ComponentType* other)
{
    return self.read == other.read && self.defaults == other.defaults;
}

<*
 @param [&inout] world
 @param [in] defaults
 @param [&inout] domain
*>
fn void? try_read_component(
    ecs::World* world,
    ecs::Entity entity,
    String text,
    void* defaults,
    ecs::DomainEntities* domain
) <Component> => @pool()
{
    Component component;
    if (defaults) component = *(Component*)defaults;
    assets::try_read_json{Component}(tmem, text, &component)!;
    // The log of the assets has each one that is not there. The entity stays without it, because one bad file must not
    // take the others away.
    assets::load(world.assets, &component, &domain.assets);
    // Not after the `set`, because `get` does not find the component if a game loads a domain in a loop of the world.
    $if $Typeof(component) == components::Transform: component.position += domain.position; $endif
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
    foreach_r (&type : self.component_types.items) if (type.short_name == name) return type;
    return null;
}

<*
 Makes an entity from the JSON of a file. A component that does not read gets a line in the log, and the entity stays
 without it.

 @param [&inout] self
 @param [&inout] domain : "gets the ids of the assets that the entity uses"
 @return "NO_ENTITY if no ECS gem is loaded"
*>
fn ecs::Entity World.create_entity_from(&self, String text, ecs::DomainEntities* domain) => @pool()
{
    ecs::Entity entity = self.create();
    assets::JsonEntry[]? entries = assets::try_split_json(text);
    if (catch err = entries)
    {
        self.log.error("Domain %d: an entity is not JSON: %s.", domain.asset.id, err);
        return entity;
    }
    foreach (entry : entries)
    {
        if (entry.name == "tags")
        {
            if (catch err = self.try_add_tags(entity, entry.value)) self.log_bad_component(domain, entry.name, err);
            continue;
        }
        ecs::ComponentType* type = self.find_type(entry.name);
        if (!type)
        {
            self.log.error(
                "Domain %d: an entity has the component '%s', which nothing registered.",
                domain.asset.id,
                entry.name
            );
            continue;
        }
        if (catch err = type.read(self, entity, entry.value, type.defaults, domain))
        {
            self.log_bad_component(domain, entry.name, err);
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

<*
 @param [&in] self
 @param [&in] domain
*>
fn void World.log_bad_component(&self, ecs::DomainEntities* domain, String name, fault reason)
{
    self.log.error("Domain %d: the '%s' of an entity did not read: %s.", domain.asset.id, name, reason);
}
