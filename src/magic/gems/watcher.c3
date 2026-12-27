<* The watcher: it reloads a gem when the file of the gem changes. *>
module magic::gems;
import magic;

const Millis WATCH_POLL_INTERVAL @private = 250;

const Millis WATCH_SETTLE_TIME @private = 250;

<* The state of the poll of the gem files. *>
struct Watcher
{
    bool enabled;
    Millis poll_interval;
    Millis settle_time;   // A file must stay the same for this time, so that a build can complete its write.
    Millis next_poll;
    ModifiedTimeFn clock; // The function that gave the stamps that the gems hold.
}

<* The stamps of one gem file. *>
struct FileWatch @private
{
    Nanos seen;           // The stamp of the file that the gem loaded from.
    Nanos changed;        // A newer stamp that has not settled. 0 if there is none.
    Millis changed_since; // The time of the first poll that gave `changed`.
}

<*
 Reloads each gem whose file changed and settled, one time in each `poll_interval`.

 @param [&inout] self
 @param [&inout] gems
*>
fn void Watcher.update(&self, Loader* gems, Millis now)
{
    if (!self.enabled || now < self.next_poll) return;
    self.next_poll = now + self.poll_interval;

    // Stamps from two functions do not compare, because a platform gem can give finer stamps than the default.
    // When the function changes, and on the first poll, the stamps of the files now are the baseline.
    Platform* platform = &gems.owner.platform;
    if (platform.api.modified_time != self.clock)
    {
        self.clock = platform.api.modified_time;
        foreach (gem : gems.loaded) if (gem) gem.watch = { .seen = platform.modified_time(gem.path) };
        return;
    }

    foreach (gem : gems.loaded)
    {
        if (!gem) continue;
        Nanos stamp = platform.modified_time(gem.path);
        if (!has_settled(&gem.watch, stamp, now, self.settle_time)) continue;
        gems.owner.log.info("Gem file '%s' changed.", gem.path);
        // A warm reload reloads all the gems at the end of the frame.
        if (gem.reload() == WARM) return;
    }
}

module magic::gems @private;
import magic;

<*
 Says if the stamp of the file changed and then stayed the same for `settle_time`.

 @param [&inout] self
*>
fn bool has_settled(FileWatch* self, Nanos stamp, Millis now, Millis settle_time)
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
