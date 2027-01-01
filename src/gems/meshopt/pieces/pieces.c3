<* The loose pieces of a mesh, such as the leaves of a tree. *>
module meshopt::pieces;
import std::collections::list, std::collections::map, std::math, std::sort, magic;

// --- Constants and faults ---

<* The fewest pieces that are leaves, and not the parts of a thing. *>
const uint MIN_LEAVES = 64;

<* The fewest pieces that `thin` keeps, so that a small bush does not lose all its leaves. *>
const uint MIN_KEPT = 16;

<* The largest part of the area that one leaf has. The trunk of a tree has more. *>
const float MAX_LEAF_AREA = 0.05;

<* The part of the area that open pieces must have. A leaf is open, and a log or a brick is closed. *>
const float MIN_OPEN_AREA = 0.9;

// --- Types ---

<* How the triangles of a mesh hang together, from the temporary allocator of `find`. *>
struct Shape
{
    uint[] places; // For each vertex: the first vertex at the same place.
    uint[] piece_of; // For each triangle: the number of its piece.
    uint pieces;
    bool[] is_border; // For each index: no second triangle has the edge from it to the next corner.
}

// --- Public API ---

<*
 @param [&in] mesh
 @return "from the temporary allocator"
*>
fn Shape find(assets::Mesh* mesh)
{
    Shape shape = {
        .places = alloc::new_array(tmem, uint, mesh.vertices.len),
        .piece_of = alloc::new_array(tmem, uint, mesh.indices.len / 3),
        .is_border = alloc::new_array(tmem, bool, mesh.indices.len),
    };
    shape.find_places(mesh);
    shape.find_pieces(mesh);
    shape.find_borders(mesh);
    return shape;
}

<*
 Says if the mesh is many small things with no body, such as leaves. To take corners away from them makes them go, so
 use `thin` for them.

 @param [&in] self
 @param [&in] mesh
*>
fn bool Shape.is_leaves(&self, assets::Mesh* mesh) => @pool()
{
    if (self.pieces < MIN_LEAVES) return false;
    float[] areas = alloc::new_array(tmem, float, self.pieces);
    bool[] is_open = alloc::new_array(tmem, bool, self.pieces);
    foreach (triangle, piece : self.piece_of)
    {
        areas[piece] += area_of(mesh, triangle);
        for (sz corner; corner < 3; corner++) if (self.is_border[triangle * 3 + corner]) is_open[piece] = true;
    }
    float whole;
    float largest;
    float open;
    foreach (piece, area : areas)
    {
        whole += area;
        largest = max(largest, area);
        if (is_open[piece]) open += area;
    }
    if (whole <= 0) return false;
    return largest <= whole * MAX_LEAF_AREA && open >= whole * MIN_OPEN_AREA;
}

<*
 Gives the vertices that two meshes beside each other share, such as those at the side of a part of a terrain. If they
 move, there is a gap between the two.

 @param [&in] self
 @param [&in] mesh
 @return "1 for each vertex that must stay; from the temporary allocator"
*>
fn char[] Shape.find_seams(&self, assets::Mesh* mesh)
{
    char[] stays = alloc::new_array(tmem, char, mesh.vertices.len);
    maths::Vector3 low = float::inf;
    maths::Vector3 high = -float::inf;
    foreach (&vertex : mesh.vertices)
    {
        low = math::min(low, vertex.position);
        high = math::max(high, vertex.position);
    }
    maths::Vector3 near = (high - low) * 0.0001f;
    foreach (i, is_border : self.is_border)
    {
        if (!is_border) continue;
        uint a = self.places[mesh.indices[i]];
        uint b = self.places[mesh.indices[next_corner(i)]];
        maths::Vector3 from = mesh.vertices[a].position;
        maths::Vector3 to = mesh.vertices[b].position;
        for (sz axis; axis < 3; axis++)
        {
            bool is_low = from[axis] <= low[axis] + near[axis] && to[axis] <= low[axis] + near[axis];
            bool is_high = from[axis] >= high[axis] - near[axis] && to[axis] >= high[axis] - near[axis];
            if (is_low || is_high) stays[a] = stays[b] = 1;
        }
    }
    foreach (i, place : self.places) stays[i] = stays[place];
    return stays;
}

