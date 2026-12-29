<* The domain asset: a part of a realm, with the entities that are there. *>
module magic::assets;
import magic;

// --- Types ---

<*
 A part of a realm, which the world loads and unloads as one. A `.domain` file names the components of each entity:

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

 A component is one that `World.register` knows. A rotation is the three angles of `maths::rotation`. A position starts
 at the corner of the domain.
*>
struct Domain
{
    assets::Json[] entities; // The world reads them, because it knows the component types. Owned.
}

// --- Public API ---

<* Makes the loader of `.domain` files, which each app has. *>
fn assets::Loader domain_loader()
{
    return json_loader{Domain}();
}
