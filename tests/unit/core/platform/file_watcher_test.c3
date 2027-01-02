<* Tests of the watches of a `FileSystem`: when a hook runs, and for which files. *>
module magic::tests::platform;
import std::collections::list, magic;

// --- Constants and faults ---

const FakeFile[] TWO_FILES = { { "a.txt", "" }, { "b.txt", "" } };

// --- Types ---

<* A listener that keeps the path of each change. *>
struct Watching
{
    Heard changes;
    platform::FileSystem* files; // Not owned.
}

// --- Public API ---

fn void watch_calls_the_hook_once_the_file_settles() @test
{
    @with_watched("Assets/a.txt"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        update_at(files, { 0 });
        machine.file_stamps[0] = 2;

        update_at(files, { 250 });
        test::eq(watching.changes.len(), 0);
        update_at(files, { 500, 750, 1000 });

        test::eq(watching.changes.len(), 1);
        test::eq(watching.changes.at(0), "CHANGED Assets/a.txt");
    };
}

fn void a_file_that_does_not_change_gives_no_call() @test
{
    @with_watched("Assets"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        update_at(files, { 0, 250, 500, 750 });

        test::eq(watching.changes.len(), 0);
    };
}

fn void a_watch_of_one_file_does_not_hear_the_others() @test
{
    @with_watched("Assets/a.txt"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        machine.file_stamps[1] = 2;

        update_at(files, { 0, 250, 500 });

        test::eq(watching.changes.len(), 0);
    };
}

fn void a_watch_of_a_folder_hears_each_file_in_it() @test
{
    @with_watched("Assets"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        machine.file_stamps[0] = 2;
        machine.file_stamps[1] = 2;

        update_at(files, { 0, 250, 500 });

        test::eq(watching.changes.count("Assets/a.txt"), 1);
        test::eq(watching.changes.count("Assets/b.txt"), 1);
    };
}

fn void a_watch_of_a_folder_hears_a_new_file() @test
{
    @with_watched("Assets"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        update_at(files, { 0 });
        machine.files[2] = { "new.txt", "" };

        update_at(files, { 250, 500, 750 });

        test::eq(watching.changes.len(), 1);
        test::eq(watching.changes.at(0), "ADDED Assets/new.txt");
    };
}

fn void a_change_waits_while_the_file_keeps_changing() @test
{
    @with_watched("Assets/a.txt"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        machine.file_stamps[0] = 2;
        update_at(files, { 0 });
        machine.file_stamps[0] = 3;

        update_at(files, { 250 });

        test::eq(watching.changes.len(), 0);
    };
}

fn void a_change_waits_for_the_settle_time() @test
{
    @with_watched("Assets/a.txt"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        files.watcher.settle_time = 1000; // Longer than a poll, so polling alone would not wait.
        machine.file_stamps[0] = 2;

        update_at(files, { 0, 250, 500, 750 });

        test::eq(watching.changes.len(), 0);
    };
}

fn void a_file_that_stays_gone_is_removed_one_time() @test
{
    @with_watched("Assets"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        machine.file_stamps[0] = 0;

        update_at(files, { 0 });
        test::eq(watching.changes.len(), 0);
        update_at(files, { 250, 500, 750 });

        test::eq(watching.changes.len(), 1);
        test::eq(watching.changes.at(0), "REMOVED Assets/a.txt");
    };
}

fn void a_file_with_a_new_name_is_removed_before_it_is_added() @test
{
    @with_watched("Assets"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        machine.files[0].name = "c.txt";

        update_at(files, { 0, 250 });

        test::eq(watching.changes.len(), 2);
        test::eq(watching.changes.at(0), "REMOVED Assets/a.txt");
        test::eq(watching.changes.at(1), "ADDED Assets/c.txt");
    };
}

fn void a_watch_of_one_file_hears_that_it_goes_and_comes() @test
{
    @with_watched("Assets/a.txt"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        machine.file_stamps[0] = 0;
        update_at(files, { 0, 250 });
        machine.file_stamps[0] = 1;

        update_at(files, { 500, 750 });

        test::eq(watching.changes.at(0), "REMOVED Assets/a.txt");
        test::eq(watching.changes.at(1), "ADDED Assets/a.txt");
        test::eq(watching.changes.len(), 2);
    };
}

fn void a_file_that_is_written_again_in_time_changed() @test
{
    @with_watched("Assets"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        machine.file_stamps[0] = 0;
        update_at(files, { 0 });
        machine.file_stamps[0] = 2;

        update_at(files, { 250, 500, 750 });

        test::eq(watching.changes.len(), 1);
        test::eq(watching.changes.at(0), "CHANGED Assets/a.txt");
    };
}

fn void a_file_that_is_gone_before_it_settles_leaves_no_trace() @test
{
    @with_watched("Assets"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        machine.files[2] = { "new.txt", "" };
        update_at(files, { 0 });
        test::eq(files.watcher.files.len(), 3);
        machine.files[2] = {};

        update_at(files, { 250, 500 });

        test::eq(watching.changes.len(), 0);
        test::eq(files.watcher.files.len(), 2);
    };
}

