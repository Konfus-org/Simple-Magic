<* The QA app: it runs the engine with the gems of the gem folder, and checks the run when the app exits. *>
module qa;
import magic;

// --- Constants and faults ---

const usz QA_ENTITIES = 100;

// --- Types ---

<* An allocator that is the heap with a tally on the side. *>
struct CountingAllocator (Allocator)
{
    usz allocs;
    usz frees;
}

<* A component that QA puts on entities, to use the world of the ECS gem. *>
struct Counter
{
    usz frames;
}

<* What QA asks of the world. *>
struct Counted
{
    Counter* counter; // Not owned.
}

<* What QA keeps across frames, and across warm reloads. *>
struct Qa (app::Hooks)
{
    CountingAllocator counting;
    usz events_heard;
    usz updates;
    usz fixed_updates;
    chrono::Millis stats_timer;
    usz entities_seen; // By the query of the last frame.
}

// --- Public API ---

fn int main(String[] args)
{
    Qa qa;
    app::Application app;
    return app.run(args, { .hooks = &qa, .backing = &qa.counting });
}

// --- Methods and internal helpers ---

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
    app.log.info("QA heard on_init.");
    for (usz i; i < QA_ENTITIES; i++)
    {
        app.world.set(app.world.create(), (Counter){ .frames = 1 });
    }
    // One more, which the query of the first frame deletes.
    app.world.add(app.world.create(), Counter);
}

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
 @param [&inout] app
*>
fn void Qa.on_update(&self, app::Application* app, chrono::Millis dt) @dynamic
{
    if (self.updates == 0)
    {
        app.log.info("QA heard the first on_update, dt %f ms.", dt);
    }

    self.updates++;
    self.count_entities(app);
    self.stats_timer += dt;
    if (self.stats_timer < 1000) return;
    app.log.info("QA memory usage: %d bytes", app.memory.usage.total.live());
    app.log.info("QA frame rate: %.1f FPS", app.frame.rate());
    self.stats_timer = 0;
}

<*
 Adds a frame to each `Counter`, and deletes the entity whose counter starts at 0.

 @param [&inout] self
 @param [&inout] app
*>
fn void Qa.count_entities(&self, app::Application* app)
{
    self.entities_seen = 0;
    app.world.@each(Counted; ecs::Entity entity, Counted it)
    {
        if (!it.counter.frames)
        {
            app.world.delete(entity);
        }
        else
        {
            it.counter.frames++;
            self.entities_seen++;
        }
    };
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
        !app.gems.find("flecs") || self.entities_seen == QA_ENTITIES,
        "the world has %d entities and not %d",
        self.entities_seen,
        QA_ENTITIES
    );
    debug::@assert_true(
        &app.log,
        self.counting.allocs > 0,
        "the engine never allocated through the allocator of the config"
    );
}
