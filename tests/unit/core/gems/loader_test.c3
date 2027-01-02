<* Loading, unloading and reloading gems. *>
module magic::tests::gems;
import magic;

// --- Public API ---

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

        test::eq(machine.calls.count("hot: applied"), 1);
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
        test::eq(app.gems.gems.len(), 0);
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
        test::eq(app.gems.gems.len(), 0);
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

        gems::Gem*? gem = app.gems.try_load(app, "Gems/" +++ HOT_FILE);

        test::eq(@ok(gem), true);
    };
}

fn void a_missing_file_does_not_load() @test
{
    @with_gems({ WARM }; app::Application* app, Machine* machine)
    {
        gems::Gem*? gem = app.gems.try_load(app, "Gems/missing" +++ platform::LIBRARY_EXT);

        test::eq(@ok(gem), false);
    };
}

fn void a_missing_file_is_logged_with_its_cause() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        machine.library(HOT_FILE).stamp = 0;

        (void)app.gems.try_load(app, "Gems/" +++ HOT_FILE);

        test::eq(machine.heard.count("did not open: platform::LIBRARY_NOT_OPENED"), 1);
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

fn void a_gem_that_only_unloads_keeps_its_state() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "hot");

        gem.unload();
        gem.load();

        test::eq(machine.heard.count("hot: loaded, load 2"), 1);
    };
}

fn void a_gem_that_loads_again_puts_its_functions_back() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "hot");

        gem.unload();
        gem.load();

        test::eq((void*)app.window.api.apply, (void*)&hot_apply);
    };
}

fn void a_gem_that_never_loaded_frees_no_state() @test
{
    // The gem requires itself, so it opens and does not load.
    @with_gems({ { .file = HOT_FILE, .describe = &describe_waiting } }; app::Application* app, Machine* machine)
    {
        test::eq(machine.heard.count("hot: freed"), 0);
        test::eq(machine.calls.count("close_library hot"), 1);
    };
}

fn void closing_the_app_unloads_a_gem_before_the_gem_that_it_requires() @test
{
    support::@with_machine({ DEPENDENT, HOT }; Machine* machine)
    {
        app::Application app;
        app.open(support::NO_OPTIONS, machine.config());

        app.close();

        String last;
        foreach (line : machine.heard.messages)
        {
            if (line.contains("Unloading gem")) last = line;
        }
        test::eq(last.contains("'hot'"), true);
    };
}

fn void unloading_a_gem_closes_its_library() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "hot");

        app.gems.unload(gem);
        app.gems.update(app);

        test::eq(machine.calls.count("close_library hot"), 1);
    };
}

fn void the_library_of_an_unloaded_gem_stays_open_until_the_end_of_the_frame() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        app.gems.unload(loaded(app, "hot"));

        // The code that unloads the gem can be a command of the same gem.
        test::eq(machine.calls.count("close_library hot"), 0);
    };
}

fn void the_old_library_of_a_hot_reload_stays_open_until_the_end_of_the_frame() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        (void)loaded(app, "hot").try_reload();
        test::eq(machine.calls.count("close_library hot"), 0);

        app.gems.update(app);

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

fn void a_gem_that_unloads_reports_what_it_did_not_free() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "hot");
        // One tag is adrift but the total balances, because a total that does not balance stops the test.
        gem.memory.usage.tagged[memory::Tag.TEXTURE.ordinal].allocated += 7;

        app.gems.unload(gem);

        test::eq(machine.heard.count("TEXTURE: 7 bytes allocated"), 1);
    };
}

fn void the_memory_of_a_gem_stays_across_a_hot_reload() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "hot");
        void* block = alloc::malloc(gem.memory.allocator(TEXTURE), 8);
        defer alloc::free(gem.memory.allocator(TEXTURE), block);

        (void)gem.try_reload();

        test::eq(gem.memory.usage_for(TEXTURE).live(), 8);
    };
}

fn void the_memory_of_a_gem_comes_from_the_app() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "hot");
        sz before = app.memory.usage.total.live();

        void* block = alloc::malloc(gem.memory.allocator(TEXTURE), 8);
        defer alloc::free(gem.memory.allocator(TEXTURE), block);

        test::eq(app.memory.usage.total.live() > before, true);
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
        gems::ReloadKind? kind = loaded(app, "hot").try_reload();

        test::eq(kind!!, gems::ReloadKind.HOT);
    };
}

