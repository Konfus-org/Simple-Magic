<*
 The platform's files and clock, as the standard library fills them in when
 no platform gem does.
*>
module magic::tests::platform;
import std::io, std::time, magic;

const String FOLDER = "magic_platform_test";

fn Platform std_platform() => { .api = platform::DEFAULTS };

fn void create_dir_makes_the_folder() @test
{
	Platform platform = std_platform();
	support::@with_temp_folder(FOLDER; String folder)
	{
		String dir = string::tformat("%s/made", folder);

		bool made = platform.create_dir(dir);

		test::eq(made, true);
		test::eq(platform.dir_exists(dir), true);
	};
}

fn void delete_dir_removes_an_empty_folder() @test
{
	Platform platform = std_platform();
	support::@with_temp_folder(FOLDER; String folder)
	{
		String dir = string::tformat("%s/doomed", folder);
		platform.create_dir(dir);

		bool deleted = platform.delete_dir(dir);

		test::eq(deleted, true);
		test::eq(platform.dir_exists(dir), false);
	};
}

fn void a_file_is_not_a_folder() @test
{
	Platform platform = std_platform();
	support::@with_temp_folder(FOLDER; String folder)
	{
		String file = string::tformat("%s/a.txt", folder);
		support::write_file(file, "hello");

		bool is_dir = platform.dir_exists(file);

		test::eq(is_dir, false);
	};
}

fn void a_written_file_exists() @test
{
	Platform platform = std_platform();
	support::@with_temp_folder(FOLDER; String folder)
	{
		String file = string::tformat("%s/a.txt", folder);
		support::write_file(file, "hello");

		bool exists = platform.file_exists(file);

		test::eq(exists, true);
	};
}

fn void read_text_reads_what_was_written() @test
{
	Platform platform = std_platform();
	support::@with_temp_folder(FOLDER; String folder)
	{
		String file = string::tformat("%s/a.txt", folder);
		support::write_file(file, "hello");

		String? text = platform.read_text(tmem, file);

		test::eq(text ?? "<not read>", "hello");
	};
}

fn void read_text_of_a_missing_file_fails() @test
{
	Platform platform = std_platform();
	support::@with_temp_folder(FOLDER; String folder)
	{
		String file = string::tformat("%s/missing.txt", folder);

		String? text = platform.read_text(tmem, file);

		test::eq(@ok(text), false);
	};
}

fn void copy_file_duplicates_the_contents() @test
{
	Platform platform = std_platform();
	support::@with_temp_folder(FOLDER; String folder)
	{
		String from = string::tformat("%s/a.txt", folder);
		String to = string::tformat("%s/b.txt", folder);
		support::write_file(from, "hello");

		bool copied = platform.copy_file(from, to);

		test::eq(copied, true);
		test::eq(platform.read_text(tmem, to) ?? "<not read>", "hello");
	};
}

fn void copy_file_keeps_the_original() @test
{
	Platform platform = std_platform();
	support::@with_temp_folder(FOLDER; String folder)
	{
		String from = string::tformat("%s/a.txt", folder);
		support::write_file(from, "hello");

		platform.copy_file(from, string::tformat("%s/b.txt", folder));

		test::eq(platform.file_exists(from), true);
	};
}

fn void move_file_takes_the_contents_to_the_new_name() @test
{
	Platform platform = std_platform();
	support::@with_temp_folder(FOLDER; String folder)
	{
		String from = string::tformat("%s/a.txt", folder);
		String to = string::tformat("%s/b.txt", folder);
		support::write_file(from, "hello");

		bool moved = platform.move_file(from, to);

		test::eq(moved, true);
		test::eq(platform.read_text(tmem, to) ?? "<not read>", "hello");
	};
}

fn void move_file_removes_the_original() @test
{
	Platform platform = std_platform();
	support::@with_temp_folder(FOLDER; String folder)
	{
		String from = string::tformat("%s/a.txt", folder);
		support::write_file(from, "hello");

		platform.move_file(from, string::tformat("%s/b.txt", folder));

		test::eq(platform.file_exists(from), false);
	};
}

fn void delete_file_removes_the_file() @test
{
	Platform platform = std_platform();
	support::@with_temp_folder(FOLDER; String folder)
	{
		String file = string::tformat("%s/a.txt", folder);
		support::write_file(file, "hello");

		bool deleted = platform.delete_file(file);

		test::eq(deleted, true);
		test::eq(platform.file_exists(file), false);
	};
}

fn void read_dir_lists_every_entry() @test
{
	Platform platform = std_platform();
	support::@with_temp_folder(FOLDER; String folder)
	{
		support::write_file(string::tformat("%s/a.txt", folder), "a");
		support::write_file(string::tformat("%s/b.dat", folder), "b");

		String[] names = platform.read_dir(tmem, folder);

		test::eq(names.len, 2);
	};
}

fn void read_dir_keeps_only_names_containing_the_filter() @test
{
	Platform platform = std_platform();
	support::@with_temp_folder(FOLDER; String folder)
	{
		support::write_file(string::tformat("%s/a.txt", folder), "a");
		support::write_file(string::tformat("%s/b.dat", folder), "b");

		String[] names = platform.read_dir(tmem, folder, ".txt");

		test::eq(names.len, 1);
		test::eq(names[0], "a.txt");
	};
}

fn void read_dir_of_a_missing_folder_is_empty() @test
{
	Platform platform = std_platform();
	support::@with_temp_folder(FOLDER; String folder)
	{
		String missing = string::tformat("%s/missing", folder);

		String[] names = platform.read_dir(tmem, missing);

		test::eq(names.len, 0);
	};
}

fn void modified_time_of_a_missing_file_is_zero() @test
{
	Platform platform = std_platform();
	support::@with_temp_folder(FOLDER; String folder)
	{
		String missing = string::tformat("%s/missing.txt", folder);

		long stamp = platform.modified_time(missing);

		test::eq(stamp, 0L);
	};
}

fn void modified_time_changes_when_the_file_does() @test
{
	Platform platform = std_platform();
	support::@with_temp_folder(FOLDER; String folder)
	{
		String file = string::tformat("%s/a.txt", folder);
		support::write_file(file, "hello");
		long before = platform.modified_time(file);

		(void)file::set_modified_time(file, 1_000_000_000);

		test::ne(platform.modified_time(file), before);
	};
}


<*
 @param [&in] a
 @param [&in] b
*>
fn bool same_date(chrono::DateTime* a, std::time::DateTime* b)
	=> a.year == b.year && a.month == b.month.ordinal + 1 && a.day == b.day;

<*
 @param [&in] a
 @param [&in] b
*>
fn bool same_time_of_day(chrono::DateTime* a, std::time::DateTime* b)
	=> a.hour == b.hour && a.minute == b.min;

// The clock is read between two readings of the system's, so a test that runs
// across midnight, or across a minute, still has one to match.

fn void the_default_datetime_is_the_systems_date() @test
{
	Platform platform = std_platform();
	std::time::DateTime before = datetime::now();

	chrono::DateTime now = platform.datetime();

	std::time::DateTime after = datetime::now();
	test::eq(same_date(&now, &before) || same_date(&now, &after), true);
}

fn void the_default_datetime_is_the_systems_time_of_day() @test
{
	Platform platform = std_platform();
	std::time::DateTime before = datetime::now();

	chrono::DateTime now = platform.datetime();

	std::time::DateTime after = datetime::now();
	test::eq(same_time_of_day(&now, &before) || same_time_of_day(&now, &after), true);
}
