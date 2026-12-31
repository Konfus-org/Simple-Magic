<* The watches of a `FileSystem`: a function runs after a file changed, or after a file in a folder did. *>
module magic::platform;
import std::collections::list, std::collections::map, magic;

// --- Constants and faults ---

$featdef MAGIC_HOT_RELOAD_GEMS;

<*
 True if a gem or an asset reloads when its file changes: with the compiler checks, or with the flag. A gem then loads
 from a copy, so that a build can write its file.
*>
const bool HOT_RELOAD = env::COMPILER_SAFE_MODE || $feat(MAGIC_HOT_RELOAD_GEMS);

const chrono::Millis WATCH_INTERVAL @private = 250;

const chrono::Millis WATCH_SETTLE_TIME @private = 250;

// --- Types ---

<* What happened to a file. *>
enum FileChange
{
    ADDED,
    CHANGED,
    REMOVED,
}

<* The watches, and the time stamp of each file that they need. *>
struct FileWatcher
{
    Allocator allocator;
    List{platform::FileWatch} watches;
    List{platform::WatchedPlace} places; // Each one is there one time, also if two watches need it.
    HashMap{String, platform::WatchedFile} files; // By path. It has its own copy of each path.
    platform::StatDirFn clock; // The function that gave the stamps.
    chrono::Millis interval; // The least time between two looks at one place.
    chrono::Millis settle_time; // A file must stay the same for this time, so that a program can complete its write.
    chrono::Millis next_round;
    sz next_place; // The one that the next update looks at.
    ulong added; // The number of watches that were added, which is the number of the last one.
    ulong looks; // The number of places that the updates looked at.
}

<* One call of `FileSystem.watch`. *>
struct FileWatch @private
{
    String path; // Owned.
    void* listener;
    platform::FileHook hook;
    bool is_folder;
    ulong number; // A later watch has a larger one.
}

<* One file, or one folder without the folders in it. An update looks at one place. *>
struct WatchedPlace @private
{
    String path; // Owned.
    bool is_folder;
}

<* The stamps of one file. *>
struct WatchedFile @private
{
    chrono::Nanos seen; // The stamp of the last change that the listeners know. 0 for no file.
    chrono::Nanos changed; // The stamp that has not settled, if `is_changing`. 0 for no file.
    chrono::Millis changed_since; // The time of the first look that gave `changed`.
    ulong look; // The last look that found the file.
    bool is_changing;
}

<* A change to give to the listeners. *>
struct SettledFile @private
{
    String path; // Not owned.
    platform::FileChange change;
}

<*
 @param [&inout] listener : "the value that the hook was registered with"
 @param path : "the file; the text is not there after the hook returns"
*>
alias FileListenerHook <Listener> = fn void(Listener* listener, String path, platform::FileChange change);

<*
 A `FileListenerHook` with no type, because one list holds the hooks of all the listeners. `FileSystem.watch` makes it.

 @param [&inout] listener
*>
alias FileHook = fn void(void* listener, String path, platform::FileChange change);

// --- Public API ---

<*
 Gives the files the memory that a watch needs. A `FileSystem` with no watch needs no `init`.

 @param [&inout] self
*>
fn void FileSystem.init(&self, Allocator allocator)
{
    self.watcher = {
        .allocator = allocator,
        .interval = WATCH_INTERVAL,
        .settle_time = WATCH_SETTLE_TIME,
    };
    self.watcher.watches.init(allocator, 0);
    self.watcher.places.init(allocator, 0);
    self.watcher.files.init(allocator);
}

<*
 Removes each watch.

 @param [&inout] self
*>
fn void FileSystem.free(&self)
{
    platform::FileWatcher* watcher = &self.watcher;
    foreach (watch : watcher.watches) watch.path.free(watcher.allocator);
    foreach (place : watcher.places) place.path.free(watcher.allocator);
    watcher.watches.free();
    watcher.places.free();
    watcher.files.free();
    *watcher = {};
}

<*
 Runs `hook` after each change of the file `path`. If `path` is a folder, which must be there, `hook` runs for each file
 in it and below it. A file that is gone for less than the settle time gives CHANGED, because a program can delete a
 file before it writes it again. After a longer time, it gives REMOVED and then ADDED.

     fn void Game.on_config_changed(&self, String path, platform::FileChange change) { ... }

     app.files.watch("game.json", &game, &Game.on_config_changed);

 The hooks run at the end of the frame. A gem calls `Gem.watch`.

 @param [&inout] self
 @param listener : "given to the hook with each change; must stay in memory until `unwatch`"
 @param hook : "a `platform::FileListenerHook` for the type of `listener`"
