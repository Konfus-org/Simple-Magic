<* The hooks of the program that an app runs. *>
module magic::app;
import magic;

<* The hooks that a program can implement on a type of its own, which stays across a warm reload. *>
interface Hooks
{
    <*
     Runs after the defaults are set and before the command line is read.

     @param [&inout] app
    *>
    fn void on_init(Application* app) @optional;
    <*
     Runs when the app is open, before the first frame.

     @param [&inout] app
    *>
    fn void on_start(Application* app) @optional;
    <*
     Runs for each event, before the other listeners.

     @param [&inout] app
     @param [in] sender
     @param [&in] evt
    *>
    fn void on_event(Application* app, void* sender, Event* evt) @optional;
    <*
     Runs one time each frame.

     @param [&inout] app
    *>
    fn void on_update(Application* app, Millis dt) @optional;
    <*
     Runs one time for each `chrono::FIXED_DT` of time.

     @param [&inout] app
    *>
    fn void on_fixed_update(Application* app, Millis dt) @optional;
    <*
     Runs before the app closes anything.

     @param [&inout] app
    *>
    fn void on_exit(Application* app) @optional;
}
