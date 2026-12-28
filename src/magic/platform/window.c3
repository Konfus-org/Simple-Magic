<* The window, as the app wants it and as the platform reports it. *>
module magic::platform;
import magic;

<* How the window takes the screen. *>
enum WindowMode : char
{
    WINDOWED,
    FULLSCREEN,
}

struct Window
{
    String title;
    Size size;
    WindowMode mode;
}
