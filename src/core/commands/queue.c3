<* The queue: the runs of commands that wait. *>
module magic::commands;
import std::collections::list, magic;

<* One run of a command that waits. *>
struct Request
{
    String name; // Owned.
    String[] args; // Owned, and each string in it.
}

<* The runs that wait, in the order of the calls of `push`. *>
struct Queue
{
    List{commands::Request} requests;
    Allocator allocator; // Gives the copies that the requests hold.
}

<* @param [&inout] self *>
fn void Queue.init(&self, Allocator allocator)
{
    self.allocator = allocator;
    self.requests.init(allocator, 0);
}

<* @param [&inout] self *>
fn void Queue.free(&self)
{
    foreach (request : self.requests) request.free(self.allocator);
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
    String[] copy = alloc::new_array(self.allocator, String, args.len);
    foreach (i, arg : args) copy[i] = arg.copy(self.allocator);
    self.requests.push({ name.copy(self.allocator), copy });
}

<*
 Takes the oldest request out of the queue.

 @param [&inout] self
 @return "the caller frees it with the allocator of the queue"
 @require self.requests.len() > 0
*>
fn commands::Request Queue.pop(&self)
{
    commands::Request request = self.requests[0];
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
