<* Random numbers and ids, from the generators of the C3 standard library. *>
module magic::random;
import std::math::random;

// --- Types ---

<* A random number generator that gets its seed from the system on its first use. *>
struct Generator
{
    DefaultRandom source;
    bool is_seeded;
}

// --- Public API ---

<*
 @param [&inout] self
 @param [out] bytes
*>
fn void Generator.fill_bytes(&self, char[] bytes) => self.seeded_source().next_bytes(bytes);

<* @param [&inout] self *>
fn uint Generator.next_uint(&self) => self.seeded_source().next_int();

<* @param [&inout] self *>
fn ulong Generator.next_ulong(&self) => self.seeded_source().next_long();

<*
 Makes a random id with the layout of a version 4 UUID.

 @param [&inout] self
*>
fn random::Id Generator.new_id(&self)
{
    random::Id id = { self.next_ulong(), self.next_ulong() };
    id.high = (id.high & ~0xF000UL) | 0x4000;
    id.low = (id.low & ~(0xC000UL << 48)) | (0x8000UL << 48);
    return id;
}

// --- Private API ---

module magic::random @private;
import std::math::random;

<*
 Gives the generator, with a seed from the system on the first call.

 @param [&inout] self
*>
fn DefaultRandom* Generator.seeded_source(&self)
{
    if (!self.is_seeded)
    {
        random::seed_entropy(&self.source);
        self.is_seeded = true;
    }
    return &self.source;
}
