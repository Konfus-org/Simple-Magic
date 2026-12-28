<* A frame: its delta and the time it banks for the fixed steps. *>
module magic::tests::chrono;
import magic;

// --- Public API ---

fn void the_first_frame_has_no_delta() @test
{
    chrono::Frame frame;

    frame.next(5000);

    test::eq(frame.dt, 0.0);
}

fn void a_frames_delta_is_the_time_since_the_last() @test
{
    chrono::Frame frame;
    frame.next(1000);

    frame.next(1016);

    test::eq(frame.dt, 16.0);
}

fn void every_frame_adds_its_delta_to_the_accumulator() @test
{
    chrono::Frame frame;
    frame.next(1000);
    frame.next(1016);

    frame.next(1040);

    test::eq(frame.accumulator, 40.0);
}

fn void time_taken_from_the_accumulator_is_not_added_back() @test
{
    chrono::Frame frame;
    frame.next(1000);
    frame.next(1016);
    frame.accumulator -= 10;

    frame.next(1020);

    test::eq(frame.accumulator, 10.0);
}

fn void a_very_long_frame_adds_no_more_than_the_catch_up_limit() @test
{
    chrono::Frame frame;
    frame.next(1000);

    frame.next(61_000);

    test::eq(frame.accumulator, chrono::MAX_CATCH_UP);
    test::eq(frame.dt, 60_000.0);
}

fn void the_rate_is_the_number_of_frames_in_one_second() @test
{
    chrono::Frame frame;
    frame.next(1000);

    frame.next(1016);

    test::eq(frame.rate(), 62.5);
}

fn void one_long_frame_changes_the_rate_only_a_little() @test
{
    chrono::Frame frame;
    frame.next(1000);
    frame.next(1010);

    frame.next(1110); // The mean goes from 10 to 14.5 milliseconds.

    test::gt(frame.rate(), 60.0);
}
