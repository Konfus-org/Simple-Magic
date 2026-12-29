<* What a gem registered with the app, and how to undo it. *>
module magic::gems @private;
import magic;

// --- Types ---

enum RegistrationKind : char
{
    LISTENING,
    LOG_SINK,
    COMMAND,
    ASSET_LOADER,
    COMPONENT_TYPE,
}

<* One thing that a gem registered. The kind says which member of the union is set. *>
struct Registration
{
    gems::RegistrationKind kind;
    union
    {
        gems::Listening listening;
        debug::LogSink log_sink;
        cli::Command command;
        assets::Loader asset_loader;
        ecs::ComponentType component_type;
    }
}

<* One registration for events. *>
struct Listening
{
    void* listener;
    events::AnyHook hook;
    events::Code code;
    bool hears_each_event; // `code` has no meaning.
}

// --- Private API ---

<*
 Removes the thing from the app.

 @param [&in] self
 @param [&inout] app
*>
fn void Registration.undo(&self, app::Application* app)
{
    switch (self.kind)
    {
        case LISTENING:
            gems::Listening listening = self.listening;
            app.events.remove(listening.listener, listening.hook, listening.hears_each_event, listening.code);
        case LOG_SINK:
            app.log.remove_sink(self.log_sink);
        case COMMAND:
            // The gem can remove its command early, and then the name can belong to a different command.
            cli::Command*? registered = app.commands.registry.try_find(self.command.name);
            if (try registered && registered.has_same_action(&self.command))
            {
                app.commands.registry.unregister(self.command.name);
            }
        case ASSET_LOADER:
            app.assets.unregister(self.asset_loader);
        case COMPONENT_TYPE:
            app.world.unregister(self.component_type);
    }
}