fn void a_hot_reload_keeps_the_app_running() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        (void)loaded(app, "hot").try_reload();

        test::eq(app.state, app::State.RUNNING);
    };
}

fn void a_hot_reload_unloads_the_old_library() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        (void)loaded(app, "hot").try_reload();

        test::eq(machine.heard.count("hot: unloaded"), 1);
    };
}

fn void a_hot_reload_loads_the_new_library() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        (void)loaded(app, "hot").try_reload();

        test::eq(machine.heard.count("hot: loaded"), 2);
    };
}

fn void a_hot_reload_opens_the_library_again() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        (void)loaded(app, "hot").try_reload();

        test::eq(machine.calls.count("try_open_library hot"), 2);
    };
}

fn void a_hot_reload_opens_a_copy() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "hot");

        (void)gem.try_reload();

        test::eq(gem.loaded_from.len > 0, true);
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
        (void)loaded(app, "hot").try_reload();

        test::eq(machine.heard.count("hot: loaded, load 2"), 1);
    };
}

fn void a_hot_reload_keeps_what_the_gem_implements() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        (void)loaded(app, "hot").try_reload();

        test::eq((void*)app.window.api.apply, (void*)&hot_apply);
    };
}

fn void a_hot_reload_stops_the_listeners_of_the_old_library() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        (void)loaded(app, "hot").try_reload();

        app.events.fire(null, (events::WindowResize){});

        test::eq(machine.heard.count("hot: heard a resize"), 1);
    };
}

fn void a_hot_reload_that_fails_leaves_the_old_library_loaded() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        machine.library(HOT_FILE).stamp = 0;

        (void)loaded(app, "hot").try_reload();
        app.gems.update(app);

        test::eq(machine.heard.count("hot: unloaded"), 0);
        test::eq(machine.calls.count("close_library hot"), 0);
    };
}

fn void a_hot_reload_that_fails_is_logged_with_its_cause() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        machine.library(HOT_FILE).stamp = 0;

        (void)loaded(app, "hot").try_reload();

        test::eq(machine.heard.count("did not reload, so the old one stays: platform::LIBRARY_NOT_OPENED"), 1);
    };
}

fn void a_hot_reload_works_after_one_that_failed() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "hot");
        machine.library(HOT_FILE).stamp = 0;
        (void)gem.try_reload();
        machine.library(HOT_FILE).stamp = 2;

        (void)gem.try_reload();

        test::eq(machine.heard.count("hot: loaded, load 2"), 1);
    };
}

fn void each_copy_of_a_library_is_deleted() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "hot");
        (void)gem.try_reload();
        machine.library(HOT_FILE).stamp = 0;
        (void)gem.try_reload();

        app.gems.unload(gem);
        app.gems.update(app);

        test::eq(machine.calls.count("delete_file"), machine.calls.count("copy_file"));
    };
}

fn void a_hot_reload_does_not_free_the_state() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        (void)loaded(app, "hot").try_reload();

        test::eq(machine.heard.count("hot: freed"), 0);
    };
}

fn void unloading_a_gem_frees_its_state() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "hot");
        (void)gem.try_reload();

        app.gems.unload(gem);

        test::eq(machine.heard.count("hot: freed after load 2"), 1);
    };
}

fn void a_state_of_a_new_size_asks_for_a_warm_reload() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        machine.library(HOT_FILE).describe = &describe_grown_hot;

        gems::ReloadKind? kind = loaded(app, "hot").try_reload();

        test::eq(kind!!, gems::ReloadKind.WARM);
        test::eq(app.state, app::State.RELOADING);
    };
}

fn void a_gem_that_cannot_hot_reload_asks_for_a_warm_reload() @test
{
    @with_gems({ WARM }; app::Application* app, Machine* machine)
    {
        gems::ReloadKind? kind = loaded(app, "warm").try_reload();

        test::eq(kind!!, gems::ReloadKind.WARM);
    };
}

fn void a_gem_that_cannot_hot_reload_leaves_the_app_reloading() @test
{
    @with_gems({ WARM }; app::Application* app, Machine* machine)
    {
        (void)loaded(app, "warm").try_reload();

        test::eq(app.state, app::State.RELOADING);
    };
}

fn void a_gem_another_requires_asks_for_a_warm_reload() @test
{
    @with_gems({ HOT, DEPENDENT }; app::Application* app, Machine* machine)
    {
        gems::ReloadKind? kind = loaded(app, "hot").try_reload();

        test::eq(kind!!, gems::ReloadKind.WARM);
    };
}

