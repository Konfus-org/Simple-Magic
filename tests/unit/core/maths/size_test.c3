<* Tests of the part of a picture. *>
module magic::tests::maths;
import magic;

// --- Public API ---

fn void an_area_is_in_its_picture() @test
{
    test::eq((maths::Area){ 0, 0, 1, 1 }.is_valid(), true);
    test::eq((maths::Area){ 0.7, 0.9, 0.3, 0.1 }.is_valid(), true);
    test::eq((maths::Area){ 0.5, 0, 0.6, 1 }.is_valid(), false);
    test::eq((maths::Area){ 0, 0.5, 1, 0.6 }.is_valid(), false);
    test::eq((maths::Area){ -0.1, 0, 1, 1 }.is_valid(), false);
    test::eq((maths::Area){ 0, -0.1, 1, 1 }.is_valid(), false);
    test::eq((maths::Area){ 0, 0, 0, 1 }.is_valid(), false);
    test::eq((maths::Area){ 0, 0, 1, 0 }.is_valid(), false);
    test::eq((maths::Area){ 0, 0, float::nan, 1 }.is_valid(), false);
}
