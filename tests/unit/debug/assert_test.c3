<* The assertions: a claim that holds is silent. *>
module magic::tests::debug;
import magic;

// --- Tests ---

fn void an_assert_true_that_holds_logs_nothing() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        log.register(&hear, heard);

        debug::@assert_true(log, heard.len() == 0, "never said");

        test::eq(heard.len(), 0);
    };
}

fn void an_assert_false_that_holds_logs_nothing() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        log.register(&hear, heard);

        debug::@assert_false(log, heard.len() > 0, "never said");

        test::eq(heard.len(), 0);
    };
}
