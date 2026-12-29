<* The watcher: it reloads a gem when the file of the gem changes. *>
module magic::gems;
import magic;

// --- Constants and faults ---

const chrono::Millis WATCH_POLL_INTERVAL @private = 250;

const chrono::Millis WATCH_SETTLE_TIME @private = 250;

// --- Types ---

<* The state of the poll of the gem files. *>
struct Watcher
{
    chrono::Millis poll_interval;
    chrono::Millis settle_time; // A file must stay the same for this time, so that a build can complete its write.
    chrono::Millis next_poll;
    platform::ModifiedTimeFn clock; // The function that gave the stamps that the gems hold.
    bool enabled;
}

<* The stamps of one gem file. *>
struct FileWatch @private
{
    chrono::Nanos seen; // The stamp of the file that the gem loaded from.
    chrono::Nanos changed; // A newer stamp that has not settled. 0 if there is none.
    chrono::Millis changed_since; // The time of the first poll that gave `changed`.
}

// --- Public API ---

<*
 Reloads each gem whose file changed and settled, one time in each `poll_interval`.

 @param [&inout] self
 @param [&inout] app
*>
fn void Watcher.update(&self, app::Application* app, chrono::Millis now)
{
    if (!self.enabled || now < self.next_poll) return;
    self.next_poll = now + self.poll_interval;

    // Stamps from two functions do not compare, because a platform gem can give finer stamps than the default.
    // When the function changes, the stamps of the files now are the baseline.
    platform::FileSystem* files = &app.files;
    if (files.api.modified_time != self.clock)
    {
        self.clock = files.api.modified_time;
        foreach (gem : app.gems.loaded)
        {
            gem.watch = { .seen = files.modified_time(gem.path) };
        }
        return;
    }

    // Not a foreach, because a hook of the gem that reloads can load or unload a different gem.
    for (sz i; i < app.gems.loaded.len(); i++)
    {
        gems::Gem* gem = app.gems.loaded[i];
        chrono::Nanos stamp = files.modified_time(gem.path);
        if (!gem.watch.has_settled(stamp, now, self.settle_time)) continue;
        app.log.info("Gem file '%s' changed.", gem.path);
        // A warm reload reloads all the gems at the end of the frame.
        if (gem.reload() == WARM) return;
    }
}

// --- Private API ---

module magic::gems @private;
import magic;

<*
 Says if the stamp of the file changed and then stayed the same for `settle_time`.

 @param [&inout] self
*>
fn bool FileWatch.has_settled(&self, chrono::Nanos stamp, chrono::Millis now, chrono::Millis settle_time)
{
    // A stamp of 0 is a file that a build is writing.
    if (!stamp || stamp == self.seen)
    {
        self.changed = 0;
        return false;
    }

    if (stamp != self.changed)
    {
        self.changed = stamp;
        self.changed_since = now;
        return false;
    }

    if (now - self.changed_since < settle_time) return false;
    self.seen = stamp;
    self.changed = 0;
    return true;
}
