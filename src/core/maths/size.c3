<* The size of a window or a screen, and a part of one. *>
module magic::maths;

// --- Types ---

<* A width and height, in pixels. *>
struct Size
{
    uint width;
    uint height;
}

<* A part of a picture. The whole picture is 1 wide and 1 high, and 0, 0 is its top left corner. *>
struct Area
{
    float x;
    float y;
    float width;
    float height;
}

// --- Public API ---

<* Says if the area has a size and is in the picture. *>
fn bool Area.is_valid(self)
{
    const float ROUNDING = 0.0001; // Such as in 0.7 + 0.3.
    return self.width > 0 && self.height > 0 && self.x >= 0 && self.y >= 0
        && self.x + self.width <= 1 + ROUNDING && self.y + self.height <= 1 + ROUNDING;
}
