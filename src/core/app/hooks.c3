<* The hooks of the program that an app runs. *>
module magic::app;
import magic;

// --- Types ---

<* The hooks that a program can implement on a type of its own, which stays across a warm reload. *>
interface Hooks
{
    <*
     Runs before all else, so that a sink of the program gets each line. The other parts of the app are not ready. A
     warm reload runs it again, with a new log.

         fn void Game.on_open(&self, app::Application* app) @dynamic => app.log.register_sink(&self.error_count);

     @param [&inout] app
    *>
    fn void on_open(app::Application* app) @optional;
    <*
     Runs when the app is open: the gems, the window and the renderer are ready. The first frame comes after it.

     @param [&inout] app
    *>
    fn void on_init(app::Application* app) @optional;
    <*
     Runs for each event from `on_init` on. A gem that listens to each event gets it first, and can handle it.

     @param [&inout] app
     @param [in] sender
     @param [&in] evt
    *>
    fn void on_event(app::Application* app, void* sender, events::Event* evt) @optional;
    <*
     Runs one time each frame.

     @param [&inout] app
    *>
    fn void on_update(app::Application* app, chrono::Millis dt) @optional;
    <*
     Runs one time for each `chrono::FIXED_DT` of time. A long frame drops the time over `chrono::MAX_CATCH_UP`.

     @param [&inout] app
    *>
    fn void on_fixed_update(app::Application* app, chrono::Millis dt) @optional;
    <*
     Runs before the app closes anything.

     @param [&inout] app
    *>
    fn void on_exit(app::Application* app) @optional;
}