*>
macro void FileSystem.watch(&self, String path, listener, hook)
{
    self.add_watch(path, listener, platform::untyped_file_hook(listener, hook));
}

<*
 Removes one watch. Give it the same arguments as `watch`.

 @param [&inout] self
*>
macro void FileSystem.unwatch(&self, String path, listener, hook)
{
    self.remove_watch(path, listener, platform::untyped_file_hook(listener, hook));
}

<* Gives `hook` no type, after the compiler made sure that it takes `listener`. *>
macro platform::FileHook untyped_file_hook(listener, hook)
{
    platform::FileListenerHook{$Typeof(*listener)} typed = hook;
    return (platform::FileHook)typed;
}

<*
 Does the work of `watch` for a listener with no type.

 @param [&inout] self
 @param [in] listener
 @return "the copy of the path that the watch has, which is there until the watch goes; not owned"
 @require self.watcher.watches.is_initialized() : "call `init` before the first watch"
*>
fn String FileSystem.add_watch(&self, String path, void* listener, platform::FileHook hook)
{
    platform::FileWatcher* watcher = &self.watcher;
    platform::FileWatch watch = {
        .path = path.copy(watcher.allocator),
        .listener = listener,
        .hook = hook,
        .is_folder = self.has_dir(path),
        .number = ++watcher.added,
    };
    watcher.watches.push(watch);
    if (!watcher.clock) watcher.clock = self.api.stat_dir;
    sz first = watcher.places.len();
    watcher.add_place(path, watch.is_folder);
    self.learn_places(first);
    return watch.path;
}

<*
 Does the work of `unwatch` for a listener with no type.

 @param [&inout] self
 @param [in] listener
*>
fn void FileSystem.remove_watch(&self, String path, void* listener, platform::FileHook hook) => @pool()
{
    platform::FileWatcher* watcher = &self.watcher;
    // From the last one, because a gem removes its watches in that order and two can be equal.
    foreach_r (i, watch : watcher.watches)
    {
        if (watch.path != path || watch.listener != listener || watch.hook != hook) continue;
        watcher.watches.remove_at(i);
        watch.path.free(watcher.allocator);
        break;
    }
    foreach_r (i, place : watcher.places)
    {
        if (watcher.is_needed(place.path)) continue;
        watcher.places.remove_at(i);
        place.path.free(watcher.allocator);
    }
    foreach (file : watcher.files.tkeys()) if (!watcher.is_needed(file)) watcher.files.remove(file);
}

<*
 Looks at the next place, and runs the hooks of each file there that changed and settled. The app calls it at the end of
 each frame, because a hook can free an asset or close a library.

 @param [&inout] self
*>
fn void FileSystem.update(&self, chrono::Millis now)
{
    platform::FileWatcher* watcher = &self.watcher;
    // Stamps from two functions do not compare, because a platform gem can give finer stamps than the default.
    if (watcher.clock != self.api.stat_dir)
    {
        watcher.clock = self.api.stat_dir;
        watcher.files.clear();
        self.learn_places(0);
    }
    if (watcher.next_place == 0)
    {
        if (now < watcher.next_round) return;
        watcher.next_round = now + watcher.interval;
    }
    // One place for each frame, so that an app with thousands of files has no long frame.
    if (watcher.next_place < watcher.places.len()) self.check_place(watcher.places[watcher.next_place++], now);
    if (watcher.next_place >= watcher.places.len()) watcher.next_place = 0;
}

// --- Private API ---

module magic::platform @private;
import std::collections::list, std::collections::map, magic;

<*
 Adds a place that `update` looks at. Its files are new to the listeners until `learn_places` runs.

 @param [&inout] self
*>
fn void FileWatcher.add_place(&self, String path, bool is_folder)
{
    foreach (&place : self.places) if (place.path == path) return;
    self.places.push({ path.copy(self.allocator), is_folder });
}

<*
 Keeps the stamp of each file that the watcher does not know, in the places from `first` on and in the folders below
 them. Such a file is not a change.

 @param [&inout] self
*>
fn void FileSystem.learn_places(&self, sz first) => @pool()
{
    platform::FileWatcher* watcher = &self.watcher;
    for (sz i = first; i < watcher.places.len(); i++) // The list grows with each folder that the loop finds.
    {
        foreach (file : self.files_of(watcher.places[i]))
        {
            if (!watcher.files.has_key(file.name)) watcher.files.set(file.name, { .seen = file.modified });
        }
    }
}

