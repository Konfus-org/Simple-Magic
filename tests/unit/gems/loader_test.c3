<* Loading, unloading and reloading gems. *>
module magic::tests::gems;
import magic;

fn void every_gem_in_the_gem_folder_is_loaded() @test
{
    @with_gems({ HOT, WARM }; app::Application* app, Machine* machine)
    {
        test::ne(app.gems.find("hot"), null);
        test::ne(app.gems.find("warm"), null);
    };
}

fn void loading_a_gem_runs_its_on_load() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        test::eq(machine.heard.count("hot: loaded"), 1);
    };
}

fn void a_loaded_gem_implements_the_api_functions_it_names() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        app.window.apply();

        test::eq(machine.heard.count("hot: applied"), 1);
    };
}

fn void a_file_that_is_no_shared_library_is_left_alone() @test
{
    @with_gems({ NOT_A_LIBRARY }; app::Application* app, Machine* machine)
    {
        test::eq(app.gems.find("warm"), null);
    };
}

fn void a_library_with_no_entry_point_is_not_loaded() @test
{
    @with_gems({ NOT_A_GEM }; app::Application* app, Machine* machine)
    {
        test::eq(app.gems.loaded.len(), 0);
    };
}

fn void a_library_with_no_entry_point_is_closed_again() @test
{
    @with_gems({ NOT_A_GEM }; app::Application* app, Machine* machine)
    {
        test::eq(machine.calls.count("close_library not_a_gem"), 1);
    };
}

fn void a_gem_built_against_another_abi_is_not_loaded() @test
{
    @with_gems({ ANOTHER_ABI }; app::Application* app, Machine* machine)
    {
        test::eq(app.gems.loaded.len(), 0);
    };
}

fn void a_gem_built_against_another_abi_is_named_in_the_log() @test
{
    @with_gems({ ANOTHER_ABI }; app::Application* app, Machine* machine)
    {
        test::eq(machine.heard.count("was built against gem ABI"), 1);
    };
}

fn void a_gem_folder_that_does_not_open_is_warned_about() @test
{
    support::@with_machine({ HOT }; Machine* machine)
    {
        machine.refuses = true;
        app::Application app;

        app.open(support::NO_OPTIONS, machine.config());
        defer app.close();

        test::eq(machine.heard.count("No gems found in 'Gems'"), 1);
    };
}

fn void a_gem_is_stood_up_after_the_gem_it_requires() @test
{
    @with_gems({ DEPENDENT, HOT }; app::Application* app, Machine* machine)
    {
        test::eq(machine.heard.count("dependent: loaded, hot is up"), 1);
    };
}

fn void a_gem_whose_requirement_is_missing_is_not_loaded() @test
{
    @with_gems({ DEPENDENT }; app::Application* app, Machine* machine)
    {
        test::eq(app.gems.find("dependent"), null);
    };
}

fn void a_gem_whose_requirement_is_missing_is_told_what_it_lacks() @test
{
    @with_gems({ DEPENDENT }; app::Application* app, Machine* machine)
    {
        test::eq(machine.heard.count("it requires 'hot', which no gem in the folder provides"), 1);
    };
}

fn void a_gem_loads_by_its_path() @test
{
    @with_gems({ WARM }; app::Application* app, Machine* machine)
    {
        machine.libraries[1] = HOT;
        machine.libraries[1].stamp = 1;

        gems::Gem*? gem = app.gems.load("Gems/" +++ HOT_FILE);

        test::eq(@ok(gem), true);
    };
}

fn void a_missing_file_does_not_load() @test
{
    @with_gems({ WARM }; app::Application* app, Machine* machine)
    {
        gems::Gem*? gem = app.gems.load("Gems/missing" +++ platform::LIBRARY_EXT);

        test::eq(@ok(gem), false);
    };
}

fn void a_gem_that_is_not_loaded_is_not_found() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        test::eq(app.gems.find("warm"), null);
    };
}

fn void unloading_a_gem_runs_its_on_unload() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "hot");

        app.gems.unload(gem);

        test::eq(machine.heard.count("hot: unloaded"), 1);
    };
}

fn void an_unloaded_gem_is_no_longer_found() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "hot");

        app.gems.unload(gem);

        test::eq(app.gems.find("hot"), null);
    };
}

fn void unloading_a_gem_closes_its_library() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "hot");

        app.gems.unload(gem);

        test::eq(machine.calls.count("close_library hot"), 1);
    };
}

fn void unloading_a_gem_puts_what_it_implemented_back() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "hot");

        app.gems.unload(gem);

        test::eq((void*)app.window.api.apply, (void*)support::WINDOW.apply);
    };
}

fn void closing_the_app_unloads_its_gems() @test
{
    support::@with_machine({ HOT }; Machine* machine)
    {
        app::Application app;
        app.open(support::NO_OPTIONS, machine.config());

        app.close();

        test::eq(machine.calls.count("close_library hot"), 1);
    };
}

fn void a_gem_hot_reloads_unless_it_says_otherwise() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        gems::ReloadKind kind = loaded(app, "hot").reload();

        test::eq(kind, gems::ReloadKind.HOT);
    };
}

fn void a_hot_reload_keeps_the_app_running() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        loaded(app, "hot").reload();

        test::eq(app.state, app::State.RUNNING);
    };
}

