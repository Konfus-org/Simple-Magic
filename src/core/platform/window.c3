<* The window of an app, and the functions that a platform gem can replace. *>
module magic::platform;
import magic;

// Each entry does nothing, so an app with no platform gem stops on its first pump.
const platform::WindowApi WINDOW_DEFAULTS = {
    .open = fn(window) => false,
    .close = fn(window) {},
    .poll_event = fn(window, out) => false,
    .pump = fn(window) => false,
    .apply = fn(window) => false,
};

<* @param [&inout] window *>
alias WindowFn = fn bool(platform::Window* window);

<* @param [&inout] window *>
alias CloseWindowFn = fn void(platform::Window* window);

<*
 @param [&inout] window
 @param [&out] out
*>
alias PollEventFn = fn bool(platform::Window* window, events::Event* out);

<* How the window takes the screen. *>
enum WindowMode : char
{
    WINDOWED,
    FULLSCREEN,
}

<* The functions of a window. *>
struct WindowApi
{
    platform::WindowFn open; // Open the window that the fields ask for.
    platform::CloseWindowFn close;
    platform::PollEventFn poll_event;
    platform::WindowFn pump; // Copy the real window into the fields. False when the window is gone.
    platform::WindowFn apply; // Make the real window what the fields say.
}

<* The window, as the app wants it and as the platform reports it. *>
struct Window
{
    platform::WindowApi api;
    String title;
    maths::Size size;
    platform::WindowMode mode;
    void* native; // The window handle of the platform. A render backend draws on it.
    debug::Log* log; // The implementation logs here. Not owned.
    void* backend; // The data of the implementation.
}

<* @param [&inout] self *>
fn bool Window.open(&self) => self.api.open(self);

<* @param [&inout] self *>
fn void Window.close(&self) => self.api.close(self);

<*
 @param [&inout] self
 @param [&out] out
*>
fn bool Window.poll_event(&self, events::Event* out) => self.api.poll_event(self, out);

<* @param [&inout] self *>
fn bool Window.pump(&self) => self.api.pump(self);

<* @param [&inout] self *>
fn bool Window.apply(&self) => self.api.apply(self);
