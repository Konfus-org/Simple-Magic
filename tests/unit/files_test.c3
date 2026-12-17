module magic::tests::files;
import std::io, std::io::path, magic;

fn void files_round_trip_through_the_default_slots() @test
{
	Platform platform = { .api = platform::DEFAULTS };
	@pool()
	{
		Path? temp = path::temp_directory(tmem);
		if (catch err = temp)
		{
			test::@check(false, "no temp directory: %s", err);
			return;
		}
		String dir = string::tformat("%s/magic_files_test", temp);
		remove_tree(dir); // Left over from an earlier run, or nothing.
		test::eq(platform.create_dir(dir), true);
		defer remove_tree(dir);
		test::eq(platform.dir_exists(dir), true);

		String a = string::tformat("%s/a.txt", dir);
		if (catch err = file::save(a, "hello"))
		{
			test::@check(false, "'%s' was not written: %s", a, err);
			return;
		}
		test::eq(platform.file_exists(a), true);
		// A failed read answers empty, which the check then reports.
		test::eq(platform.read_text(tmem, a) ?? "", "hello");

		String b = string::tformat("%s/b.dat", dir);
		test::eq(platform.copy_file(a, b), true);
		test::eq(platform.read_dir(tmem, dir).len, 2);
		test::eq(platform.read_dir(tmem, dir, ".txt").len, 1);

		String c = string::tformat("%s/c.dat", dir);
		test::eq(platform.move_file(b, c), true);
		test::eq(platform.file_exists(b), false);
		test::eq(platform.delete_file(c), true);
		test::eq(platform.read_dir(tmem, dir).len, 1);
	};
}

<* Removes `dir` and everything in it; nothing there is not a failure. *>
fn void remove_tree(String dir)
{
	if (try tree = path::tnew(dir)) (void)path::rmtree(tree);
}
