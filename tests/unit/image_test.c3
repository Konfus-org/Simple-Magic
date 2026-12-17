<* Telling which loaded image an address lies in. *>
module magic::tests::image;
import magic, magic::tests::support;

// Code to look up: a test function's address may not be taken.
fn void some_code() {}
fn void more_code() {}

fn void a_function_lies_in_an_image() @test
{
	void* base = image::base_of((void*)&some_code);

	test::ne(base, null);
}

fn void functions_of_one_program_share_its_image() @test
{
	void* first = image::base_of((void*)&some_code);

	void* second = image::base_of((void*)&more_code);

	test::eq(first, second);
}

fn void another_library_is_another_image() @test
{
	void* other = support::another_image();

	test::ne(other, support::this_image());
}

fn void null_lies_in_no_image() @test
{
	void* base = image::base_of(null);

	test::eq(base, null);
}

fn void an_image_holds_its_own_code() @test
{
	void* base = support::this_image();

	bool holds = image::holds(base, (void*)&some_code);

	test::eq(holds, true);
}

fn void an_image_does_not_hold_another_images_code() @test
{
	void* other = support::another_image();

	bool holds = image::holds(other, (void*)&some_code);

	test::eq(holds, false);
}

fn void no_image_holds_anything() @test
{
	bool holds = image::holds(null, (void*)&some_code);

	test::eq(holds, false);
}
