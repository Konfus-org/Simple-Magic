<*
 Random numbers and IDs. The C engine had these as NOT IMPLEMENTED stubs;
 the C3 standard library has the generators and UUIDs, so they are real here.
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

DefaultRandom generator @private;
bool seeded @private;

fn DefaultRandom* rng() @private
{
	if (!seeded)
	{
		random::seed_entropy(&generator);
		seeded = true;
	}
	return &generator;
}

<* @param [out] bytes *>
fn void fill_bytes(char[] bytes) => rng().next_bytes(bytes);
fn uint next_uint() => rng().next_int();
fn ulong next_ulong() => rng().next_long();