fn void a_reload_while_a_warm_reload_is_due_waits_for_it() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        app.request_warm_reload("the test asked for one");

        (void)loaded(app, "hot").try_reload();

        test::eq(machine.heard.count("hot: unloaded"), 0);
    };
}

fn void asking_for_a_warm_reload_leaves_the_gems_until_the_frame_ends() @test
{
    @with_gems({ WARM }; app::Application* app, Machine* machine)
    {
        (void)loaded(app, "warm").try_reload();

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
        (void)app.try_update();

        test::eq(machine.heard.count("commander: shout hey"), 1);
    };
}

fn void the_option_of_a_gem_is_not_warned_about() @test
{
    support::@with_app({ "app", "--shout", "hey" }, { COMMANDER }; app::Application* app, Machine* machine)
    {
        (void)app.try_update();

        test::eq(machine.heard.count("unknown option"), 0);
    };
}

fn void unloading_a_gem_removes_its_command() @test
{
    @with_gems({ COMMANDER }; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "commander");

        app.gems.unload(gem);

        test::@error(app.commands.registry.try_find("shout"), NOT_FOUND);
    };
}

fn void a_gem_hears_each_event_that_it_listens_to() @test
{
    @with_gems({ HEARER }; app::Application* app, Machine* machine)
    {
        app.events.fire(null, (events::WindowResize){});

        String line = string::tformat("hearer: heard %x", (ulong)type_id(events::WindowResize));
        test::eq(machine.calls.count(line), 1);
    };
}

fn void each_gem_with_the_hook_gets_the_update() @test
{
    FakeLibrary second = POLLER;
    second.file = "second" +++ platform::LIBRARY_EXT;
    @with_gems({ POLLER, HOT, second }; app::Application* app, Machine* machine)
    {
        app.gems.update_gems();

        test::eq(machine.calls.count("poller: updated"), 2);
    };
}

fn void an_unloaded_gem_gets_no_update() @test
{
    @with_gems({ POLLER }; app::Application* app, Machine* machine)
    {
        app.gems.unload(loaded(app, "poller"));

        app.gems.update_gems();

        test::eq(machine.calls.count("poller: updated"), 0);
    };
}

fn void the_log_sink_of_a_gem_gets_each_line() @test
{
    @with_gems({ HEARER }; app::Application* app, Machine* machine)
    {
        app.log.info("a line");

        test::eq(machine.calls.count("hearer: logged a line"), 1);
    };
}

fn void unloading_a_gem_stops_its_listener_of_one_type() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        app.gems.unload(loaded(app, "hot"));

        app.events.fire(null, (events::WindowResize){});

        test::eq(machine.heard.count("hot: heard a resize"), 0);
    };
}

fn void a_hook_can_unload_a_gem_that_listens_to_a_different_event() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        app.events.register(app, &unload_hot);
        app.events.register(app, &note_open);

        app.events.fire(null, (events::WindowOpened){});

        test::eq(machine.heard.count("heard the window"), 1);
    };
}

fn void unloading_a_gem_stops_its_listener_of_each_event() @test
{
    @with_gems({ HEARER }; app::Application* app, Machine* machine)
    {
        app.gems.unload(loaded(app, "hearer"));

        app.events.fire(null, (events::WindowResize){});

        test::eq(machine.calls.count("hearer: heard"), 0);
    };
}

fn void a_gem_hears_each_change_of_a_folder_that_it_watches() @test
{
    support::@with_app(libraries: { HEARER }, files: { { "a.txt", "" } }; app::Application* app, Machine* machine)
    {
        machine.file_stamps[0] = 2;

        watch_at(app, { 0, 1, 250, 251 });

        test::eq(machine.calls.count("hearer: changed Assets/a.txt"), 1);
    };
}

fn void unloading_a_gem_stops_its_watch() @test
{
    support::@with_app(libraries: { HEARER }, files: { { "a.txt", "" } }; app::Application* app, Machine* machine)
    {
        machine.file_stamps[0] = 2;

        app.gems.unload(loaded(app, "hearer"));
        watch_at(app, { 0, 1, 250, 251 });

        test::eq(machine.calls.count("hearer: changed"), 0);
    };
}

fn void unloading_a_gem_removes_its_log_sink() @test
{
    @with_gems({ HEARER }; app::Application* app, Machine* machine)
    {
        app.gems.unload(loaded(app, "hearer"));

        app.log.info("a line");

        test::eq(machine.calls.count("hearer: logged a line"), 0);
    };
}

