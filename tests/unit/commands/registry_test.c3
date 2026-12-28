<* Tests of the command registry: registration, a search by name and the sweep of a library. *>
module magic::tests::commands;
import magic;

<* A context that keeps what its command got. *>
struct Recorder
{
    int runs;
    int arg_count; // Of the last run.
    String first; // The first argument of the last run, which is in `text`.
    char[32] text; // The queue of the commands frees the arguments after the run, so the Recorder keeps a copy.
}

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

<*
 A hook like `record`, but outside the library of the gem.

 @param [&inout] context : "a Recorder"
 @param [&inout] app
 @param [in] args
*>
fn void record_outside(void* context, app::Application* app, String[] args) => record(context, app, args);

macro @with_registry(; @body(commands::Registry* registry, Heard* heard))
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        commands::Registry registry;
        registry.init(mem, log);
        defer registry.free();
        @body(&registry, heard);
    };
}

<* Run the body with libraries that tell `record` as lying in a gem's library, and `record_outside` in none. *>
macro @with_gem_holding_record(; @body(platform::Libraries* libraries, void* library))
{
    support::@with_machine({ { .file = "gem.so", .code = &record } }; Machine* machine)
    {
        platform::Libraries libraries = { .api = support::LIBRARIES, .backend = machine };
        @body(&libraries, machine.library("gem.so"));
    };
}

fn void a_registered_command_is_found_by_its_short_name() @test
{
    @with_registry(; commands::Registry* registry, Heard* heard)
    {
        registry.register({ .name = "greet", .short_name = "g", .run = &record });

        bool found = @ok(registry.find("g"));

        test::eq(found, true);
    };
}

fn void a_registered_command_is_found_by_its_name() @test
{
    @with_registry(; commands::Registry* registry, Heard* heard)
    {
        registry.register({ .name = "greet", .help = "Says hello", .run = &record });

        commands::Command*? found = registry.find("greet");

        test::eq(found.help ?? "", "Says hello");
    };
}

fn void a_command_that_is_not_registered_is_not_found() @test
{
    @with_registry(; commands::Registry* registry, Heard* heard)
    {
        commands::Command*? found = registry.find("greet");

        test::@error(found, NOT_FOUND);
    };
}

fn void a_command_with_a_name_that_is_taken_is_refused() @test
{
    @with_registry(; commands::Registry* registry, Heard* heard)
    {
        registry.register({ .name = "greet", .run = &record });

        bool registered = registry.register({ .name = "greet", .run = &record_outside });

        test::eq(registered, false);
    };
}

fn void a_command_with_a_short_name_that_is_taken_is_refused() @test
{
    @with_registry(; commands::Registry* registry, Heard* heard)
    {
        registry.register({ .name = "greet", .short_name = "g", .run = &record });

        bool registered = registry.register({ .name = "grow", .short_name = "g", .run = &record_outside });

        test::eq(registered, false);
    };
}

fn void a_refused_command_is_warned_about() @test
{
    @with_registry(; commands::Registry* registry, Heard* heard)
    {
        registry.register({ .name = "greet", .run = &record });

        registry.register({ .name = "greet", .run = &record_outside });

        test::eq(heard.count("Command 'greet' is not registered"), 1);
    };
}

fn void a_refused_command_does_not_replace_the_first_one() @test
{
    @with_registry(; commands::Registry* registry, Heard* heard)
    {
        Recorder first;
        Recorder second;
        registry.register({ .name = "greet", .run = &record, .context = &first });
        registry.register({ .name = "greet", .run = &record, .context = &second });

        commands::Command*? found = registry.find("greet");

        test::eq(found.context ?? null, (void*)&first);
    };
}

fn void an_unregistered_command_is_not_found() @test
{
    @with_registry(; commands::Registry* registry, Heard* heard)
    {
        registry.register({ .name = "greet", .run = &record });

        registry.unregister("greet");
        bool found = @ok(registry.find("greet"));

        test::eq(found, false);
    };
}

fn void unregister_leaves_the_other_commands() @test
{
    @with_registry(; commands::Registry* registry, Heard* heard)
    {
        registry.register({ .name = "greet", .run = &record });
        registry.register({ .name = "grow", .run = &record });

        registry.unregister("grow");
        bool found = @ok(registry.find("greet"));

        test::eq(found, true);
    };
}

fn void forgetting_its_library_removes_a_command() @test
{
    @with_registry(; commands::Registry* registry, Heard* heard)
    {
        @with_gem_holding_record(; platform::Libraries* libraries, void* library)
        {
            registry.register({ .name = "greet", .run = &record });

            registry.forget_library(libraries, library);
            bool found = @ok(registry.find("greet"));

            test::eq(found, false);
        };
    };
}

fn void forgetting_a_library_keeps_the_commands_outside_it() @test
{
    @with_registry(; commands::Registry* registry, Heard* heard)
    {
        @with_gem_holding_record(; platform::Libraries* libraries, void* library)
        {
            registry.register({ .name = "greet", .run = &record_outside });

            registry.forget_library(libraries, library);
            bool found = @ok(registry.find("greet"));

            test::eq(found, true);
        };
    };
}

fn void forget_library_answers_how_many_commands_it_dropped() @test
{
    @with_registry(; commands::Registry* registry, Heard* heard)
    {
        @with_gem_holding_record(; platform::Libraries* libraries, void* library)
        {
            registry.register({ .name = "greet", .run = &record });
            registry.register({ .name = "grow", .run = &record_outside });
            registry.register({ .name = "glow", .run = &record });

            sz dropped = registry.forget_library(libraries, library);

            test::eq(dropped, 2);
        };
    };
}
