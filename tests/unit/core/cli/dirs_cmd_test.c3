<* Tests of the option `--dirs`. *>
module magic::tests::cli;
import magic;

// --- Public API ---

fn void the_dirs_option_sets_the_root() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--dirs", "root", "gems", "assets" });
    defer app.commands.free();

    test::eq(app.dirs.root, "root");
}

fn void the_dirs_option_sets_the_gem_folder() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--dirs", "root", "gems", "assets" });
    defer app.commands.free();

    test::eq(app.dirs.gem_folder, "gems");
}

fn void the_dirs_option_sets_the_asset_folder() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--dirs", "root", "gems", "assets" });
    defer app.commands.free();

    test::eq(app.dirs.asset_folder, "assets");
}

fn void the_dirs_option_with_too_few_values_leaves_the_folders_alone() @test
{
    app::Application app;
    defer app.log.free();

    app.commands.init(&app, { "app", "--dirs", "root", "gems" });
    defer app.commands.free();

    test::eq(app.dirs.root, "");
}

fn void the_folders_stay_after_the_queue_frees_them() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        app.commands.queue.push("dirs", { "root", "gems", "assets" });

        app.commands.process_queue(app);

        test::eq(app.dirs.root, "root");
        test::eq(app.dirs.asset_folder, "assets");
    };
}