<*
 Keeps some of the pieces and makes them larger, so that a tree with fewer leaves looks as full as before.

 @param [&in] self
 @param [&in] mesh
 @param triangles : "about how many to keep, but at least `MIN_KEPT` pieces stay"
 @param area : "the area that the result has, in square metres"
 @return "each slice is from `allocator`"
*>
fn assets::Mesh Shape.thin(
    &self,
    Allocator allocator,
    assets::Mesh* mesh,
    sz triangles,
    float area
) => @pool()
{
    uint[] sizes = alloc::new_array(tmem, uint, self.pieces);
    foreach (piece : self.piece_of) sizes[piece]++;

    // In an order that looks random, so that no side of the tree loses more, but that is the same in each bake.
    ulong[] order = alloc::new_array(tmem, ulong, self.pieces);
    foreach (i, &key : order)
    {
        ulong mixed = (ulong)i * 0x9E37_79B9_7F4A_7C15;
        *key = (mixed & 0xFFFF_FFFF_0000_0000) | (ulong)i;
    }
    sort::quicksort(order);
    bool[] is_kept = alloc::new_array(tmem, bool, self.pieces);
    sz kept;
    foreach (i, key : order)
    {
        if (kept >= triangles && i >= MIN_KEPT) break;
        uint piece = (uint)key;
        is_kept[piece] = true;
        kept += sizes[piece];
    }

    List{uint} indices;
    indices.tinit();
    float kept_area;
    foreach (triangle, piece : self.piece_of)
    {
        if (!is_kept[piece]) continue;
        kept_area += area_of(mesh, triangle);
        for (sz corner; corner < 3; corner++) indices.push(mesh.indices[triangle * 3 + corner]);
    }
    assets::Mesh grown = *mesh;
    grown.vertices = alloc::new_array(tmem, assets::Vertex, mesh.vertices.len);
    grown.vertices[..] = mesh.vertices[..];
    if (kept_area > 0) self.grow(&grown, is_kept, math::sqrt(area / kept_area));
    return compact(allocator, &grown, indices.array_view());
}

<*
 Copies the vertices that the indices use.

 @param [&in] mesh
 @param [in] indices : "of the vertices of `mesh`"
 @return "each slice is from `allocator`"
*>
fn assets::Mesh compact(Allocator allocator, assets::Mesh* mesh, uint[] indices) => @pool()
{
    uint[] numbers = alloc::new_array(tmem, uint, mesh.vertices.len); // From 1, and 0 for a vertex with no use.
    uint count;
    foreach (index : indices) if (!numbers[index]) numbers[index] = ++count;

    assets::Mesh made = {
        .vertices = alloc::new_array(allocator, assets::Vertex, count),
        .indices = alloc::new_array(allocator, uint, indices.len),
        .material_slot = mesh.material_slot,
    };
    foreach (i, number : numbers) if (number) made.vertices[number - 1] = mesh.vertices[i];
    foreach (i, index : indices) made.indices[i] = numbers[index] - 1;
    return made;
}

<*
 @param [&in] mesh
 @return "in square metres"
*>
fn float area(assets::Mesh* mesh)
{
    float whole;
    for (sz triangle; triangle < mesh.indices.len / 3; triangle++) whole += area_of(mesh, triangle);
    return whole;
}

// --- Private API ---

module meshopt::pieces @private;
import std::collections::list, std::collections::map, std::hash::fnv32a, std::math, magic;

// --- Types ---

struct Place
{
    float x;
    float y;
    float z;
}

<* @param [&in] self *>
fn uint Place.hash(&self) => fnv32a::hash(((char*)self)[:Place::size]);

<* @param [&in] self *>
fn bool Place.equals(&self, Place other) => self.x == other.x && self.y == other.y && self.z == other.z;

<*
 @param [&inout] self
 @param [&in] mesh
