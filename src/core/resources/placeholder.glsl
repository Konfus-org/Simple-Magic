// The look of a thing whose asset failed. The texture has a message on a grid, which moves over the thing. The place in
// the world gives the place in the texture, because the model can have no good places of its own.
#pragma unlit
uniform sampler2D color_map;

const float PIXELS_IN_A_METRE = 128.0;
const float SPEED = 0.25; // In metres in a second.

#pragma vertex
void vertex(inout Vertex vertex)
{
    vertex.uv = vertex.normal.xz; // A normal has a length of 1, so these two are enough for the part below.
}

#pragma fragment
void surface(inout Surface surface)
{
    vec2 side = surface.uv;
    vec2 slope = abs(side);
    float up = sqrt(max(1.0 - dot(side, side), 0.0));
    vec3 position = surface.position;
    vec2 place = vec2(side.y > 0.0 ? -position.x : position.x, -position.y);
    if (slope.x > slope.y) place.x = side.x > 0.0 ? position.z : -position.z;
    if (up > max(slope.x, slope.y)) place = vec2(position.x, -position.z);
    place.x += time * SPEED;
    surface.color = texture(color_map, place * PIXELS_IN_A_METRE / vec2(textureSize(color_map, 0))).rgb;
}
