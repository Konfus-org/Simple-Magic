<*
 The platform's own logic over its Api table: filtering what read_dir lists.
 The table's entries are stood in for here, so nothing touches a disk.
*>
module magic::tests::platform;
import magic;

bool asked_for_subfolders;

<* A folder holding a.txt, b.dat and c.txt, in that order. *>
fn String[] three_files(Allocator allocator, String path, bool recursive)
{
	asked_for_subfolders = recursive;
	String[] names = alloc::new_array(allocator, String, 3);
	names[0] = "a.txt".copy(allocator);
	names[1] = "b.dat".copy(allocator);
	names[2] = "c.txt".copy(allocator);
	return names;
}

fn void read_dir_keeps_only_names_containing_the_filter() @test => @pool()
{
	Platform platform = { .api.read_dir = &three_files };

	String[] names = platform.read_dir(tmem, "folder", ".txt");

	test::eq(names.len, 2);
}

fn void read_dir_keeps_the_filtered_names_in_order() @test => @pool()
{
	Platform platform = { .api.read_dir = &three_files };

	String[] names = platform.read_dir(tmem, "folder", ".txt");

	test::eq(names[1], "c.txt");
}

fn void read_dir_with_no_filter_lists_every_entry() @test => @pool()
{
	Platform platform = { .api.read_dir = &three_files };

	String[] names = platform.read_dir(tmem, "folder");

	test::eq(names.len, 3);
}

fn void read_dir_with_a_filter_nothing_matches_lists_nothing() @test => @pool()
{
	Platform platform = { .api.read_dir = &three_files };

	String[] names = platform.read_dir(tmem, "folder", ".png");

	test::eq(names.len, 0);
}

fn void read_dir_passes_on_a_request_for_subfolders() @test => @pool()
{
	Platform platform = { .api.read_dir = &three_files };
	asked_for_subfolders = false;

	platform.read_dir(tmem, "folder", recursive: true);

	test::@check(asked_for_subfolders);
}
