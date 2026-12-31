<* Tests of the option `--render-backend`. *>
module magic::tests::cli;
import magic;

// --- Public API ---

fn void the_render_backend_option_sets_the_backend() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--render-backend", "vulkan" });
    defer app.commands.free();

    test::eq(app.render_backend, graphics::Backend.VULKAN);
}

fn void the_render_backend_option_reads_the_name_in_any_letter_case() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--render-backend", "Metal" });
    defer app.commands.free();

    test::eq(app.render_backend, graphics::Backend.METAL);
}

fn void the_render_backend_option_with_an_unknown_name_leaves_the_backend_alone() @test
{
    app::Application app;
    defer app.log.free();

    app.commands.init(&app, { "app", "--render-backend", "crayons" });
    defer app.commands.free();

    test::eq(app.render_backend, graphics::Backend.NONE);
}

fn void the_render_backend_option_warns_about_an_unknown_name() @test
{
    @with_commands({ "app", "--render-backend", "crayons" }; app::Application* app, Heard* heard)
    {
        test::eq(heard.count("--render-backend needs a render backend"), 1);
    };
}
