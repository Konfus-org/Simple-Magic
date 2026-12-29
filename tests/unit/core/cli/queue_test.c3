<* Tests of the queue: the copies that it keeps, and its order. *>
module magic::tests::cli;
import magic;

// --- Public API ---

fn void push_copies_the_name_and_the_arguments() @test
{
    cli::Queue queue;
    queue.init(mem);
    defer queue.free();
    char[3] name = "abc";
    char[3] arg = "Ada";

    queue.push((String)&name, { (String)&arg });
    name[0] = 'x';
    arg[0] = 'x';

    test::eq(queue.requests[0].name, "abc");
    test::eq(queue.requests[0].args[0], "Ada");
}

fn void pop_takes_the_oldest_request() @test
{
    cli::Queue queue;
    queue.init(mem);
    defer queue.free();
    queue.push("first", {});
    queue.push("second", {});

    cli::Request request = queue.pop();
    defer request.free(mem);

    test::eq(request.name, "first");
    test::eq(queue.requests.len(), 1);
}
