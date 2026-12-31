<* Tests of the picture that says what failed, and of the cube that has it. *>
module magic::tests::graphics;
import magic, magic::graphics @public;

// --- Constants and faults ---

const char[3] RED = { 200, 0, 0 };

const char[3] DARK_RED = { 50, 0, 0 };

const char[3] WHITE = { 255, 255, 255 };

// --- Types ---

<* A material that must show a placeholder. *>
struct BrokenMaterial
{
    String text; // Of `plain.material`.
    int broken; // The place of a file that does not load, or -1.
    ulong id; // Of the asset in the message.
    graphics::Failure failure;
}

// --- Public API ---

fn void a_message_has_the_dots_of_its_letters() @test
{
    // The dots of an `L`: a line at the left, and a line at the bottom.
    const String[7] ROWS = { "#....", "#....", "#....", "#....", "#....", "#....", "#####" };
    assets::Texture picture = graphics::draw_message(mem, "L", RED);
    defer alloc::free(mem, picture.pixels);

    foreach (y, row : ROWS)
    {
        foreach (x, dot : row)
        {
            char[3] pixel = pixel_of(&picture, 4 + (usz)x * 2, 9 + (usz)y * 2);
            test::@check(pixel == (dot == '#' ? WHITE : DARK_RED), "The dot %d, %d is %s", x, y, pixel);
        }
    }
}

fn void a_message_is_on_a_grid() @test
{
    assets::Texture picture = graphics::draw_message(mem, "L", RED);
    defer alloc::free(mem, picture.pixels);

    test::eq(picture.width, 64U);
    test::eq(picture.height, 64U);
    test::eq(picture.pixels.len, 64 * 64 * 4);
    test::eq(pixel_of(&picture, 40, 0) == RED, true);
    test::eq(pixel_of(&picture, 40, 32) == RED, true);
    test::eq(pixel_of(&picture, 32, 20) == RED, true);
    test::eq(pixel_of(&picture, 0, 50) == RED, true);
    test::eq(pixel_of(&picture, 40, 50) == DARK_RED, true);
}

fn void no_line_of_the_grid_goes_through_a_letter() @test
{
    assets::Texture picture = graphics::draw_message(mem, "      ", RED);
    defer alloc::free(mem, picture.pixels);

    test::eq(pixel_of(&picture, 32, 20) == DARK_RED, true);
    test::eq(pixel_of(&picture, 32, 50) == RED, true);
}

fn void each_pixel_of_the_grid_has_its_color() @test
{
    // The text is 6 spaces, which are 72 pixels wide and start at the pixel 4.
    assets::Texture picture = graphics::draw_message(mem, "      ", RED);
    defer alloc::free(mem, picture.pixels);

    for (usz y; y < picture.height; y++)
    {
        for (usz x; x < picture.width; x++)
        {
            bool is_behind_text = y < 32 && x >= 2 && x < 76;
            bool is_line = y % 32 < 2 || (x % 32 < 2 && !is_behind_text);
            char[3] pixel = pixel_of(&picture, x, y);
            test::@check(pixel == (is_line ? RED : DARK_RED), "The pixel %d, %d is %s", x, y, pixel);
        }
    }
}

fn void the_first_and_the_last_character_of_the_font_are_no_question_mark() @test
{
    // The top left dot of a `~` and of a `?` are different, and a space has no dot.
    assets::Texture picture = graphics::draw_message(mem, "~ ", RED);
    defer alloc::free(mem, picture.pixels);

    usz dots;
    for (usz x = 16; x < 28; x++)
    {
        for (usz y = 2; y < 32; y++) if (pixel_of(&picture, x, y) == WHITE) dots++;
    }
    test::eq(dots, (usz)0);
    test::eq(pixel_of(&picture, 4, 11) == WHITE, true);
    test::eq(pixel_of(&picture, 4, 9) == WHITE, false);
    test::eq(pixel_of(&picture, 6, 9) == WHITE, true);
    test::eq(pixel_of(&picture, 8, 9) == WHITE, false);
}

fn void two_covers_are_the_same_with_the_same_asset_and_failure() @test
{
    graphics::CoverKey key = { 1, 2 };

    test::eq(key.equals({ 1, 2 }), true);
    test::eq(key.equals({ 1, 3 }), false);
    test::eq(key.equals({ 3, 2 }), false);
}

fn void a_character_that_the_font_does_not_have_is_a_question_mark() @test
{
    assets::Texture unknown = graphics::draw_message(mem, "\x01\x7F\xFF", RED);
    defer alloc::free(mem, unknown.pixels);
    assets::Texture marks = graphics::draw_message(mem, "???", RED);
    defer alloc::free(mem, marks.pixels);

    test::eq(unknown.pixels == marks.pixels, true);
}

