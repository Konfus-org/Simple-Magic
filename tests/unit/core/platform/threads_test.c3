<* Tests of the threads: each method calls its entry of the `ThreadsApi`, and the default starts a real thread. *>
module magic::tests::platform;
import magic;

// --- Public API ---

fn void try_start_gives_the_function_and_its_data_to_the_api() @test
{
    @with_threads(support::THREADS; platform::Threads* threads, Machine* machine)
    {
        Counter counter = { .limit = 3 };
        platform::Thread thread;

        test::eq(@ok(threads.try_start(&thread, &count_to_limit, &counter)), true);

        test::eq(machine.calls.at(0), "start_thread");
        test::eq(counter.count, 3);
    };
}

fn void try_join_calls_its_entry_of_the_api() @test
{
    @with_threads(support::THREADS; platform::Threads* threads, Machine* machine)
    {
        platform::Thread thread;

        test::eq(@ok(threads.try_join(&thread)), true);

        test::eq(machine.calls.at(0), "join_thread");
    };
}

fn void try_join_waits_for_the_end_of_the_function() @test
{
    @with_threads(platform::THREADS_DEFAULTS; platform::Threads* threads, Machine* machine)
    {
        Counter counter = { .limit = 5_000_000 };
        platform::Thread thread;
        threads.try_start(&thread, &count_to_limit, &counter)!!;

        threads.try_join(&thread)!!;

        test::eq(counter.count, 5_000_000);
    };
}

fn void a_thread_runs_while_the_caller_goes_on() @test
{
    @with_threads(platform::THREADS_DEFAULTS; platform::Threads* threads, Machine* machine)
    {
        Gate gate;
        platform::Thread thread;
        threads.try_start(&thread, &wait_at_gate, &gate)!!;

        // The thread cannot end before this line, so `try_start` did not wait for it.
        @atomic_store(gate.is_open, true);
        threads.try_join(&thread)!!;

        test::eq(gate.is_passed, true);
    };
}

fn void a_thread_joins_only_one_time() @test
{
    @with_threads(platform::THREADS_DEFAULTS; platform::Threads* threads, Machine* machine)
    {
        Counter counter;
        platform::Thread thread;
        test::@error(threads.try_join(&thread), platform::THREAD_NOT_JOINED);
        threads.try_start(&thread, &count_to_limit, &counter)!!;
        threads.try_join(&thread)!!;

        test::@error(threads.try_join(&thread), platform::THREAD_NOT_JOINED);
    };
}

fn void the_memory_of_a_thread_comes_from_the_allocator() @test
{
    memory::Ledger ledger;
    platform::Threads threads = { .api = platform::THREADS_DEFAULTS };
    threads.init(ledger.allocator(PLATFORM));
    Counter counter;
    platform::Thread thread;

    threads.try_start(&thread, &count_to_limit, &counter)!!;
    test::gt(ledger.usage_for(PLATFORM).live(), 0);
    threads.try_join(&thread)!!;

    test::eq(ledger.usage_for(PLATFORM).live(), 0);
}

// --- Private API ---

struct Counter @private
{
    int limit;
    int count;
}

struct Gate @private
{
    bool is_open;
    bool is_passed;
}

<* Runs the body with threads that have the functions `api`. *>
macro @with_threads(platform::ThreadsApi api; @body(platform::Threads* threads, Machine* machine))
{
    support::@with_machine(; Machine* machine)
    {
        platform::Threads threads = { .api = api, .backend = machine };
        threads.init(mem);
        @body(&threads, machine);
    };
}

<* @param [&inout] counter *>
fn void count_to_limit(Counter* counter)
{
    while (counter.count < counter.limit) counter.count++;
}

<* @param [&inout] gate *>
fn void wait_at_gate(Gate* gate)
{
    while (!@atomic_load(gate.is_open)) {}
    gate.is_passed = true;
}
