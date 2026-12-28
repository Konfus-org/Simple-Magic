<* The QA app: it runs the engine with the gems of the gem folder, and checks the run when the app exits. *>
module qa;
import std::io, magic;

<* An allocator that is the heap with a tally on the side. *>
struct CountingAllocator (Allocator)
{
    usz allocs;
    usz frees;
}

<* What QA keeps across frames, and across warm reloads. *>
struct Qa (app::Hooks)
{
    CountingAllocator counting;
    usz events_heard;
    usz updates;
    usz fixed_updates;
    chrono::Millis stats_timer;
}

<* @param [&inout] self *>
fn void*? CountingAllocator.acquire(&self, sz size, AllocInitType init_type, sz alignment) @dynamic
{
    self.allocs++;
    return mem.acquire(size, init_type, alignment);
}

<*
 @param [&inout] self
 @param [inout] ptr
*>
fn void*? CountingAllocator.resize(
    &self,
    void* ptr,
    sz new_size,
    sz alignment
) @dynamic => mem.resize(ptr, new_size, alignment);

<*
 @param [&inout] self
 @param [inout] ptr
*>
fn void CountingAllocator.release(&self, void* ptr, bool aligned) @dynamic
{
    if (ptr) self.frees++;
    mem.release(ptr, aligned);
}

<*
 @param [&inout] self
 @param [&inout] app
*>
fn void Qa.on_init(&self, app::Application* app) @dynamic
{
    // Allowed only while nothing is allocated: before the first allocation, and
    // again on a warm reload, which frees everything before it comes back here.
    // Called outside the assertion: @assert_true compiles away entirely in release builds.
    bool installed = app.memory.use_backing(&self.counting);
    debug::@assert_true(&app.log, installed, "the QA allocator was refused");
    app.log.info("QA heard on_init (warm reloads so far: %d).", app.warm_reloads);
}

<*
 @param [&in] self
 @param [&in] app
*>
fn void Qa.on_start(&self, app::Application* app) @dynamic => app.log.info("QA heard on_start.");

<*
 @param [&inout] self
 @param [&in] app
 @param [in] sender
 @param [&in] evt
*>
fn void Qa.on_event(&self, app::Application* app, void* sender, events::Event* evt) @dynamic
{
    self.events_heard++;
    switch (evt.code)
    {
        case WINDOW_RESIZED:
            app.log.info("QA heard %s: %d x %d", evt.code, evt.data.resize.size.width, evt.data.resize.size.height);
        case INPUT_PRESSED:
        case INPUT_RELEASED:
            app.log.info("QA heard %s: key %s, button %s", evt.code, evt.data.press.key, evt.data.press.button);
        case INPUT_DEVICE_CONNECTED:
        case INPUT_DEVICE_DISCONNECTED:
            app.log.info("QA heard %s: %s", evt.code, evt.data.device.kind);
        case INPUT_MOUSE_MOVED:
            // Trace: the mouse fires many of these a frame.
            events::MouseMove move = evt.data.move;
            app.log.trace(
                "QA heard %s: %.1f, %.1f (moved %.1f, %.1f)",
                evt.code,
                move.x,
                move.y,
                move.delta_x,
                move.delta_y
            );
        default:
            app.log.info("QA heard %s (%d)", evt.code, evt.code.ordinal);
    }
}

<*
 @param [&inout] self
 @param [&in] app
*>
fn void Qa.on_update(&self, app::Application* app, chrono::Millis dt) @dynamic
{
    if (self.updates == 0) app.log.info("QA heard the first on_update, dt %f ms.", dt);
    self.updates++;
    self.stats_timer += dt;
    if (self.stats_timer < 1000) return;
    app.log.info("QA memory usage: %d bytes", app.memory.usage.total.live());
    self.stats_timer = 0;
}

<*
 @param [&inout] self
 @param [&in] app
*>
fn void Qa.on_fixed_update(&self, app::Application* app, chrono::Millis fixed_dt) @dynamic => self.fixed_updates++;

<*
 @param [&in] self
 @param [&in] app
*>
fn void Qa.on_exit(&self, app::Application* app) @dynamic
{
    app.log.info(
        "QA heard on_exit after %d updates, %d fixed updates and %d events.",
        self.updates,
        self.fixed_updates,
        self.events_heard
    );
    app.log.info(
        "QA saw %d allocations and %d frees through its own allocator.",
        self.counting.allocs,
        self.counting.frees
    );
    debug::@assert_true(&app.log, self.updates > 0, "the loop never reached on_update");
    debug::@assert_true(
        &app.log,
        app.headless || self.events_heard > 0,
        "the platform's events never reached on_event"
    );
    debug::@assert_true(
        &app.log,
        self.counting.allocs > 0,
        "the engine never allocated through the allocator on_init installed"
    );
}

fn int main(String[] args)
{
    Qa qa;
    app::Application app;
    return app.run(args, &qa);
}
