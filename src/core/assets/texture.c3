<* The texture asset: the pixels of a picture that a material puts on a surface. *>
module magic::assets;
import magic;

// --- Constants and faults ---

<* A texture has no size, or not 4 bytes for each pixel. *>
excuse BAD_TEXTURE;

// --- Types ---

<*
 A picture, or an empty one that a camera draws into. A gem has the serializers of the picture files. The core reads
 only a `.texture` file, which has the fields in JSON. This one is for a camera:

     { "width": 512, "height": 512 }
*>
struct Texture
{
    // Red, green, blue and alpha of each pixel, from 0 to 255, from the top left corner and one row after the other,
    // with no space between the rows. The alpha is not in the other three values. Empty for the target of a camera,
    // which is black until the camera draws. Owned.
    char[] pixels;
    uint width; // In pixels.
    uint height;
}

// --- Public API ---

<* Makes the serializer of `.texture` files, which each app has. *>
fn assets::Serializer texture_serializer() => json_serializer{Texture}();

<*
 @param [&in] self
 @return? BAD_TEXTURE
*>
fn void? Texture.try_check(&self)
{
    if (!self.width || !self.height) return BAD_TEXTURE~;
    if (self.pixels.len && self.pixels.len != (usz)self.width * self.height * 4) return BAD_TEXTURE~;
}