fn void a_hot_reload_adds_a_log_sink_one_time() @test
{
    @with_gems({ HEARER }; app::Application* app, Machine* machine)
    {
        (void)loaded(app, "hearer").try_reload();

        app.log.info("a line");

        test::eq(machine.calls.count("hearer: logged a line"), 1);
    };
}

fn void a_hot_reload_registers_a_command_again() @test
{
    @with_gems({ COMMANDER }; app::Application* app, Machine* machine)
    {
        (void)loaded(app, "commander").try_reload();

        test::eq(@ok(app.commands.registry.try_find("shout")), true);
        test::eq(machine.heard.count("is not registered"), 0);
    };
}

fn void unloading_a_gem_keeps_what_others_registered() @test
{
    @with_gems({ HEARER, COMMANDER }; app::Application* app, Machine* machine)
    {
        app.commands.registry.register({ .name = "whisper", .action = &shout }, &app.log);

        app.gems.unload(loaded(app, "hearer"));
        app.gems.unload(loaded(app, "commander"));
        app.events.fire(null, (events::WindowResize){});
        app.log.info("a line");

        test::eq(@ok(app.commands.registry.try_find("whisper")), true);
        test::eq(machine.events, (usz)1);
        test::eq(machine.heard.count("a line"), 1);
    };
}

fn void unloading_a_gem_keeps_a_command_that_took_its_name() @test
{
    @with_gems({ COMMANDER }; app::Application* app, Machine* machine)
    {
        app.commands.registry.unregister("shout");
        app.commands.registry.register({ .name = "shout", .action = &whisper }, &app.log);

        app.gems.unload(loaded(app, "commander"));

        test::eq(@ok(app.commands.registry.try_find("shout")), true);
    };
}

fn void a_gem_is_told_that_its_command_is_refused() @test
{
    @with_gems({ COMMANDER }; app::Application* app, Machine* machine)
    {
        bool registered = loaded(app, "commander").register((cli::Command){ .name = "shout", .action = &whisper });

        test::eq(registered, false);
        test::eq(loaded(app, "commander").register((cli::Command){ .name = "murmur", .action = &whisper }), true);
    };
}

fn void a_reload_of_a_gem_does_not_run_its_option_again() @test
{
    support::@with_app({ "app", "--shout", "hey" }, { COMMANDER }; app::Application* app, Machine* machine)
    {
        machine.running = true;
        (void)app.try_update();

        (void)loaded(app, "commander").try_reload();
        (void)app.try_update();

        test::eq(machine.heard.count("commander: shout hey"), 1);
    };
}

fn void an_unchanged_gem_does_not_reload() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        watch_at(app, { 0, 250, 500, 750, 1000 });

        test::eq(machine.heard.count("hot: unloaded"), 0);
    };
}

fn void a_gem_whose_file_is_gone_stays_until_there_is_a_new_one() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        machine.library(HOT_FILE).stamp = 0;
        watch_at(app, { 0, 250, 500 });
        test::eq(machine.heard.count("hot: unloaded"), 0);
        test::eq(machine.heard.problems, 0);
        machine.library(HOT_FILE).stamp = 2;

        watch_at(app, { 750, 1000 });

        test::eq(machine.heard.count("hot: loaded, load 2"), 1);
    };
}

fn void a_changed_gem_reloads_once_it_settles() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        watch_at(app, { 0 });
        machine.library(HOT_FILE).stamp = 2;

        watch_at(app, { 250, 500 });

        test::eq(machine.heard.count("hot: loaded, load 2"), 1);
    };
}

fn void a_changed_gem_that_needs_a_warm_reload_asks_for_it() @test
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
        test::eq(app.gems.gems.len(), 1);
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
        (void)loaded(app, "hot").try_reload();

        watch_at(app, { 250, 500 });

        test::eq(machine.heard.count("hot: loaded, load 3"), 1);
    };
}

fn void the_log_names_each_gem_that_loads_and_reloads() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        test::eq(machine.heard.count("Loaded gem 'hot' 1.0 by The tests."), 1);

        (void)loaded(app, "hot").try_reload();

        test::eq(machine.heard.count("Hot reloaded gem 'hot' 1.0 by The tests."), 1);
    };
}

