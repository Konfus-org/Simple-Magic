<* Tests of the command registry: registration and a search by name. *>
module magic::tests::cli;
import magic;

// --- Types ---

<* A context that keeps what its command got. *>
struct Recorder
{
    String first; // The first argument of the last run, which is in `text`.
    int runs;
    int arg_count; // Of the last run.
    char[32] text; // The queue of the commands frees the arguments after the run, so the Recorder keeps a copy.
}

// --- Public API ---

fn void a_registered_command_is_found_by_its_short_name() @test
{
    @with_registry(; cli::Registry* registry, debug::Log* log, Heard* heard)
    {
        registry.register({ .name = "greet", .short_name = "g", .action = &ignore }, log);

        bool found = @ok(registry.try_find("g"));

        test::eq(found, true);
    };
}

fn void a_registered_command_is_found_by_its_name() @test
{
    @with_registry(; cli::Registry* registry, debug::Log* log, Heard* heard)
    {
        registry.register({ .name = "greet", .description = "Says hello", .action = &ignore }, log);

        cli::Command*? found = registry.try_find("greet");

        test::eq(found.description ?? "", "Says hello");
    };
}

fn void a_command_that_is_not_registered_is_not_found() @test
{
    @with_registry(; cli::Registry* registry, debug::Log* log, Heard* heard)
    {
        registry.register({ .name = "leave", .action = &ignore }, log);

        cli::Command*? found = registry.try_find("greet");

        test::@error(found, NOT_FOUND);
    };
}

fn void a_command_with_a_name_that_is_taken_is_refused() @test
{
    @with_registry(; cli::Registry* registry, debug::Log* log, Heard* heard)
    {
        registry.register({ .name = "greet", .action = &ignore }, log);

        bool registered = registry.register({ .name = "greet", .action = &ignore }, log);

        test::eq(registered, false);
    };
}

fn void a_command_with_a_short_name_that_is_taken_is_refused() @test
{
    @with_registry(; cli::Registry* registry, debug::Log* log, Heard* heard)
    {
        registry.register({ .name = "greet", .short_name = "g", .action = &ignore }, log);

        bool registered = registry.register({ .name = "grow", .short_name = "g", .action = &ignore }, log);

        test::eq(registered, false);
    };
}

fn void a_refused_command_is_warned_about() @test
{
    @with_registry(; cli::Registry* registry, debug::Log* log, Heard* heard)
    {
        registry.register({ .name = "greet", .action = &ignore }, log);

        registry.register({ .name = "greet", .action = &ignore }, log);

        test::eq(heard.count("Command 'greet' is not registered"), 1);
    };
}

fn void a_refused_command_does_not_replace_the_first_one() @test
{
    @with_registry(; cli::Registry* registry, debug::Log* log, Heard* heard)
    {
        Recorder first;
        Recorder second;
        registry.register((cli::Command){ .name = "greet" }.bind(&first, &record), log);
        registry.register((cli::Command){ .name = "greet" }.bind(&second, &record), log);

        cli::Command*? found = registry.try_find("greet");

        test::eq(found.owner ?? null, (void*)&first);
    };
}

fn void a_bound_action_takes_the_place_of_the_action() @test
{
    Recorder recorder;

    cli::Command command = (cli::Command){ .name = "greet", .action = &ignore }.bind(&recorder, &record);

    test::eq((void*)command.action, null);
    test::ne((void*)command.bound_action, null);
}

fn void an_unregistered_command_is_not_found() @test
{
    @with_registry(; cli::Registry* registry, debug::Log* log, Heard* heard)
    {
        registry.register({ .name = "greet", .action = &ignore }, log);

        registry.unregister("greet");
        bool found = @ok(registry.try_find("greet"));

        test::eq(found, false);
    };
}

fn void unregister_leaves_the_other_commands() @test
{
    @with_registry(; cli::Registry* registry, debug::Log* log, Heard* heard)
    {
        registry.register({ .name = "greet", .action = &ignore }, log);
        registry.register({ .name = "grow", .action = &ignore }, log);

        registry.unregister("grow");
        bool found = @ok(registry.try_find("greet"));

        test::eq(found, true);
    };
}

// --- Private API ---

<*
 An action for a command that does not run.

 @param [&inout] app
 @param [in] args
*>
fn void ignore(app::Application* app, String[] args) {}

<*
 @param [&inout] r
 @param [&inout] app
 @param [in] args
*>
fn void record(Recorder* r, app::Application* app, String[] args)
{
    r.runs++;
    r.arg_count = (int)args.len;
    r.first = "";
    if (!args.len) return;
    sz len = min(args[0].len, r.text.len);
    r.text[:len] = args[0][:len];
    r.first = (String)r.text[:len];
}

macro @with_registry(; @body(cli::Registry* registry, debug::Log* log, Heard* heard))
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        cli::Registry registry;
        registry.init(mem);
        defer registry.free();
        @body(&registry, log, heard);
    };
}