fn void a_message_that_is_too_long_is_cut() @test => @pool()
{
    String text = string::tformat("%200s", "x");
    assets::Texture cut = graphics::draw_message(mem, text, RED);
    defer alloc::free(mem, cut.pixels);

    test::eq(cut.width, (128U * 12 / 32 + 2) * 32);
}

fn void the_cube_shows_its_outside() @test => @pool()
{
    assets::Model cube = graphics::make_cube();

    test::eq(@ok(cube.try_check()), true);
    assets::Mesh mesh = cube.meshes[0];
    test::eq(mesh.indices.len, 36);
    for (usz i; i < mesh.indices.len; i += 3)
    {
        assets::Vertex first = mesh.vertices[mesh.indices[i]];
        maths::Vector3 a = mesh.vertices[mesh.indices[i + 1]].position - first.position;
        maths::Vector3 b = mesh.vertices[mesh.indices[i + 2]].position - first.position;
        // With +Z forward, the cross product of a triangle that goes clockwise points to the person who sees it.
        test::eq(a.cross(b).dot(first.normal) > 0, true);
        test::eq(first.position.dot(first.normal), 0.5f);
    }
}

fn void a_model_that_is_not_there_is_a_cube_with_its_name() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        machine.files[HOUSE_FILE].text = "{";
        add_model(app, HOUSE, PLAIN);
        add_model(app, 99, PLAIN);

        draw(app);
        draw(app);

        test::eq(machine.calls.count("upload mesh"), 1);
        test::eq(machine.calls.count("upload colors"), 2);
        test::eq(machine.calls.count("draw 1 with"), 4);
        test::eq(has_cover(app, HOUSE, MODEL_LOAD), true);
        test::eq(has_cover(app, 99, MODEL_LOAD), true);
        foreach (material : machine.materials) test::eq(material.is_placeholder, true);
    };
}

fn void an_entity_with_no_model_is_not_drawn() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, 0, PLAIN);

        draw(app);

        test::eq(machine.calls.count("draw "), 0);
        test::eq(machine.calls.count("upload"), 0);
    };
}

fn void a_model_that_comes_takes_the_place_of_its_cube() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        machine.files[HOUSE_FILE].text = "{";
        add_model(app, HOUSE, PLAIN);
        draw(app);
        change(app, machine, HOUSE_FILE, "{}");

        draw(app);
        draw(app);

        test::eq(machine.materials[0].id, PLAIN);
        test::eq(machine.calls.count("drop_texture"), 1);
        test::eq(app.renderer.resources.covers.len(), 0);
    };
}

fn void a_placeholder_says_what_failed() @test
{
    const BrokenMaterial[*] CASES = {
        { `{`, -1, PLAIN, MATERIAL_LOAD },
        { `{ "color_map": 5 }`, (int)PICTURE_FILE, PICTURE, TEXTURE_LOAD },
        { `{ "normal_map": 5 }`, (int)PICTURE_FILE, PICTURE, TEXTURE_LOAD },
        { `{ "shader": 7, "textures": { "floor": 5 } }`, (int)PICTURE_FILE, PICTURE, TEXTURE_LOAD },
        { `{ "color_map": 99 }`, -1, PLAIN, MATERIAL_LOAD }, // A file with a wrong id does not load.
        { `{ "shader": 7 }`, (int)PROGRAM_FILE, 7, SHADER_COMPILE },
    };
    foreach (it : CASES)
    {
        @with_scene(; app::Application* app, Machine* machine)
        {
            machine.files[PLAIN_FILE].text = it.text;
            if (it.broken >= 0) machine.files[it.broken].text = "";
            add_model(app, HOUSE, PLAIN);

            draw(app);

            test::@check(machine.materials[0].is_placeholder, "%s has no placeholder", it.text);
            test::@check(has_cover(app, it.id, it.failure), "%s has a different message", it.text);
            test::eq(app.renderer.resources.covers.len(), 1);
            // Each slot of the model has its own material.
            test::eq(machine.materials[1].is_placeholder, false);
        };
    }
}

fn void a_shader_whose_file_goes_did_not_load() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, WAVE);
        draw(app);
        test::eq(machine.materials[0].is_placeholder, false);

        app.assets.unregister("Assets/a.program");
        draw(app);

        test::eq(has_cover(app, 7, SHADER_LOAD), true);
    };
}

