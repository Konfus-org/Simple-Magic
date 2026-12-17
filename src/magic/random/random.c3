<*
 Random numbers and IDs, on the standard library's generators and UUIDs.
 A `Random` is a generator to own; ids need none (`random::new_id()`).
*>
module magic::random;
import std::math::random;

<* A random number generator, seeded from system entropy on first use. *>
struct Random
{
	DefaultRandom generator;
	bool seeded;
}

<* @param [&inout] self *>
fn DefaultRandom* Random.source(&self)
{
	if (!self.seeded)
	{
		random::seed_entropy(&self.generator);
		self.seeded = true;
	}
	return &self.generator;
}

<*
 @param [&inout] self
 @param [out] bytes
*>
fn void Random.fill_bytes(&self, char[] bytes) => self.source().next_bytes(bytes);

<* @param [&inout] self *>
fn uint Random.next_uint(&self) => self.source().next_int();

<* @param [&inout] self *>
fn ulong Random.next_ulong(&self) => self.source().next_long();
