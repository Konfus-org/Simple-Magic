<* Tests of the file functions. *>
module magic::tests::utils;
import magic;

// --- Public API ---

fn void a_file_name_has_no_character_that_an_os_refuses() @test
{
    String name = utils::to_file_name(mem, "a/b\\c: \"d\"?\t");
    defer name.free(mem);

    test::eq(name, "a_b_c_ _d___");
}

fn void a_text_that_is_a_file_name_stays_the_same() @test
{
    String name = utils::to_file_name(mem, "My Game 2.0");
    defer name.free(mem);

    test::eq(name, "My Game 2.0");
}
