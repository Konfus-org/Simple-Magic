<* A frame: its delta and the time it banks for the fixed steps. *>
module magic::tests::chrono;
import magic;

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
