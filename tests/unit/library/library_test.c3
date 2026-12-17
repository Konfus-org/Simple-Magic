<* Telling which loaded library an address lies in. *>
module magic::tests::library;
import magic;

// Code to look up: a test function's address may not be taken.
fn void some_code() {}
fn void more_code() {}

fn void a_function_lies_in_an_library() @test
{
	void* base = library::base_of((void*)&some_code);

	test::ne(base, null);
}

fn void functions_of_one_program_share_its_library() @test
{
	void* first = library::base_of((void*)&some_code);

	void* second = library::base_of((void*)&more_code);

	test::eq(first, second);
}

fn void another_library_has_another_base() @test
{
	void* other = support::another_library();

	test::ne(other, support::this_library());
}

fn void null_lies_in_no_library() @test
{
	void* base = library::base_of(null);

	test::eq(base, null);
}

fn void a_library_holds_its_own_code() @test
{
	void* base = support::this_library();

	bool holds = library::holds(base, (void*)&some_code);

	test::eq(holds, true);
}

fn void a_library_does_not_hold_code_from_another() @test
{
	void* other = support::another_library();

	bool holds = library::holds(other, (void*)&some_code);

	test::eq(holds, false);
}

fn void no_library_holds_anything() @test
{
	bool holds = library::holds(null, (void*)&some_code);

	test::eq(holds, false);
}
