<* Watching the files of loaded gems, to reload the ones that change. *>
module magic::gems;
import magic;

const Millis WATCH_POLL_INTERVAL @private = 250;

const Millis WATCH_SETTLE_TIME @private = 250;

<*
 Polls the files of the loaded gems and reloads any that changed. A change is
 only acted on once the file has stayed the same for `settle_time`, so a
 build still writing the file is left to finish.
*>
struct Watcher
{
    bool enabled;
    Millis poll_interval;
    Millis settle_time;
    Millis next_poll;
    ModifiedTimeFn clock; // What the stamps in hand were taken with.
}

<* What the watcher last saw of one file. *>
struct FileWatch @private
{
    long seen;            // The stamp of the file the gem was loaded from.
    long changed;         // A newer stamp, waiting to settle; 0 if none.
    Millis changed_since; // When `changed` was first seen.
}

<*
 Reload every gem whose file changed and has settled, at most every
 `poll_interval`. A gem that needs a warm reload ends the pass: the whole app
 reloads at the end of the frame.

 @param [&inout] self
 @param [&inout] gems
*>
fn void Watcher.update(&self, Loader* gems, Millis now)
{
    if (!self.enabled || now < self.next_poll) return;
    self.next_poll = now + self.poll_interval;

    // Stamps from different clocks do not compare: a platform gem's may be
    // finer than the standard library's seconds. Whenever the clock changes
    // (the first poll included), what the files are now is the baseline.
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
        long stamp = platform.modified_time(gem.path);
        if (!settled_change(&gem.watch, stamp, now, self.settle_time)) continue;
        gems.owner.log.info("Gem file '%s' changed.", gem.path);
        if (gem.reload() == WARM) return;
    }
}

module magic::gems @private;
import magic;

<*
 True once the file's stamp has moved on from what was loaded and then held
 still for `settle_time`. A missing file (stamp 0) is a build mid-write.

 @param [&inout] self
*>
fn bool settled_change(FileWatch* self, long stamp, Millis now, Millis settle_time)
{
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
