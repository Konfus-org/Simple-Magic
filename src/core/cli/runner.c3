<* The runner: it runs the commands of the command line and of the queue. *>
module magic::cli;
import std::collections::list, magic;

// --- Types ---

<* The commands of an app, and the runs that wait. *>
struct Runner
{
    cli::Registry registry;
    cli::Queue queue;
    List{String} kept; // Owned. What `keep` copied.
}

// --- Public API ---

<*
 Registers the commands of the engine and runs the options of the command line `argv`. An option that no command has
 yet goes into the queue, because the gems register their commands later.

 @param [&inout] self
 @param [&inout] app : "the options change it"
 @param [in] argv : "the first entry is the program, which is not an option"
*>
fn void Runner.init(&self, app::Application* app, String[] argv)
{
    self.registry.init(app.memory.allocator(APPLICATION));
    self.queue.init(app.memory.allocator(APPLICATION));
    self.kept.init(app.memory.allocator(APPLICATION), 0);

    // The first ones, so that a gem cannot register a command with one of their names.
    cli::Command[] commands = {
        help_cmd::COMMAND,
        name_cmd::COMMAND,
        window_cmd::COMMAND,
        dirs_cmd::COMMAND,
        frame_rate_cmd::COMMAND,
        frame_cap_cmd::COMMAND,
        render_backend_cmd::COMMAND,
        headless_cmd::COMMAND,
        frame_limit_cmd::COMMAND,
    };
    foreach (command : commands) self.registry.register(command, &app.log);

    for (usz at = 1; try option = try_read_option(argv, &at);)
    {
        cli::Command*? command = self.registry.try_find(option.name);
        if (try command)
        {
            command.run(app, option.args);
            continue;
        }
        self.queue.push(option.name, option.args);
    }
}

<*
 Gives the arguments of the option of `command` in the command line `argv`, for what must be known before the runner.
 The last such option wins, as when the runner runs them.

 @param [in] argv : "the first entry is the program, which is not an option"
 @param least : "an option with fewer arguments is not one, because the command refuses it"
 @return "a part of `argv`, or nothing if there is no such option"
*>
fn String[] find_args(String[] argv, cli::Command command, usz least)
{
    String[] found;
    for (usz at = 1; try option = try_read_option(argv, &at);)
    {
        if (command.is_named(option.name) && option.args.len >= least) found = option.args;
    }
    return found;
}

<* @param [&inout] self *>
fn void Runner.free(&self)
{
    foreach (text : self.kept) text.free(self.kept.allocator);
    self.kept.free();
    self.queue.free();
    self.registry.free();
}

<*
 Gives a copy of `text` that stays until the app closes, for a command that stores one of its arguments.

 @param [&inout] self
*>
fn String Runner.keep(&self, String text)
{
    String copy = text.copy(self.kept.allocator);
    self.kept.push(copy);
    return copy;
}

<*
 Runs each command that waits in the queue, in order. The app calls it at the end of each frame.

 @param [&inout] self
 @param [&inout] app : "each command gets it"
*>
fn void Runner.process_queue(&self, app::Application* app)
{
    // A command that queues a command adds to the end. That run waits for the next frame, so a frame cannot hang.
    for (sz left = self.queue.requests.len(); left > 0; left--)
    {
        cli::Request request = self.queue.pop();
        defer request.free(self.queue.requests.allocator);

        cli::Command*? command = self.registry.try_find(request.name);
        if (catch command)
        {
            app.log.warn("unknown option: %s", request.name);
            continue;
        }
        command.run(app, request.args);
    }
}

// --- Private API ---

module magic::cli @private;

<* One option of a command line. *>
struct Option
{
    String name; // With no `-`. Not owned.
    String[] args; // Not owned.
}

<*
 Reads the option at `at`, and moves `at` past it. An option takes the arguments up to the next option.

 @param [in] argv
 @param [&inout] at
 @return? NOT_FOUND : "the line is done: the first argument that is not an option ends it"
*>
fn cli::Option? try_read_option(String[] argv, usz* at)
{
    usz i = *at;
    if (i >= argv.len || !is_option(argv[i])) return NOT_FOUND~;
    String name = argv[i][1] == '-' ? argv[i][2..] : argv[i][1..];
    usz first = ++i;
    while (i < argv.len && !is_option(argv[i])) i++;
    *at = i;
    return { .name = name, .args = argv[first:i - first] };
}

fn bool is_option(String arg) => arg.len > 1 && arg[0] == '-' && arg != "--";
