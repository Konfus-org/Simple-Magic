<* The domain asset: a part of a world, with the entities that are there. *>
module magic::assets;
import magic;

// --- Types ---

<*
 A part of a world that loads and unloads as one, such as a house, a level or the things that are always there. A
 `.domain` file names the components of each entity:

     {
         "entities": [
             {
                 "Transform": { "position": [2, 0, 3], "rotation": [0, 90, 0] },
                 "Renderer": { "model": 1, "materials": [2] },
                 "Spin": { "speed": 45 },
                 "tags": ["enemy"]
             }
         ]
     }

 A component is one that `World.register_component` got. A rotation is the three angles of `maths::rotation`. A
 position starts at the place where the domain loads.
*>
struct Domain
{
    assets::Json[] entities; // The world reads them, because it knows the component types. Owned.
}

// --- Public API ---

<* Makes the serializer of `.domain` files, which each app has. *>
fn assets::Serializer domain_serializer()
{
    return json_serializer{Domain}();
}
