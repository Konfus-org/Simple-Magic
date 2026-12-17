<*
 Files and directories, through the platform slots (which default to the C3
 standard library). The C engine's parsing helpers are gone: `String.to_uint()`
 and friends, with `??` for the fallback, do the same job.
*>
module magic::files;
import std::io, std::io::path, std::collections::list, magic::platform;

// The entries of `dir` whose names contain `filter` (all of them if it is
// empty), allocated with `allocator`. Easiest with the temp allocator:
//
//   @pool() { foreach (name : files::read_dir(tmem, "Assets", ".png")) { ... } };
fn String[] read_dir(Allocator allocator, String dir, String filter = "", bool recursive = false)
{
	String[] names = platform::read_dir(allocator, dir, recursive);
	if (!filter) return names;
	usz kept = 0;
	foreach (name : names)
	{
		if (name.contains(filter))
		{
			names[kept++] = name;
			continue;
		}
		name.free(allocator);
	}
	return names[:kept];
}

<* @return? io::FILE_NOT_FOUND, file::load! : "the file did not read" *>
fn char[]? read_file(Allocator allocator, String file) => platform::read_file(allocator, file);
<* @return? io::FILE_NOT_FOUND, file::load! : "the file did not read" *>
fn String? read_text(Allocator allocator, String file) => (String)platform::read_file(allocator, file);

fn bool file_exists(String file) => platform::file_exists(file);
fn bool dir_exists(String dir) => platform::dir_exists(dir);
fn bool copy_file(String from, String to) => platform::copy_file(from, to);
fn bool move_file(String from, String to) => platform::move_file(from, to);
fn bool delete_file(String file) => platform::delete_file(file);

fn bool create_dir(String dir, bool recursive = true) => path::mkdir(dir, recursive) ?? false;
fn bool delete_dir(String dir) => path::rmdir(dir) ?? false;
