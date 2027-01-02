<* What a gem registered with the app, and how to undo it. *>
module magic::gems @private;
import magic;

// --- Types ---

enum RegistrationKind : char
{
    LISTENING,
    FILE_WATCH,
    LOG_SINK,
    COMMAND,
    ASSET_SERIALIZER,
    BAKER,
    ASSET_TRAIT,
    COMPONENT_TYPE,
}

<* One thing that a gem registered. The kind says which member of the union is set. *>
struct Registration
{
    gems::RegistrationKind kind;
    union
    {
        events::Registration listening;
        gems::GemWatch file_watch;
        debug::LogSink log_sink;
        cli::Command command;
        assets::Serializer asset_serializer;
        assets::Baker baker;
        assets::TraitType asset_trait;
        ecs::ComponentType component_type;
    }
}

<* One watch of a file or a folder. *>
struct GemWatch
{
    String path; // Not owned.
    void* listener;
    platform::FileListenerHook{void} hook;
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
            app.events.remove_listener(self.listening);
        case FILE_WATCH:
            app.files.remove_watch(self.file_watch.path, self.file_watch.listener, self.file_watch.hook);
        case LOG_SINK:
            app.log.unregister_sink(self.log_sink);
        case COMMAND:
            // The gem can remove its command early, and then the name can belong to a different command.
            cli::Command*? registered = app.commands.registry.try_find(self.command.name);
            if (try registered && registered.has_same_action(&self.command))
            {
                app.commands.registry.unregister(self.command.name);
            }
        case ASSET_SERIALIZER:
            app.assets.unregister_serializer(self.asset_serializer);
        case BAKER:
            app.assets.unregister_baker(self.baker);
        case ASSET_TRAIT:
            app.assets.unregister_trait(self.asset_trait);
        case COMPONENT_TYPE:
            app.world.unregister_component(self.component_type);
    }
}
