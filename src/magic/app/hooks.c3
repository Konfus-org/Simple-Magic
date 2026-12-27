<* The program an app runs. *>
module magic::app;
import magic;

<*
 The program the app runs: implement the hooks it needs on a type of its own,
 which keeps whatever it wants across frames (and across warm reloads, since
 it lives outside the engine). Every hook is optional and is handed the app.
*>
interface Hooks
{
    <* After the defaults, before the command line. @param [&inout] app *>
    fn void on_init(App* app) @optional;
    <* Everything is up; the loop is about to run. @param [&inout] app *>
    fn void on_start(App* app) @optional;
    <*
     Every event, ahead of any other listener.

     @param [&inout] app
     @param [&in] evt
    *>
    fn void on_event(App* app, void* sender, Event* evt) @optional;
    <* Once a frame. @param [&inout] app *>
    fn void on_update(App* app, Millis dt) @optional;
    <* At exactly chrono::FIXED_DT steps. @param [&inout] app *>
    fn void on_fixed_update(App* app, Millis dt) @optional;
    <* Before any teardown. @param [&inout] app *>
    fn void on_exit(App* app) @optional;
}