*>
fn void Shape.find_places(&self, assets::Mesh* mesh) => @pool()
{
    HashMap{Place, uint} first;
    first.tinit();
    foreach (i, &vertex : mesh.vertices)
    {
        // `+ 0` makes the negative zero, which has other bytes, a zero.
        Place place = { vertex.position.x + 0.0f, vertex.position.y + 0.0f, vertex.position.z + 0.0f };
        if (try known = first.get(place))
        {
            self.places[i] = known;
            continue;
        }
        first.set(place, (uint)i);
        self.places[i] = (uint)i;
    }
}

<*
 @param [&inout] self
 @param [&in] mesh
*>
fn void Shape.find_pieces(&self, assets::Mesh* mesh) => @pool()
{
    // Each place points at a different one of its piece, and the last one points at itself.
    uint[] links = alloc::new_array(tmem, uint, mesh.vertices.len);
    foreach (i, &link : links) *link = (uint)i;
    for (sz i; i < mesh.indices.len; i += 3)
    {
        uint end = end_of(links, self.places[mesh.indices[i]]);
        links[end_of(links, self.places[mesh.indices[i + 1]])] = end;
        links[end_of(links, self.places[mesh.indices[i + 2]])] = end;
    }

    uint[] numbers = alloc::new_array(tmem, uint, mesh.vertices.len); // From 1.
    foreach (triangle, &piece : self.piece_of)
    {
        uint end = end_of(links, self.places[mesh.indices[triangle * 3]]);
        if (!numbers[end]) numbers[end] = ++self.pieces;
        *piece = numbers[end] - 1;
    }
}

<* @param [inout] links *>
fn uint end_of(uint[] links, uint place)
{
    while (links[place] != place)
    {
        links[place] = links[links[place]]; // So that the next search is shorter.
        place = links[place];
    }
    return place;
}

<*
 @param [&inout] self
 @param [&in] mesh
*>
fn void Shape.find_borders(&self, assets::Mesh* mesh) => @pool()
{
    HashMap{ulong, uint} uses;
    uses.tinit();
    foreach (i, index : mesh.indices) (*uses.get_or_create_ref(self.edge_of(mesh, i)))++;
    foreach (i, &is_border : self.is_border) *is_border = (uses.get(self.edge_of(mesh, i)) ?? 0) == 1;
}

<*
 Gives the two ends of the edge from the corner `i`, the same for both directions.

 @param [&in] self
 @param [&in] mesh
*>
fn ulong Shape.edge_of(&self, assets::Mesh* mesh, sz i)
{
    uint a = self.places[mesh.indices[i]];
    uint b = self.places[mesh.indices[next_corner(i)]];
    return (ulong)min(a, b) << 32 | max(a, b);
}

<*
 Makes each kept piece larger around its middle.

 @param [&in] self
 @param [&inout] mesh
 @param [in] is_kept : "for each piece"
*>
fn void Shape.grow(&self, assets::Mesh* mesh, bool[] is_kept, float factor) => @pool()
{
    uint[] piece_at = alloc::new_array(tmem, uint, mesh.vertices.len); // From 1, and 0 for a vertex with no use.
    foreach (i, index : mesh.indices) piece_at[index] = self.piece_of[i / 3] + 1;
    maths::Vector3[] middles = alloc::new_array(tmem, maths::Vector3, self.pieces);
    uint[] counts = alloc::new_array(tmem, uint, self.pieces);
    foreach (i, piece : piece_at)
    {
        if (!piece) continue;
        middles[piece - 1] += mesh.vertices[i].position;
        counts[piece - 1]++;
    }
    foreach (i, piece : piece_at)
    {
        if (!piece || !is_kept[piece - 1]) continue;
        maths::Vector3 middle = middles[piece - 1] / (float)counts[piece - 1];
        mesh.vertices[i].position = middle + (mesh.vertices[i].position - middle) * factor;
    }
}

fn sz next_corner(sz i) => i % 3 == 2 ? i - 2 : i + 1;

<* @param [&in] mesh *>
fn float area_of(assets::Mesh* mesh, sz triangle)
{
    maths::Vector3 a = mesh.vertices[mesh.indices[triangle * 3]].position;
    maths::Vector3 b = mesh.vertices[mesh.indices[triangle * 3 + 1]].position;
    maths::Vector3 c = mesh.vertices[mesh.indices[triangle * 3 + 2]].position;
    return (b - a).cross(c - a).length() * 0.5f;
}