fn void what_the_renderer_cannot_have_gets_a_placeholder() @test
{
    const String[*] TEXTS = { `{ "color_map": 5 }`, `{ "shader": 7 }` };
    foreach (text : TEXTS)
    {
        @with_scene(; app::Application* app, Machine* machine)
        {
            add_model(app, HOUSE, PLAIN);
            draw(app);
            machine.has_no_uploads = true;
            change(app, machine, PLAIN_FILE, text);

            draw(app);

            bool is_shader = text == TEXTS[1];
            test::eq(machine.materials[0].is_placeholder, true);
            test::eq(has_cover(app, is_shader ? 7 : PICTURE, is_shader ? SHADER_DRAW : TEXTURE_DRAW), true);
        };
    }
}

fn void two_materials_with_one_broken_texture_share_a_placeholder() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        machine.files[PICTURE_FILE].text = "";
        add_model(app, HOUSE, BRICK);
        add_model(app, HOUSE, FOAM);

        draw(app);

        test::eq(machine.calls.count("upload colors"), 1);
        test::eq(app.renderer.resources.covers.len(), 1);
    };
}

fn void two_placeholders_have_different_ids_that_no_asset_has() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        graphics::Material first = app.renderer.resources.material({ 98 });
        graphics::Material second = app.renderer.resources.material({ 99 });

        test::ne(first.id, second.id);
        test::eq(first.id > long::max && second.id > long::max, true);
        test::eq(first.color_map != second.color_map, true);
    };
}

fn void a_placeholder_goes_when_its_asset_comes() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        machine.files[PICTURE_FILE].text = "";
        add_model(app, HOUSE, BRICK);
        draw(app);
        test::eq(machine.materials[0].is_placeholder, true);
        change(app, machine, PICTURE_FILE, "pixels");

        draw(app);
        draw(app);

        test::eq(machine.materials[0].id, BRICK);
        test::eq(machine.materials[0].is_placeholder, false);
        test::eq(machine.calls.count("drop_texture"), 1);
    };
}

fn void a_placeholder_is_uploaded_one_time() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        machine.files[PLAIN_FILE].text = "{";
        add_model(app, 99, PLAIN);
        add_model(app, HOUSE, PLAIN);
        app.world.try_load({ 98 })!!;
        draw(app);
        sz uploads = machine.calls.count("upload");

        for (usz i; i < 6; i++) draw(app);

        test::eq(machine.calls.count("upload"), uploads);
        test::eq(machine.calls.count("drop_"), 0);
    };
}

fn void a_placeholder_gets_the_new_name_of_a_file() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        machine.files[HOUSE_FILE].text = "{";
        add_model(app, HOUSE, PLAIN);
        draw(app);
        ulong old = machine.materials[0].id;

        app.assets.unregister("Assets/house.model");
        draw(app);
        draw(app);

        test::ne(machine.materials[0].id, old);
        test::eq(machine.calls.count("upload colors"), 2);
        test::eq(machine.calls.count("drop_texture"), 1);
    };
}

fn void a_cube_has_no_placeholder_for_its_material() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        machine.files[PLAIN_FILE].text = "{";
        add_model(app, 99, PLAIN);

        draw(app);

        test::eq(app.renderer.resources.covers.len(), 1);
    };
}

fn void clear_drops_the_placeholders() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, 99, PLAIN);
        draw(app);

        app.renderer.resources.clear();

        test::eq(machine.calls.count("drop_mesh"), 1);
        test::eq(machine.calls.count("drop_texture"), 1);
        test::eq(app.renderer.resources.has_copies(), false);
        draw(app);
        test::eq(machine.calls.count("upload mesh"), 2);
    };
}

fn void a_domain_that_is_not_there_is_a_cube_at_its_place() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        ecs::LoadedDomain domain = app.world.try_load({ 99 }, { 7, 0, 0 }) ?? 0;

        draw(app);

        test::eq(machine.calls.count("draw 1 with"), 1);
        test::eq(machine.materials[0].is_placeholder, true);
        test::eq(has_cover(app, 99, DOMAIN_LOAD), true);
        test::eq(machine.drawn[0].position == (maths::Vector3){ 7, 1, 0 }, true);
        test::eq(machine.drawn[0].scale == (maths::Vector3){ 2, 2, 2 }, true);

        app.world.unload(domain);
        draw(app);
        test::eq(machine.calls.count("draw 1 with"), 1);
    };
}

// --- Private API ---

<* @param [&in] picture *>
fn char[3] pixel_of(assets::Texture* picture, usz x, usz y)
{
    char[] pixel = picture.pixels[(y * picture.width + x) * 4:4];
    return { pixel[0], pixel[1], pixel[2] };
}

<* @param [&in] app *>
fn bool has_cover(app::Application* app, ulong id, graphics::Failure failure)
{
    return app.renderer.resources.covers.has_key({ id, failure.ordinal });
}
