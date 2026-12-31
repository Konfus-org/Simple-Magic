<* Tests of the texture: what a `.texture` file must have. *>
module magic::tests::assets;
import magic;

// --- Constants and faults ---

const assets::Handle{assets::Texture} CANVAS = { 9 };

// --- Public API ---

fn void a_texture_with_only_a_size_loads_empty() @test
{
    @with_texture(`{ "width": 4, "height": 2 }`; assets::Registry* registry)
    {
        assets::Texture* texture = assets::try_load(registry, CANVAS) ?? null;

        test::ne(texture, null);
        test::eq(texture.width, 4U);
        test::eq(texture.height, 2U);
        test::eq(texture.pixels.len, 0);
    };
}

fn void a_texture_has_the_pixels_of_its_file() @test
{
    @with_texture(`{ "width": 1, "height": 2, "pixels": [1, 2, 3, 4, 5, 6, 7, 8] }`; assets::Registry* registry)
    {
        assets::Texture* texture = assets::try_load(registry, CANVAS) ?? null;

        test::ne(texture, null);
        test::eq(texture.pixels[7], (char)8);
    };
}

fn void a_texture_that_no_gpu_can_have_does_not_load() @test
{
    const String[*] WRONG = {
        `{ "width": 4 }`,
        `{ "height": 4 }`,
        `{ "width": 1, "height": 1, "pixels": [1, 2, 3] }`,
    };
    foreach (text : WRONG)
    {
        @with_texture(text; assets::Registry* registry)
        {
            test::eq(@catch(assets::try_load(registry, CANVAS)), assets::NOT_LOADED);
        };
    }
}

// --- Private API ---

<* Runs the body with the registry of an app that has one texture. The app stops if it does not free its memory. *>
macro @with_texture(String text; @body(assets::Registry* registry))
{
    FakeFile[*] files = { { "a.texture", text }, { "a.texture.meta", `{ "id": 9 }` } };
    support::@with_app(files: files[..]; app::Application* app, Machine* machine)
    {
        @body(&app.assets);
    };
}
