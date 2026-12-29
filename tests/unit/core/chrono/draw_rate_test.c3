<* The rate of the drawn frames. *>
module magic::tests::chrono;
import magic;

// --- Public API ---

fn void the_draw_rate_is_new_after_a_full_period() @test
{
    chrono::DrawRate rate;

    test::eq(rate.update(1000), false);
    test::eq(rate.update(1999), false);
    test::eq(rate.update(2000), true);
    test::eq(rate.update(2001), false);
}

fn void the_draw_rate_is_the_drawn_frames_in_one_second() @test
{
    chrono::DrawRate rate;
    rate.update(1000);
    for (int i; i < 90; i++) rate.add();

    rate.update(2500);

    test::eq(rate.per_second, 60.0);
}

fn void the_draw_rate_is_zero_when_nothing_is_drawn() @test
{
    chrono::DrawRate rate;
    rate.update(1000);
    rate.add();
    rate.update(2000);

    rate.update(3000);

    test::eq(rate.per_second, 0.0);
}

fn void the_frame_that_starts_the_first_period_is_not_in_it() @test
{
    chrono::DrawRate rate;
    rate.add();
    rate.update(1000);
    rate.add();

    rate.update(2000);

    test::eq(rate.per_second, 1.0);
}
