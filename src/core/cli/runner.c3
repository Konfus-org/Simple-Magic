<* The runner: it runs the commands of the command line and of the queue. *>
module magic::cli;
import magic;

<* The commands of an app, and the runs that wait. *>
struct Runner
{
    cli::Registry registry;
    cli::Queue queue;
}

<*
 Registers the commands of the engine and reads the command line `argv`. A startup command runs at once. Each other
 option goes into the queue, because the gems that have their commands load later.

 @param [&inout] self
 @param [&inout] app : "the options change it"
 @param [in] argv : "the first entry is the program, which is not an option"
*>
fn void Runner.init(&self, app::Application* app, String[] argv)
{
    self.registry.init(app.memory.allocator(APPLICATION));
    self.queue.init(app.memory.allocator(APPLICATION));
    foreach (command : cli::COMMANDS) self.registry.register(command, &app.log);

    // An option takes the arguments up to the next option. The first argument that is not an option ends the line.
    for (usz i = 1; i < argv.len && is_option(argv[i]);)
    {
        String name = argv[i][1] == '-' ? argv[i][2..] : argv[i][1..];
        usz first = ++i;
        while (i < argv.len && !is_option(argv[i])) i++;
        String[] args = argv[first:i - first];

        cli::Command*? command = self.registry.find(name);
        if (try command && command.is_startup)
        {
            command.run(command.context, app, args);
            continue;
        }
        self.queue.push(name, args);
    }
}

<* @param [&inout] self *>
fn void Runner.free(&self)
{
    self.queue.free();
    self.registry.free();
}

<*
 Runs each command that waits in the queue, in order. The app calls it at the end of each frame.

 @param [&inout] self
 @param [&inout] app : "each command gets it"
*>
fn void Runner.update(&self, app::Application* app)
{
    // A command that queues a command adds to the end. That run waits for the next update, so a frame cannot hang.
    for (sz left = self.queue.requests.len(); left > 0; left--)
    {
        cli::Request request = self.queue.pop();
        defer request.free(self.queue.requests.allocator);

        cli::Command*? command = self.registry.find(request.name);
        if (catch command)
        {
            app.log.warn("unknown option: %s", request.name);
            continue;
        }
        if (command.is_startup)
        {
            app.log.warn("Command '%s' did not run: it runs only from the command line.", request.name);
            continue;
        }
        command.run(command.context, app, request.args);
    }
}

module magic::cli @private;

fn bool is_option(String arg) => arg.len > 1 && arg[0] == '-' && arg != "--";
