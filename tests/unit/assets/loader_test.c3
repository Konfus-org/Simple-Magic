<* Tests of the loader: which files it reads. *>
module magic::tests::assets;
import magic;

fn void can_read_takes_each_extension_of_the_loader() @test
{
    assets::Loader loader = note_loader();

    bool can_read = loader.can_read("deep/a.md");

    test::eq(can_read, true);
}

fn void can_read_needs_the_dot_of_the_extension() @test
{
    assets::Loader loader = note_loader();

    bool can_read = loader.can_read("deep/atxt");

    test::eq(can_read, false);
}
