<* Tests of the option `--dirs`. *>
module magic::tests::cli;
import magic;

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

    app.commands.init(&app, { "app", "--dirs", "root", "gems" });
    defer app.commands.free();

    test::eq(app.dirs.root, "");
}
