<* The queue: the runs of commands that wait. *>
module magic::cli;
import std::collections::list, magic;

// --- Types ---

<* One run of a command that waits. *>
struct Request
{
    String name; // Owned.
    String[] args; // Owned, and each string in it.
}

<* The runs that wait, in the order of the calls of `push`. *>
struct Queue
{
    List{cli::Request} requests; // Its allocator also gives the copies that the requests hold.
}

// --- Methods and internal helpers ---

<* @param [&inout] self *>
fn void Queue.init(&self, Allocator allocator) => self.requests.init(allocator, 0);

<* @param [&inout] self *>
fn void Queue.free(&self)
{
    foreach (request : self.requests) request.free(self.requests.allocator);
    self.requests.free();
}

<*
 Asks for one run of the command with the name `name`. The runner does it at the end of the frame, so a caller can
 ask at any time, and a command always runs at the same place in the frame.

 @param [&inout] self
 @param [in] args : "the arguments of the run, which the queue copies"
 @require name.len > 0
*>
fn void Queue.push(&self, String name, String[] args)
{
    Allocator allocator = self.requests.allocator;
    String[] copy = alloc::new_array(allocator, String, args.len);
    foreach (i, arg : args) copy[i] = arg.copy(allocator);
    self.requests.push({ name.copy(allocator), copy });
}

<*
 Takes the oldest request out of the queue.

 @param [&inout] self
 @return "the caller frees it with the allocator of the queue"
 @require self.requests.len() > 0
*>
fn cli::Request Queue.pop(&self)
{
    cli::Request request = self.requests[0];
    self.requests.remove_at(0);
    return request;
}

<* @param [&in] self *>
fn void Request.free(&self, Allocator allocator)
{
    foreach (arg : self.args) arg.free(allocator);
    alloc::free(allocator, self.args.ptr);
    self.name.free(allocator);
}
