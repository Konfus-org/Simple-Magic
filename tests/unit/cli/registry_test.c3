<* Tests of the command registry: registration and a search by name. *>
module magic::tests::cli;
import magic;

// --- Types ---

<* A context that keeps what its command got. *>
struct Recorder
{
    int runs;
    int arg_count; // Of the last run.
    String first; // The first argument of the last run, which is in `text`.
    char[32] text; // The queue of the commands frees the arguments after the run, so the Recorder keeps a copy.
}

// --- Tests ---

fn void a_registered_command_is_found_by_its_short_name() @test
{
    @with_registry(; cli::Registry* registry, debug::Log* log, Heard* heard)
    {
        registry.register({ .name = "greet", .short_name = "g", .action = &record }, log);

        bool found = @ok(registry.try_find("g"));

        test::eq(found, true);
    };
}

fn void a_registered_command_is_found_by_its_name() @test
{
    @with_registry(; cli::Registry* registry, debug::Log* log, Heard* heard)
    {
        registry.register({ .name = "greet", .desc = "Says hello", .action = &record }, log);

        cli::Command*? found = registry.try_find("greet");

        test::eq(found.desc ?? "", "Says hello");
    };
}

fn void a_command_that_is_not_registered_is_not_found() @test
{
    @with_registry(; cli::Registry* registry, debug::Log* log, Heard* heard)
    {
        cli::Command*? found = registry.try_find("greet");

        test::@error(found, NOT_FOUND);
    };
}

fn void a_command_with_a_name_that_is_taken_is_refused() @test
{
    @with_registry(; cli::Registry* registry, debug::Log* log, Heard* heard)
    {
        registry.register({ .name = "greet", .action = &record }, log);

        bool registered = registry.register({ .name = "greet", .action = &record }, log);

        test::eq(registered, false);
    };
}

fn void a_command_with_a_short_name_that_is_taken_is_refused() @test
{
    @with_registry(; cli::Registry* registry, debug::Log* log, Heard* heard)
    {
        registry.register({ .name = "greet", .short_name = "g", .action = &record }, log);

        bool registered = registry.register({ .name = "grow", .short_name = "g", .action = &record }, log);

        test::eq(registered, false);
    };
}

fn void a_refused_command_is_warned_about() @test
{
    @with_registry(; cli::Registry* registry, debug::Log* log, Heard* heard)
    {
        registry.register({ .name = "greet", .action = &record }, log);

        registry.register({ .name = "greet", .action = &record }, log);

        test::eq(heard.count("Command 'greet' is not registered"), 1);
    };
}

fn void a_refused_command_does_not_replace_the_first_one() @test
{
    @with_registry(; cli::Registry* registry, debug::Log* log, Heard* heard)
    {
        Recorder first;
        Recorder second;
        registry.register({ .name = "greet", .action = &record, .context = &first }, log);
        registry.register({ .name = "greet", .action = &record, .context = &second }, log);

        cli::Command*? found = registry.try_find("greet");

        test::eq(found.context ?? null, (void*)&first);
    };
}

fn void an_unregistered_command_is_not_found() @test
{
    @with_registry(; cli::Registry* registry, debug::Log* log, Heard* heard)
    {
        registry.register({ .name = "greet", .action = &record }, log);

        registry.unregister("greet");
        bool found = @ok(registry.try_find("greet"));

        test::eq(found, false);
    };
}

fn void unregister_leaves_the_other_commands() @test
{
    @with_registry(; cli::Registry* registry, debug::Log* log, Heard* heard)
    {
        registry.register({ .name = "greet", .action = &record }, log);
        registry.register({ .name = "grow", .action = &record }, log);

        registry.unregister("grow");
        bool found = @ok(registry.try_find("greet"));

        test::eq(found, true);
    };
}

// --- Methods and internal helpers ---

<*
 @param [&inout] context : "a Recorder"
 @param [&inout] app
 @param [in] args
*>
fn void record(void* context, app::Application* app, String[] args)
{
    Recorder* r = context;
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
