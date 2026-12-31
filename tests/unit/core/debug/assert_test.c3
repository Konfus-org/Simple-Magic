<* The assertions: a claim that holds is silent. *>
module magic::tests::debug;
import magic;

// --- Public API ---

fn void an_assert_true_that_holds_logs_nothing() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        Named first = { "first", heard };
        log.register_sink(&first);

        debug::@assert_true(log, heard.len() == 0, "never said");

        test::eq(heard.len(), 0);
    };
}

fn void an_assert_false_that_holds_logs_nothing() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        Named first = { "first", heard };
        log.register_sink(&first);

        debug::@assert_false(log, heard.len() > 0, "never said");

        test::eq(heard.len(), 0);
    };
}
