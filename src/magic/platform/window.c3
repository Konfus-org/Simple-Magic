<* The window, as the app wants it and as the platform reports it. *>
module magic::platform;
import magic;

<* How the window takes the screen. *>
enum WindowMode : char
{
	WINDOWED,
	FULLSCREEN,
}

<*
 The mode called `name`, in any letter case: `fullscreen` on the command line.

 @param [in] name
 @return? NOT_FOUND : "no mode has that name"
*>
fn WindowMode? window_mode_named(String name)
{
	foreach (i, mode_name : WindowMode::names)
	{
		if (!name.compare_to_ignore_case(mode_name)) return WindowMode::from_ordinal(i);
	}
	return NOT_FOUND~;
}

struct Window
{
	String title;
	Size size;
	WindowMode mode;
}
