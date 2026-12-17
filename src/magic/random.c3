<*
 Random numbers and IDs. The C engine had these as NOT IMPLEMENTED stubs;
 the C3 standard library has the generators and UUIDs, so they are real here.
 A `Random` is a generator to own; ids need none (`random::new_id()`).
*>
module magic::random;
import std::math::random, std::math::uuid;

<* A 128-bit identity. The nil id is all zeroes and never generated. *>
struct Id
{
	ulong high;
	ulong low;
}

const Id NIL_ID = {};

<* @pure *>
fn bool Id.is_valid(self) => self.high != 0 || self.low != 0;
<* @pure *>
fn bool Id.eq(self, Id other) @operator(==) => self.high == other.high && self.low == other.low;

<* A fresh random (version 4 UUID) id. *>
fn Id new_id()
{
	Uuid uuid = uuid::generate_v4();
	char[16] bytes = (char[16])uuid;
	Id id;
	foreach (b : bytes[:8]) id.high = id.high << 8 | b;
	foreach (b : bytes[8..]) id.low = id.low << 8 | b;
	return id;
}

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
