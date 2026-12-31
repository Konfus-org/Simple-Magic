<* The threads of an app, and the functions that a platform gem can replace. *>
module magic::platform;
import magic;

// --- Constants and faults ---

const platform::ThreadsApi THREADS_DEFAULTS = {
    .try_start = &std_try_start_thread,
    .try_join = &std_try_join_thread,
};

<* The OS gives no more threads. *>
excuse THREAD_NOT_STARTED;

<* The thread did not start, or `try_join` already ran for it. *>
excuse THREAD_NOT_JOINED;

// --- Types ---

<*
 The functions of the threads. A gem that replaces them must have the reload `WARM`, and no thread can run when it loads
 or unloads, because the implementation that started a thread must also join it.
*>
struct ThreadsApi
{
    platform::StartThreadFn try_start; // Calls `thread.run(thread.data)` on a new thread.
    platform::JoinThreadFn try_join;
}

<* What starts the threads of the app. *>
struct Threads
{
    platform::ThreadsApi api;
    void* backend; // The data of the implementation.
    Allocator allocator;
}

<* One thread. It must stay at its place in memory from `try_start` to `try_join`. *>
struct Thread
{
    platform::RunFn run;
    void* data; // Not owned.
    void* handle; // The thread of the implementation, which owns it. Null if there is nothing to join.
}

<* The function of a thread, with no type. `Threads.try_start` makes it. *>
alias RunFn = fn void(void* data);

<* The type that `Threads.try_start` checks `run` against. *>
alias TypedRunFn <Data> = fn void(Data* data);

<*
 @param [&inout] threads
 @param [&inout] thread
 @return? platform::THREAD_NOT_STARTED
*>
alias StartThreadFn = fn void?(platform::Threads* threads, platform::Thread* thread);

<*
 @param [&inout] threads
 @param [&inout] thread
 @return? platform::THREAD_NOT_JOINED
*>
alias JoinThreadFn = fn void?(platform::Threads* threads, platform::Thread* thread);

// --- Public API ---

<* @param [&inout] self *>
fn void Threads.init(&self, Allocator allocator)
{
    self.allocator = allocator;
}

<*
 Calls `run(data)` on a new thread.

     fn void count_blocks(Blocks* blocks) { ... }

     platform::Thread worker;
     app.threads.try_start(&worker, &count_blocks, &blocks)!;
     defer (void)app.threads.try_join(&worker);

 `run` can use an allocator of the ledger that the caller got for it. It must not use a different part of the app, such
 as the log or the events, because they are not safe for threads.
 If `run` needs `tmem` or `@pool`, put its body in `@pool_init(mem, 65536) { ... };`, because C3 makes the temporary
 allocator only for the main thread.

 @param [&inout] self
 @param [&inout] thread
 @param run : "a function that takes `data`"
 @param data : "a pointer that must stay in memory until `try_join`"
 @return? platform::THREAD_NOT_STARTED
*>
macro void? Threads.try_start(&self, platform::Thread* thread, run, data)
{
    platform::TypedRunFn{$Typeof(*data)} typed = run;
    *thread = { .run = (platform::RunFn)typed, .data = data };
    return self.api.try_start(self, thread);
}

<*
 Waits until the function of the thread returns. Call it one time for each thread that started.

 @param [&inout] self
 @param [&inout] thread
 @return? platform::THREAD_NOT_JOINED
*>
fn void? Threads.try_join(&self, platform::Thread* thread) => self.api.try_join(self, thread);

// --- Private API ---

module magic::platform @private;
import std::thread, magic;

<*
 @param [&inout] threads
 @param [&inout] thread
 @return? platform::THREAD_NOT_STARTED
*>
fn void? std_try_start_thread(platform::Threads* threads, platform::Thread* thread)
{
    // On the heap, because POSIX reads it from the new thread, and its size is different on each OS.
    std::thread::Thread* native = alloc::new(threads.allocator, std::thread::Thread);
    if (catch native.create(&std_run_thread, thread))
    {
        alloc::free(threads.allocator, native);
        return platform::THREAD_NOT_STARTED~;
    }
    thread.handle = native;
}

<*
 @param [&inout] threads
 @param [&inout] thread
 @return? platform::THREAD_NOT_JOINED
*>
fn void? std_try_join_thread(platform::Threads* threads, platform::Thread* thread)
{
    if (!thread.handle) return platform::THREAD_NOT_JOINED~;
    std::thread::Thread* native = thread.handle;
    if (catch native.join()) return platform::THREAD_NOT_JOINED~;
    alloc::free(threads.allocator, native);
    thread.handle = null;
}

<* @param [&in] thread : "a `platform::Thread`" *>
fn int std_run_thread(void* thread)
{
    platform::Thread* started = thread;
    started.run(started.data);
    return 0;
}
