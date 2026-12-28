<* The file watcher: reloading gems whose files change. *>
module magic::tests::gems;
import magic;

// --- Tests ---

fn void the_watcher_leaves_an_unchanged_gem_alone() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        watch_at(app, { 0, 250, 500, 750, 1000 });

        test::eq(machine.heard.count("hot: unloaded"), 0);
    };
}

fn void the_watcher_reloads_a_changed_gem_once_it_settles() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        watch_at(app, { 0 });
        machine.library(HOT_FILE).stamp = 2;

        watch_at(app, { 250, 500 });

        test::eq(machine.heard.count("hot: loaded, load 2"), 1);
    };
}

fn void the_watcher_waits_for_a_change_to_settle() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        app.gems.watcher.settle_time = 1000; // Longer than a poll, so polling alone would not wait.
        watch_at(app, { 0 });
        machine.library(HOT_FILE).stamp = 2;

        watch_at(app, { 250, 500, 750, 1000 });

        test::eq(machine.heard.count("hot: unloaded"), 0);
    };
}

fn void the_watcher_waits_while_a_file_keeps_changing() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        watch_at(app, { 0 });
        machine.library(HOT_FILE).stamp = 2;
        watch_at(app, { 250 });
        machine.library(HOT_FILE).stamp = 3;

        watch_at(app, { 500 });

        test::eq(machine.heard.count("hot: unloaded"), 0);
    };
}

fn void the_watcher_waits_out_a_file_gone_mid_build() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        watch_at(app, { 0 });
        machine.library(HOT_FILE).stamp = 0;

        watch_at(app, { 250, 500, 750 });

        test::eq(machine.heard.count("hot: unloaded"), 0);
    };
}

fn void a_file_back_as_it_was_is_not_a_change() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        watch_at(app, { 0 });
        machine.library(HOT_FILE).stamp = 2;
        watch_at(app, { 250 });
        machine.library(HOT_FILE).stamp = 1;

        watch_at(app, { 500, 750 });

        test::eq(machine.heard.count("hot: unloaded"), 0);
    };
}

fn void the_watcher_reloads_a_changed_gem_only_once() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        watch_at(app, { 0 });
        machine.library(HOT_FILE).stamp = 2;

        watch_at(app, { 250, 500, 750, 1000, 1250 });

        test::eq(machine.heard.count("hot: unloaded"), 1);
    };
}

fn void the_watcher_polls_no_sooner_than_its_interval() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        app.gems.watcher.settle_time = 0;
        watch_at(app, { 0 });
        machine.library(HOT_FILE).stamp = 2;

        watch_at(app, { 100, 200 });

        test::eq(machine.heard.count("hot: unloaded"), 0);
    };
}

fn void the_watcher_asks_for_a_warm_reload_for_a_gem_that_needs_one() @test
{
    @with_gems({ WARM }; app::Application* app, Machine* machine)
    {
        watch_at(app, { 0 });
        machine.library(WARM_FILE).stamp = 2;

        watch_at(app, { 250, 500 });

        test::eq(app.state, app::State.RELOADING);
    };
}

fn void a_gem_that_reloads_can_unload_a_different_gem() @test
{
    @with_gems({ UNLOADER, WARM }; app::Application* app, Machine* machine)
    {
        watch_at(app, { 0 });
        machine.library(UNLOADER_FILE).stamp = 2;

        watch_at(app, { 250, 500 });

        test::eq(machine.heard.count("warm: unloaded"), 1);
        test::eq(app.gems.loaded.len(), 1);
    };
}

fn void the_app_watches_its_gems_every_frame() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        machine.running = true;
        support::frame_at(app, machine, 1);
        machine.library(HOT_FILE).stamp = 2;

        support::frame_at(app, machine, 300);
        support::frame_at(app, machine, 600);

        test::eq(machine.heard.count("hot: loaded, load 2"), 1);
    };
}

fn void a_disabled_watcher_reloads_nothing() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        app.gems.watcher.enabled = false;
        watch_at(app, { 0 });
        machine.library(HOT_FILE).stamp = 2;

        watch_at(app, { 250, 500, 750 });

        test::eq(machine.heard.count("hot: unloaded"), 0);
    };
}

fn void a_change_before_the_first_poll_is_a_change() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        machine.library(HOT_FILE).stamp = 2;

        watch_at(app, { 0, 250 });

        test::eq(machine.heard.count("hot: loaded, load 2"), 1);
    };
}

fn void a_change_while_the_gem_opens_is_a_change() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        watch_at(app, { 0 });
        app.files.api.copy_file = &copy_during_a_build;
        loaded(app, "hot").reload();

        watch_at(app, { 250, 500 });

        test::eq(machine.heard.count("hot: loaded, load 3"), 1);
    };
}

fn void a_new_platform_clock_is_not_a_change() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        watch_at(app, { 0 });
        app.files.api.modified_time = &another_clock; // As a platform gem coming up would.

        watch_at(app, { 250, 500, 750 });

        test::eq(machine.heard.count("hot: unloaded"), 0);
    };
}

// --- Methods and internal helpers ---

<*
 A copy during which a build writes the file again.

 @param [&in] files
*>
fn bool copy_during_a_build(platform::Files* files, String from, String to)
{
    ((Machine*)files.backend).library(HOT_FILE).stamp++;
    return true;
}

<*
 Gives a stamp that the first function does not give.

 @param [&in] files
*>
fn chrono::Nanos another_clock(platform::Files* files, String path) => 99;
