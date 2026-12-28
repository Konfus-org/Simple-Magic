<* Tests of the libraries: each method calls its entry of the `LibrariesApi`. *>
module magic::tests::platform;
import magic;

// --- Constants and faults ---

const FakeLibrary[] ONE_LIBRARY = { { .file = "one.so" } };

// --- Tests ---

fn void open_opens_the_file_named() @test
{
    @with_libraries(ONE_LIBRARY; platform::Libraries* libraries, Machine* machine)
    {
        void*? library = libraries.try_open("Gems/one.so");

        test::eq(library ?? null, (void*)machine.library("one.so"));
    };
}

fn void a_library_that_is_not_there_does_not_open() @test
{
    @with_libraries(ONE_LIBRARY; platform::Libraries* libraries, Machine* machine)
    {
        void*? library = libraries.try_open("Gems/other.so");

        test::@error(library, platform::LIBRARY_NOT_OPENED);
    };
}

fn void close_closes_the_library_handed_in() @test
{
    @with_libraries(ONE_LIBRARY; platform::Libraries* libraries, Machine* machine)
    {
        libraries.close(machine.library("one.so"));

        test::eq(machine.calls.at(0), "close_library one.so");
    };
}

fn void find_symbol_looks_in_the_library_handed_in() @test
{
    FakeLibrary[] two = { { .file = "one.so" }, { .file = "gem.so", .describe = &describes_nothing } };
    @with_libraries(two; platform::Libraries* libraries, Machine* machine)
    {
        void* found = libraries.find_symbol(machine.library("gem.so"), "mg_gem_describe");

        test::eq(found, (void*)&describes_nothing);
    };
}

// --- Methods and internal helpers ---

<* Run the body with the libraries on a machine that holds `held`. *>
macro @with_libraries(FakeLibrary[] held = {}; @body(platform::Libraries* libraries, Machine* machine))
{
    support::@with_machine(held; Machine* machine)
    {
        platform::Libraries libraries = { .api = support::LIBRARIES, .backend = machine };
        @body(&libraries, machine);
    };
}

<* @param [&out] desc *>
fn uint describes_nothing(void* desc, uint abi) => 0;
