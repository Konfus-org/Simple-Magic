<* The texture asset: the pixels of a picture that a material puts on a surface. *>
module magic::assets;

// --- Types ---

<* A picture. The core reads no picture file: a gem has the loaders. *>
struct Texture
{
    // Red, green, blue and alpha of each pixel, from 0 to 255, from the top left corner and one row after the other,
    // with no space between the rows. The alpha is not in the other three values. Owned.
    char[] pixels;
    uint width; // In pixels.
    uint height;
}
