<* Tests of the loose pieces of a mesh, which are the leaves of a tree. *>
module magic::tests::gems::meshopt;
import std::collections::list, std::math, magic, meshopt::pieces;

// --- Public API ---

fn void two_triangles_at_one_place_are_one_piece() @test => @pool()
{
    Shape shape;
    assets::Mesh mesh = make_leaves(3);

    shape = pieces::find(&mesh);

    test::eq(shape.pieces, 3u);
    test::eq(shape.piece_of[0], shape.piece_of[1]); // They share two places, but no vertex.
    test::ne(shape.piece_of[1], shape.piece_of[2]);
}

fn void an_edge_of_one_triangle_is_a_border() @test => @pool()
{
    assets::Mesh mesh = make_leaves(1);

    Shape shape = pieces::find(&mesh);

    const bool[6] BORDERS = { true, false, true, false, true, true };
    foreach (i, is_border : BORDERS) test::eq(shape.is_border[i], is_border);
}

fn void many_open_pieces_are_leaves() @test => @pool()
{
    assets::Mesh mesh = make_leaves(100);

    test::eq(pieces::find(&mesh).is_leaves(&mesh), true);
}

fn void a_few_pieces_are_not_leaves() @test => @pool()
{
    assets::Mesh mesh = make_leaves(40);

    test::eq(pieces::find(&mesh).is_leaves(&mesh), false);
}

fn void a_mesh_with_a_large_body_is_not_leaves() @test => @pool()
{
    assets::Mesh mesh = make_leaves(100);
    mesh.vertices[2].position.x = 90;

    test::eq(pieces::find(&mesh).is_leaves(&mesh), false);
}

fn void closed_pieces_are_not_leaves() @test => @pool()
{
    assets::Mesh mesh = make_stones(100);

    test::eq(pieces::find(&mesh).is_leaves(&mesh), false);
}

fn void a_mesh_with_no_triangle_has_no_piece() @test => @pool()
{
    assets::Mesh mesh;

    Shape shape = pieces::find(&mesh);

    test::eq(shape.pieces, 0u);
    test::eq(shape.is_leaves(&mesh), false);
    test::eq(shape.thin(tmem, &mesh, 0, 0).indices.len, 0);
}

fn void pieces_with_no_area_are_not_leaves() @test => @pool()
{
    assets::Mesh mesh = make_leaves(100);
    foreach (&vertex : mesh.vertices) vertex.position.y = 0;

    test::eq(pieces::find(&mesh).is_leaves(&mesh), false);
}

fn void a_negative_zero_is_the_same_place_as_a_zero() @test => @pool()
{
    assets::Mesh mesh = make_leaves(1);
    foreach (&vertex : mesh.vertices[..2]) vertex.position.z = -0.0f;

    test::eq(pieces::find(&mesh).pieces, 1u);
}

fn void thin_keeps_some_pieces_of_a_small_bush() @test => @pool()
{
    assets::Mesh mesh = make_leaves(100);
    Shape shape = pieces::find(&mesh);

    assets::Mesh thinner = shape.thin(tmem, &mesh, 0, 100);

    test::eq(pieces::find(&thinner).pieces, 16u);
}

fn void thin_keeps_whole_pieces() @test => @pool()
{
    assets::Mesh mesh = make_leaves(100);
    Shape shape = pieces::find(&mesh);

    assets::Mesh thinner = shape.thin(tmem, &mesh, 50, pieces::area(&mesh));

    test::eq(thinner.indices.len, 50 * 3);
    test::eq(pieces::find(&thinner).pieces, 25u);
    test::eq(thinner.material_slot, 4u);
}

fn void thin_keeps_the_area() @test => @pool()
{
    assets::Mesh mesh = make_leaves(100);
    float area = pieces::area(&mesh);
    Shape shape = pieces::find(&mesh);

    assets::Mesh thinner = shape.thin(tmem, &mesh, 50, area);

    test::eq(math::abs(area - 100) < 0.01, true);
    test::eq(math::abs(pieces::area(&thinner) - area) < 0.1, true);
}

fn void thin_makes_a_piece_larger_around_its_middle() @test => @pool()
{
    assets::Mesh mesh = make_leaves(1);
    Shape shape = pieces::find(&mesh);

    assets::Mesh larger = shape.thin(tmem, &mesh, 2, 4);

    // The middle of its vertices is 0.5, 0.5, and each side is now 2 and not 1.
    test::eq(larger.vertices[0].position, (maths::Vector3){ -0.5, -0.5, 0 });
    test::eq(mesh.vertices[0].position, (maths::Vector3){ 0, 0, 0 });
}