fn void a_file_back_as_it_was_is_not_a_change() @test
{
    @with_watched("Assets/a.txt"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        machine.file_stamps[0] = 2;
        update_at(files, { 0 });
        machine.file_stamps[0] = 1;

        update_at(files, { 250, 500 });

        test::eq(watching.changes.len(), 0);
    };
}

fn void update_looks_no_sooner_than_the_interval() @test
{
    @with_watched("Assets/a.txt"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        files.watcher.settle_time = 0;
        machine.file_stamps[0] = 2;

        update_at(files, { 0, 100, 200 });
        test::eq(watching.changes.len(), 0);
        update_at(files, { 250 });

        test::eq(watching.changes.len(), 1);
    };
}

fn void update_looks_at_one_place() @test
{
    @with_watched("Assets/a.txt"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        files.watch("Assets/b.txt", watching, &Watching.on_change);
        files.watcher.settle_time = 0;
        machine.file_stamps[0] = 2;
        machine.file_stamps[1] = 2;
        update_at(files, { 0, 1 });

        update_at(files, { 250 });
        test::eq(watching.changes.len(), 1);
        update_at(files, { 251 });

        test::eq(watching.changes.len(), 2);
    };
}

fn void a_second_watch_does_not_hide_a_new_file() @test
{
    @with_watched("Assets"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        machine.files[2] = { "new.txt", "" };

        files.watch("Assets", watching, &Watching.on_change);
        update_at(files, { 0, 250, 500 });

        test::eq(watching.changes.count("Assets/new.txt"), 2);
    };
}

fn void two_equal_watches_go_one_at_a_time() @test
{
    @with_watched("Assets"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        files.watch("Assets", watching, &Watching.on_change);

        files.unwatch("Assets", watching, &Watching.on_change);
        test::eq(files.watcher.watches.items.len(), 1);
        files.unwatch("Assets", watching, &Watching.on_change);

        test::eq(files.watcher.watches.items.len(), 0);
    };
}

fn void a_new_clock_is_not_a_change() @test
{
    @with_watched("Assets"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        update_at(files, { 0 });
        files.api.stat_dir = &another_clock; // As a platform gem coming up would.

        update_at(files, { 250, 500, 750 });

        test::eq(watching.changes.len(), 0);
    };
}

fn void unwatch_stops_the_calls() @test
{
    @with_watched("Assets"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        machine.file_stamps[0] = 2;

        files.unwatch("Assets", watching, &Watching.on_change);
        update_at(files, { 0, 250, 500 });

        test::eq(watching.changes.len(), 0);
        test::eq(files.watcher.places.len(), 0);
    };
}

fn void unwatch_keeps_the_files_of_the_other_watches() @test
{
    @with_watched("Assets"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        files.watch("Assets/a.txt", watching, &Watching.on_change);
        machine.file_stamps[0] = 2;
        machine.file_stamps[1] = 2; // Only the watch of the folder has this file.

        files.unwatch("Assets", watching, &Watching.on_change);
        update_at(files, { 0, 250, 500 });

        test::eq(watching.changes.len(), 1);
        test::eq(watching.changes.count("Assets/a.txt"), 1);
    };
}

fn void a_hook_can_remove_its_own_watch() @test
{
    @with_watched("Assets/b.txt"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        files.unwatch("Assets/b.txt", watching, &Watching.on_change);
        files.watch("Assets/a.txt", watching, &Watching.stop);
        files.watch("Assets/a.txt", watching, &Watching.on_change);
        machine.file_stamps[0] = 2;

        update_at(files, { 0, 250, 500 });

        test::eq(files.watcher.watches.items.len(), 1);
        test::eq(watching.changes.len(), 1);
    };
}

fn void a_file_in_a_folder_below_the_watch_is_not_gone() @test
{
    support::@with_machine(; Machine* machine)
    {
        platform::FileSystem files = { .api = support::FILES, .backend = machine };
        files.api.stat_dir = &stat_two_folders;
        files.init(mem);
        defer files.free();
        Watching watching = { .files = &files };
        watching.changes.init();
        defer watching.changes.free();
        files.watch("Assets", &watching, &Watching.on_change);

        update_at(&files, { 0, 1, 250, 251, 500, 501, 750, 751 });

        test::eq(watching.changes.len(), 0);
        test::eq(files.watcher.files.len(), 2);
    };
}

fn void a_change_that_comes_back_waits_again() @test
{
    @with_watched("Assets"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        machine.file_stamps[0] = 2;
        update_at(files, { 0 });
        machine.file_stamps[0] = 1;
        update_at(files, { 250 });
        machine.file_stamps[0] = 2;

        update_at(files, { 500 });
        test::eq(watching.changes.len(), 0);
        update_at(files, { 750 });

        test::eq(watching.changes.len(), 1);
    };
}

