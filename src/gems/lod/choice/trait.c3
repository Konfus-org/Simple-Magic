<* The trait of a model that wants levels of detail. *>
module lod;
import magic;

// --- Constants and faults ---

<* The distances of the levels are not from near to far, or a part of the triangles is not between 0 and 1. *>
excuse BAD_LEVELS;

// --- Types ---

<*
 Gives a model simpler versions, which its entities show when they are far from each camera. In the meta file of the
 model, `"Lod": {}` lets the gem choose the distances for the size of the model. This one chooses them itself:

     "Lod": { "levels": [{ "distance": 20, "triangles": 0.25 }, { "distance": 50, "triangles": 0.06 }] }
*>
struct Lod
{
    Level[] levels; // From near to far. Empty for the ones of the gem. Owned.
}

<* One simpler version of a model. *>
struct Level
{
    // Where the level starts: from the camera to the middle of the model, in metres. It is for an entity with a scale
    // of 1 and a camera with an angle of 60 degrees that fills the window. A larger entity starts it farther away.
    float distance;
    float triangles; // The part of the triangles of the model that the level has, from 0 to 1.
    assets::Handle{assets::Model} model; // The simpler version. The bake sets it.
}

// --- Public API ---

<*
 @param [&in] self
 @return? BAD_LEVELS
*>
fn void? Lod.try_check(&self)
{
    float last;
    foreach (level : self.levels)
    {
        if (!(level.distance > last && level.triangles > 0 && level.triangles < 1)) return BAD_LEVELS~;
        last = level.distance;
    }
}