fn void thin_takes_pieces_from_each_side() @test => @pool()
{
    assets::Mesh mesh = make_leaves(1000);
    Shape shape = pieces::find(&mesh);

    assets::Mesh thinner = shape.thin(tmem, &mesh, 500, 1000);

    sz left;
    foreach (vertex : thinner.vertices) if (vertex.position.x < 1000) left++;
    float part = (float)left / (float)thinner.vertices.len;
    test::eq(part > 0.4 && part < 0.6, true);
}

fn void compact_drops_the_vertices_with_no_use() @test => @pool()
{
    assets::Mesh mesh = make_leaves(2);

    assets::Mesh smaller = pieces::compact(tmem, &mesh, { 11, 7, 9 });

    test::eq(smaller.vertices.len, 3);
    test::eq(smaller.vertices[smaller.indices[0]].position, mesh.vertices[11].position);
    test::eq(smaller.vertices[smaller.indices[1]].position, mesh.vertices[7].position);
    test::eq(smaller.vertices[smaller.indices[2]].position, mesh.vertices[9].position);
}

fn void the_vertices_at_the_side_of_a_terrain_stay() @test => @pool()
{
    assets::Mesh mesh = make_terrain(4);

    char[] stays = pieces::find(&mesh).find_seams(&mesh);

    foreach (i, vertex : mesh.vertices)
    {
        bool is_side = vertex.position.x == 0 || vertex.position.x == 4
            || vertex.position.z == 0 || vertex.position.z == 4;
        test::eq(stays[i] == 1, is_side);
    }
}

// --- Private API ---

<*
 Gives squares of 1 metre, 2 metres from each other on a line. The two triangles of one share no vertex.

 @return "from the temporary allocator"
*>
fn assets::Mesh make_leaves(uint count)
{
    const maths::Vector3[6] SQUARE = { { 0, 0, 0 }, { 0, 1, 0 }, { 1, 0, 0 }, { 1, 0, 0 }, { 0, 1, 0 }, { 1, 1, 0 } };
    List{maths::Vector3} corners;
    corners.tinit();
    for (uint leaf; leaf < count; leaf++)
    {
        foreach (corner : SQUARE) corners.push(corner + (maths::Vector3){ (float)leaf * 2, 0, 0 });
    }
    return mesh_of(corners.array_view());
}

<*
 Gives solids with four sides, 2 metres from each other on a line.

 @return "from the temporary allocator"
*>
fn assets::Mesh make_stones(uint count)
{
    const maths::Vector3[4] CORNERS = { { 0, 0, 0 }, { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } };
    const uint[12] SIDES = { 0, 1, 2, 0, 3, 1, 0, 2, 3, 1, 3, 2 };
    List{maths::Vector3} corners;
    corners.tinit();
    for (uint stone; stone < count; stone++)
    {
        foreach (side : SIDES) corners.push(CORNERS[side] + (maths::Vector3){ (float)stone * 2, 0, 0 });
    }
    return mesh_of(corners.array_view());
}

<*
 Gives `size` by `size` squares of 1 metre that hang together.

 @return "from the temporary allocator"
*>
fn assets::Mesh make_terrain(uint size)
{
    const maths::Vector3[6] SQUARE = { { 0, 0, 0 }, { 0, 0, 1 }, { 1, 0, 0 }, { 1, 0, 0 }, { 0, 0, 1 }, { 1, 0, 1 } };
    List{maths::Vector3} corners;
    corners.tinit();
    for (uint i; i < size * size; i++)
    {
        foreach (corner : SQUARE)
        {
            maths::Vector3 place = corner + (maths::Vector3){ (float)(i % size), 0, (float)(i / size) };
            place.y = place.x * 0.3f + place.z * 0.1f; // A slope, so that only its sides are at the sides of the box.
            corners.push(place);
        }
    }
    return mesh_of(corners.array_view());
}

<*
 @param [in] corners : "three for each triangle"
 @return "with a vertex for each corner; from the temporary allocator"
*>
fn assets::Mesh mesh_of(maths::Vector3[] corners)
{
    assets::Mesh mesh = {
        .vertices = alloc::new_array(tmem, assets::Vertex, corners.len),
        .indices = alloc::new_array(tmem, uint, corners.len),
        .material_slot = 4,
    };
    foreach (i, corner : corners)
    {
        mesh.vertices[i].position = corner;
        mesh.indices[i] = (uint)i;
    }
    return mesh;
}