fn void the_settle_time_starts_at_the_change() @test
{
    @with_watched("Assets/a.txt"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        files.watcher.settle_time = 1000;
        machine.file_stamps[0] = 2;

        update_at(files, { 10000, 10250, 10500, 10750 });
        test::eq(watching.changes.len(), 0);
        update_at(files, { 11000 });

        test::eq(watching.changes.len(), 1);
    };
}

fn void the_last_unwatch_forgets_the_files() @test
{
    @with_watched("Assets"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        test::eq(files.watcher.files.len(), 2);

        files.unwatch("Assets", watching, &Watching.stop); // A different hook.
        test::eq(files.watcher.files.len(), 2);
        files.unwatch("Assets", watching, &Watching.on_change);

        test::eq(files.watcher.files.len(), 0);
        test::eq(files.watcher.watches.items.len(), 0);
    };
}

fn void a_watch_does_not_hear_a_folder_whose_name_starts_with_its_name() @test
{
    @with_watched("Assets"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        Watching other = { .files = files };
        other.changes.init();
        defer other.changes.free();
        files.watch("Asset", &other, &Watching.on_change);
        machine.file_stamps[0] = 2;

        update_at(files, { 0, 1, 250, 251, 500, 501, 750, 751 });

        test::eq(watching.changes.len(), 1);
        test::eq(other.changes.len(), 0);
    };
}

fn void a_hook_that_adds_its_watch_again_runs_one_time() @test
{
    @with_watched("Assets/b.txt"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        files.watch("Assets/a.txt", watching, &Watching.start_again);
        machine.file_stamps[0] = 2;

        update_at(files, { 0, 1, 250, 251, 500, 501 });

        test::eq(watching.changes.len(), 1);
    };
}

fn void a_hook_that_removes_two_watches_keeps_the_others() @test
{
    @with_watched("Assets/b.txt"; platform::FileSystem* files, Machine* machine, Watching* watching)
    {
        Watching other = { .files = files };
        other.changes.init();
        defer other.changes.free();
        files.watch("Assets/a.txt", &other, &Watching.on_change);
        files.watch("Assets/a.txt", &other, &Watching.stop_both);
        files.watch("Assets/a.txt", watching, &Watching.on_change);
        machine.file_stamps[0] = 2;

        update_at(files, { 0, 1, 250, 251, 500, 501 });

        test::eq(watching.changes.len(), 1);
    };
}

// --- Private API ---

<* Runs the body with the files of a machine that holds `TWO_FILES`, and a watch of `path`. *>
macro @with_watched(String path; @body(platform::FileSystem* files, Machine* machine, Watching* watching))
{
    support::@with_machine(files: TWO_FILES; Machine* machine)
    {
        platform::FileSystem files = { .api = support::FILES, .backend = machine };
        files.init(mem);
        defer files.free();
        Watching watching = { .files = &files };
        watching.changes.init();
        defer watching.changes.free();
        files.watch(path, &watching, &Watching.on_change);
        @body(&files, machine, &watching);
    };
}

<*
 @param [&inout] files
 @param [in] times
*>
fn void update_at(platform::FileSystem* files, chrono::Millis[] times)
{
    foreach (now : times) files.update(now);
}

<* @param [&inout] self *>
fn void Watching.on_change(&self, String path, platform::FileChange change) => @pool()
{
    self.changes.add(string::tformat("%s %s", change, path));
}

<* @param [&inout] self *>
fn void Watching.stop(&self, String path, platform::FileChange change)
{
    self.files.unwatch("Assets/a.txt", self, &Watching.stop);
}

<*
 Gives stamps that the first function does not give.

 @param [&inout] files
*>
fn FileStat[] another_clock(platform::FileSystem* files, Allocator allocator, String path)
{
    FileStat[] found = support::FILES.stat_dir(files, allocator, path);
    foreach (&file : found) file.modified += 99;
    return found;
}

<*
 Gives the file `a.txt` in the folder `Assets`, and `b.txt` in the folder `sub` below it.

 @param [&inout] files
*>
fn FileStat[] stat_two_folders(platform::FileSystem* files, Allocator allocator, String path)
{
    FileStat[] found = alloc::new_array(allocator, FileStat, 2);
    if (path == "Assets")
    {
        found[0] = { "sub".copy(allocator), 0, true };
        found[1] = { "a.txt".copy(allocator), 1, false };
        return found;
    }
    found[0] = { "b.txt".copy(allocator), 1, false };
    return found[:1];
}

<* @param [&inout] self *>
fn void Watching.start_again(&self, String path, platform::FileChange change)
{
    self.on_change(path, change);
    if (self.changes.len() > 50) return; // So that a fault does not run for ever.
    self.files.unwatch("Assets/a.txt", self, &Watching.start_again);
    self.files.watch("Assets/a.txt", self, &Watching.start_again);
}

<* @param [&inout] self *>
fn void Watching.stop_both(&self, String path, platform::FileChange change)
{
    self.files.unwatch("Assets/a.txt", self, &Watching.stop_both);
    self.files.unwatch("Assets/a.txt", self, &Watching.on_change);
}
