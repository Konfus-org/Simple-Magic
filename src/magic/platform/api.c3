<* What a platform can do: a table of function pointers a platform gem implements. *>
module magic::platform;
import std::io, magic;

<* @param [&inout] state *>
alias SetupFn = fn bool(State* state);

alias CleanupFn = fn void();

<* @param [&out] out *>
alias PollEventFn = fn bool(Event* out);

<* @param [&out] state : "the platform's window and input, as of now" *>
alias PumpFn = fn bool(State* state);

<* @param [&in] state : "the window as the app wants it" *>
alias ApplyWindowFn = fn bool(State* state);

alias SleepFn = fn void(Millis ms);

alias TimestampFn = fn Millis();

alias DateTimeFn = fn DateTime();

alias TwoPathFn = fn bool(String from, String to);

alias PathFn = fn bool(String path);

<* A stamp that changes whenever the file does, in nanoseconds; 0 if there is no such file. *>
alias ModifiedTimeFn = fn long(String path);

alias ReadDirFn = fn String[](Allocator allocator, String path, bool recursive);

<* @return? io::FILE_NOT_FOUND, file::load! : "the file did not read" *>
alias ReadFileFn = fn char[]?(Allocator allocator, String path);

struct Api
{
	SetupFn setup;
	CleanupFn cleanup;
	PollEventFn poll_event;
	PumpFn pump;
	ApplyWindowFn apply_window;
	SleepFn sleep;
	TimestampFn timestamp;
	DateTimeFn datetime;
	TwoPathFn copy_file;
	PathFn delete_file;
	TwoPathFn move_file;
	PathFn file_exists;
	PathFn dir_exists;
	ModifiedTimeFn modified_time;
	ReadDirFn read_dir;
	ReadFileFn read_file;
}

const Api DEFAULTS = {
	.setup = fn (state) => false,
	.cleanup = fn () {},
	.poll_event = fn (out) => false,
	.pump = fn (state) => false,
	.apply_window = fn (state) => false,
	.sleep = &std_sleep,
	.timestamp = &std_timestamp,
	.datetime = &std_datetime,
	.copy_file = &std_copy_file,
	.delete_file = &std_delete_file,
	.move_file = &std_move_file,
	.file_exists = fn (p) => file::is_file(p),
	.dir_exists = fn (p) => file::is_dir(p),
	.modified_time = &std_modified_time,
	.read_dir = &std_read_dir,
	.read_file = fn (allocator, p) => file::load(allocator, p),
};
