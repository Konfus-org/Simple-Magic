<* File helpers for the integration tests, which work on real folders and files. *>
module magic::tests::support;
import std::io, magic;

<*
 Run the body with a fresh, empty folder of the test's own under the system
 temp folder, deleted after. A folder that cannot be made fails the test.
*>
macro @with_temp_folder(String name; @body(String folder))
{
	@pool()
	{
		Path? temp = path::temp_directory(tmem);
		if (catch err = temp)
		{
			test::@check(false, "no temp directory: %s", err);
			return;
		}
		String folder = string::tformat("%s/%s", temp, name);
		remove_tree(folder); // Left over from an earlier run, or nothing.
		if (catch err = path::mkdir(folder, recursive: true))
		{
			test::@check(false, "'%s' was not created: %s", folder, err);
			return;
		}
		defer remove_tree(folder);
		@body(folder);
	};
}

<* Removes `dir` and everything in it; nothing there is not a failure. *>
fn void remove_tree(String dir)
{
	if (try tree = path::tnew(dir)) (void)path::rmtree(tree);
}

<* Write `text` to `file`, failing the test if it cannot. *>
fn void write_file(String file, String text)
{
	if (catch err = file::save(file, text)) test::@check(false, "'%s' was not written: %s", file, err);
}