fn void a_library_that_is_not_a_gem_is_an_error_with_the_cause() @test
{
    const FakeLibrary SILENT = { .file = "silent" +++ platform::LIBRARY_EXT, .describe = &describe_nothing };
    @with_gems({ NOT_A_GEM, SILENT }; app::Application* app, Machine* machine)
    {
        test::eq(machine.heard.count("' is not a gem: no "), 1);
        test::eq(machine.heard.count(" described nothing."), 1);
        test::eq(app.gems.gems.len(), 0);
    };
}

fn void the_log_says_why_a_gem_needs_a_warm_reload() @test
{
    @with_gems({ HOT, DEPENDENT }; app::Application* app, Machine* machine)
    {
        (void)loaded(app, "hot").try_reload();

        test::eq(machine.heard.count("Warm reload requested: gem 'hot' is required by 'dependent'."), 1);
    };
}

fn void a_gem_that_takes_a_function_of_a_different_gem_is_warned_about() @test
{
    @with_gems({ HOT }; app::Application* app, Machine* machine)
    {
        (void)loaded(app, "hot").try_reload();
        test::eq(machine.heard.count("is taking over"), 0);
        machine.libraries[1] = { .file = "taker" +++ platform::LIBRARY_EXT, .describe = &describe_taker, .stamp = 1 };

        (void)app.gems.try_load(app, "Gems/taker" +++ platform::LIBRARY_EXT);

        test::eq(machine.heard.count("Gem 'taker' is taking over 'magic::platform::WindowApi.apply'"), 1);
    };
}

fn void a_changed_file_reloads_only_its_gem() @test
{
    @with_gems({ HOT, UNLOADER }; app::Application* app, Machine* machine)
    {
        machine.library(UNLOADER_FILE).stamp = 2;

        watch_at(app, { 0, 250, 500 });

        test::eq(machine.heard.count("Gem file 'Gems/unloader"), 1);
        test::eq(machine.heard.count("Hot reloaded gem 'unloader'"), 1);
        test::eq(machine.heard.count("Hot reloaded gem 'hot'"), 0);
    };
}

fn void the_log_names_only_the_requirement_that_is_missing() @test
{
    const FakeLibrary GREEDY = { .file = "greedy" +++ platform::LIBRARY_EXT, .describe = &describe_greedy };
    @with_gems({ GREEDY, HOT }; app::Application* app, Machine* machine)
    {
        test::eq(machine.heard.count("Gem 'greedy' is not loaded: it requires 'none', which no gem in the folder"), 1);
        test::eq(machine.heard.count("Gem 'greedy' is not loaded"), 1);
    };
}

fn void the_log_says_that_a_gem_waits_for_itself() @test
{
    const FakeLibrary WAITING = { .file = "waiting" +++ platform::LIBRARY_EXT, .describe = &describe_waiting };
    @with_gems({ WAITING }; app::Application* app, Machine* machine)
    {
        test::eq(machine.heard.count("requires 'waiting', which is itself waiting on a dependency cycle."), 1);
    };
}

// --- Private API ---

<*
 A copy during which a build writes the file again.

 @param [&in] files
*>
fn bool copy_during_a_build(platform::FileSystem* files, String from, String to)
{
    ((Machine*)files.backend).library(HOT_FILE).stamp++;
    return true;
}

<* @param [&out] out *>
fn uint describe_nothing(void* out, uint abi)
{
    *(gems::Description*)out = {};
    return abi;
}

<* @param [&inout] window *>
fn bool taker_apply(platform::Window* window) => true;

<* @param [&out] out *>
fn uint describe_taker(void* out, uint abi)
{
    return gems::describe(
        out,
        abi,
        "taker",
        "1.0",
        "Takes a function of the gem hot",
        "The tests",
        implements: gems::@implements((platform::WindowApi){ .apply = &taker_apply })
    );
}

<* @param [&out] out *>
fn uint describe_greedy(void* out, uint abi)
{
    return gems::describe(out, abi, "greedy", "1.0", "Requires two gems", "The tests", requires: { "hot", "none" });
}

<*
 @param [&inout] app
 @param [in] sender
 @param [&in] evt
*>
fn bool unload_hot(app::Application* app, void* sender, events::WindowOpened* evt)
{
    app.gems.unload(app.gems.find("hot"));
    return false;
}

<*
 @param [&inout] app
 @param [in] sender
 @param [&in] evt
*>
fn bool note_open(app::Application* app, void* sender, events::WindowOpened* evt)
{
    app.log.info("heard the window");
    return false;
}
