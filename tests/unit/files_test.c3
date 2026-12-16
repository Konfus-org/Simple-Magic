module magic::tests::files;
import std::io, std::io::path, magic;

fn void files_round_trip_through_the_default_slots() @test
{
	@pool()
	{
		String dir = string::tformat("%s/magic_files_test", path::temp_directory(tmem)!!);
		(void)path::rmtree(path::tnew(dir)!!);
		test::eq(files::create_dir(dir), true);
		defer (void)path::rmtree(path::tnew(dir)!!);
		test::eq(files::dir_exists(dir), true);

		String a = string::tformat("%s/a.txt", dir);
		file::save(a, "hello")!!;
		test::eq(files::file_exists(a), true);
		test::eq(files::read_text(tmem, a)!!, "hello");

		String b = string::tformat("%s/b.dat", dir);
		test::eq(files::copy_file(a, b), true);
		test::eq(files::read_dir(tmem, dir).len, 2);
		test::eq(files::read_dir(tmem, dir, ".txt").len, 1);

		String c = string::tformat("%s/c.dat", dir);
		test::eq(files::move_file(b, c), true);
		test::eq(files::file_exists(b), false);
		test::eq(files::delete_file(c), true);
		test::eq(files::read_dir(tmem, dir).len, 1);
	};
}