fn void a_hot_reload_unloads_the_old_library() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        loaded(app, "hot").reload();

        test::eq(machine.heard.count("hot: unloaded"), 1);
    };
}

fn void a_hot_reload_loads_the_new_library() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        loaded(app, "hot").reload();

        test::eq(machine.heard.count("hot: loaded"), 2);
    };
}

fn void a_hot_reload_opens_the_library_again() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        loaded(app, "hot").reload();

        test::eq(machine.calls.count("open_library hot"), 2);
    };
}

fn void a_gems_hooks_share_its_state() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        app.gems.unload(loaded(app, "hot"));

        test::eq(machine.heard.count("hot: unloaded after load 1"), 1);
    };
}

fn void a_hot_reload_hands_the_new_library_the_state_the_old_one_left() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        loaded(app, "hot").reload();

        test::eq(machine.heard.count("hot: loaded, load 2"), 1);
    };
}

fn void a_hot_reload_keeps_what_the_gem_implements() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        loaded(app, "hot").reload();

        test::eq((void*)app.window.api.apply, (void*)&hot_apply);
    };
}

fn void a_hot_reload_drops_what_the_old_library_left_registered() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        loaded(app, "hot").reload();

        app.events.fire(null, { .code = WINDOW_RESIZED });

        test::eq(machine.heard.count("hot: heard WINDOW_RESIZED"), 1);
    };
}

fn void a_hot_reload_names_a_gem_that_left_callbacks_registered() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        loaded(app, "hot").reload();

        test::eq(machine.heard.count("Gem 'hot' left 1 callback(s) registered"), 1);
    };
}

fn void a_gem_whose_file_is_gone_is_unloaded_by_a_hot_reload() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        machine.library(HOT_FILE).stamp = 0;

        loaded(app, "hot").reload();

        test::eq(machine.heard.count("did not reload and is now unloaded"), 1);
    };
}

fn void a_gem_that_cannot_hot_reload_asks_for_a_warm_reload() @test
{
    @with_gems({ WARM }; app::Application* app, Machine* machine)
    {
        gems::ReloadKind kind = loaded(app, "warm").reload();

        test::eq(kind, gems::ReloadKind.WARM);
    };
}

fn void a_gem_that_cannot_hot_reload_leaves_the_app_reloading() @test
{
    @with_gems({ WARM }; app::Application* app, Machine* machine)
    {
        loaded(app, "warm").reload();

        test::eq(app.state, app::State.RELOADING);
    };
}

fn void a_gem_another_requires_asks_for_a_warm_reload() @test
{
    @with_gems({ HOT, DEPENDENT }; app::Application* app, Machine* machine)
    {
        gems::ReloadKind kind = loaded(app, "hot").reload();

        test::eq(kind, gems::ReloadKind.WARM);
    };
}

fn void a_reload_while_a_warm_reload_is_due_waits_for_it() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        app.request_warm_reload("the test asked for one");

        loaded(app, "hot").reload();

        test::eq(machine.heard.count("hot: unloaded"), 0);
    };
}

fn void asking_for_a_warm_reload_leaves_the_gems_until_the_frame_ends() @test
{
    @with_gems({ WARM }; app::Application* app, Machine* machine)
    {
        loaded(app, "warm").reload();

        test::eq(machine.heard.count("warm: unloaded"), 0);
    };
}

fn void a_warm_reload_unloads_every_gem() @test
{
    @with_gems({ HOT, WARM }; app::Application* app, Machine* machine)
    {
        app.warm_reload();

        test::eq(machine.heard.count("warm: unloaded"), 1);
        test::eq(machine.heard.count("hot: unloaded"), 1);
    };
}

fn void a_warm_reload_loads_every_gem_fresh_with_no_state_kept() @test
{
    @with_gems({ HOT, WARM }; app::Application* app, Machine* machine)
    {
        app.warm_reload();

        test::eq(machine.heard.count("hot: loaded, load 1"), 2);
    };
}

fn void the_option_of_a_gem_runs_its_command_in_the_first_frame() @test
{
    support::@with_app({ "app", "--shout", "hey" }, { COMMANDER }; app::Application* app, Machine* machine)
    {
        (void)app.update();

        test::eq(machine.heard.count("commander: shout hey"), 1);
    };
}

fn void the_option_of_a_gem_is_not_warned_about() @test
{
    support::@with_app({ "app", "--shout", "hey" }, { COMMANDER }; app::Application* app, Machine* machine)
    {
        (void)app.update();

        test::eq(machine.heard.count("unknown option"), 0);
    };
}

fn void unloading_a_gem_drops_the_command_that_it_left_registered() @test
{
    @with_gems({ COMMANDER }; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "commander");

        app.gems.unload(gem);

        test::@error(app.commands.registry.find("shout"), NOT_FOUND);
    };
}

fn void a_reload_of_a_gem_does_not_run_its_option_again() @test
{
    support::@with_app({ "app", "--shout", "hey" }, { COMMANDER }; app::Application* app, Machine* machine)
    {
        machine.running = true;
        (void)app.update();

        loaded(app, "commander").reload();
        (void)app.update();

        test::eq(machine.heard.count("commander: shout hey"), 1);
    };
}
