<*
 Shared by the unit tests. The test runner gives every test its own heap
 allocator, so nothing a test allocates may outlive it: a test owns its
 `Heard`, frees it before it ends, and a logger only writes to a `Heard`
 while one is listening.
*>
module magic::tests::support;
import std::collections::list;

<* What the loggers heard while one test ran, copied to the heap. *>
struct Heard
{
	List{String} messages;
}

<* @param [&inout] self *>
fn void Heard.init(&self) => self.messages.init(mem);

<*
 Keep a copy: log::write hands its loggers a message from its own @pool.

 @param [&inout] self
*>
fn void Heard.add(&self, String message) => self.messages.push(message.copy(mem));

<* @param [&inout] self *>
fn void Heard.free(&self)
{
	foreach (message : self.messages) message.free(mem);
	self.messages.free();
}

<* @param [&in] self *>
fn sz Heard.len(&self) => self.messages.len();

<*
 The message at `index`, or "" past the end.

 @param [&in] self
*>
fn String Heard.at(&self, sz index) => index >= 0 && index < self.messages.len() ? self.messages[index] : "";

<*
 How many messages contain `text`.

 @param [&in] self
*>
fn sz Heard.count(&self, String text)
{
	sz count;
	foreach (message : self.messages) if (message.contains(text)) count++;
	return count;
}