<*
 Gives the files of a place, and adds a place for each folder in it.

 @param [&inout] self
 @return "each file with its path as its name; from the temporary allocator"
*>
fn FileStat[] FileSystem.files_of(&self, platform::WatchedPlace place)
{
    if (!place.is_folder)
    {
        FileStat[] one = mem::talloc_array(FileStat, 1);
        one[0] = { .name = place.path.tcopy(), .modified = self.modified_time(place.path) };
        return one;
    }
    FileStat[] found = self.stat_dir(tmem, place.path);
    usz count;
    foreach (file : found)
    {
        file.name = string::tformat("%s/%s", place.path, file.name);
        if (file.is_folder)
        {
            self.watcher.add_place(file.name, is_folder: true);
            continue;
        }
        found[count++] = file;
    }
    return found[:count];
}

<* @param [&inout] self *>
fn void FileSystem.check_place(&self, platform::WatchedPlace place, chrono::Millis now) => @pool()
{
    platform::FileWatcher* watcher = &self.watcher;
    List{SettledFile} settled;
    settled.tinit();
    ulong look = ++watcher.looks;
    foreach (file : self.files_of(place))
    {
        platform::WatchedFile* watched = watcher.files.get_or_create_ref(file.name);
        watched.look = look;
        platform::FileChange? change = watched.try_settle(file.modified, now, watcher.settle_time);
        if (try change) settled.push({ file.name, change });
    }
    List{String} unknown;
    unknown.tinit();
    watcher.files.@each_entry(; entry)
    {
        platform::WatchedFile* watched = &entry.value;
        if (watched.look != look && place.has(entry.key))
        {
            platform::FileChange? change = watched.try_settle(0, now, watcher.settle_time);
            if (try change) settled.push({ entry.key.tcopy(), change });
            if (!watched.seen) unknown.push(entry.key.tcopy());
        }
    };
    // Such as the copy of a gem, which gets a new name each time.
    foreach (path : unknown) watcher.files.remove(path);
    // After the loops, because a hook can add and remove watches.
    foreach (file : settled) watcher.report(file);
}

<*
 Says if the file is directly in the folder. A place that is one file always finds it.

 @param [&in] self
*>
fn bool WatchedPlace.has(&self, String path)
{
    return self.is_folder && path.len > self.path.len && path.starts_with(self.path)
        && (path.rindex_of_char('/') ?? -1) == self.path.len;
}

<*
 Runs the hook of each watch that has the file, but not of one that a hook adds here.

 @param [&inout] self
*>
fn void FileWatcher.report(&self, SettledFile file)
{
    ulong last = self.added;
    ulong number;
    while (try watch = self.next_watch(file.path, number))
    {
        if (watch.number > last) return;
        number = watch.number;
        watch.hook(watch.listener, file.path, file.change);
    }
}

<*
 Gives the first watch after `number` that has the file. By number and not by index, because a hook can remove watches.

 @param [&in] self
 @return? NOT_FOUND
*>
fn platform::FileWatch? FileWatcher.next_watch(&self, String path, ulong number)
{
    foreach (watch : self.watches) if (watch.number > number && watch.has(path)) return watch;
    return NOT_FOUND~;
}

<*
 Gives the change of the file after its stamp stayed the same for `settle_time`.

 @param [&inout] self
 @param stamp : "0 if there is no file"
 @return? NOT_FOUND : "nothing changed, or the change can go on"
*>
fn platform::FileChange? WatchedFile.try_settle(
    &self,
    chrono::Nanos stamp,
    chrono::Millis now,
    chrono::Millis settle_time
)
{
    if (stamp == self.seen)
    {
        self.is_changing = false;
        return NOT_FOUND~;
    }
    if (!self.is_changing || stamp != self.changed)
    {
        self.is_changing = true;
        self.changed = stamp;
        self.changed_since = now;
        return NOT_FOUND~;
    }
    if (now - self.changed_since < settle_time) return NOT_FOUND~;

    platform::FileChange change = !self.seen ? ADDED : !stamp ? REMOVED : CHANGED;
    self.seen = stamp;
    self.is_changing = false;
    return change;
}

<*
 Says if a watch needs the path.

 @param [&in] self
*>
fn bool FileWatcher.is_needed(&self, String path)
{
    foreach (&watch : self.watches) if (watch.has(path)) return true;
    return false;
}

<*
 Says if the watch is for `path`, or for a folder above it.

 @param [&in] self
*>
fn bool FileWatch.has(&self, String path)
{
    if (path == self.path) return true;
    return self.is_folder && path.len > self.path.len && path[self.path.len] == '/' && path.starts_with(self.path);
}
