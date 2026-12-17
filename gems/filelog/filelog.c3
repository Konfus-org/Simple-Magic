<*
 Logs to the console and to `<root>/logs/<app name>.log`.

 Takes the place of the C engine's spdlog gem: what that pulled in a C++
 library for, the C3 standard library does on its own.
*>
module filelog_gem;
import std::io, std::io::path, std::time, magic;

const String LOG_FOLDER = "logs";

File log_file;
bool has_file;

fn void write_line(log::Level level, String file, int line, String message)
{
	@pool()
	{
		std::time::DateTime now = datetime::now();
		String stamp = string::tformat("%04d-%02d-%02d %02d:%02d:%02d.%03d",
			now.year, now.month.ordinal + 1, now.day, now.hour, now.min, now.sec, now.usec / 1000);
		String text = string::tformat("[%s] [%s] %s:%d: %s", stamp, level, file, line, message);
		io::printn(text);
		if (has_file)
		{
			(void)log_file.write(text);
			(void)log_file.write("\n");
			(void)log_file.flush();
		}
	};
}

<* @param [&inout] owner *>
fn void on_load(App* owner)
{
	@pool()
	{
		String folder = string::tformat("%s/%s", owner.dirs.root, LOG_FOLDER);
		(void)path::mkdir(folder, recursive: true);
		String file_name = string::tformat("%s/%s.log", folder, owner.name);
		if (try opened = file::open(file_name, "a"))
		{
			log_file = opened;
			has_file = true;
		}
		else
		{
			log::warn("The file log could not open '%s'; logging to the console only.", file_name);
		}
	};
	owner.log.register(&write_line);
}

<* @param [&inout] owner *>
fn void on_unload(App* owner)
{
	// Unregistered before the file closes, and both before this image is unmapped.
	owner.log.unregister(&write_line);
	if (has_file) (void)log_file.close();
	has_file = false;
}

fn void* describe() @export("mg_gem_describe")
{
	static gems::Desc desc;
	desc = gems::describe("filelog", "1.0", "Console and file logging", "Jeremy Hummel",
		hooks: { .on_load = &on_load, .on_unload = &on_unload });
	return &desc;
}
