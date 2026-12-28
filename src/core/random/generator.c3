<* Random numbers and ids, from the generators of the C3 standard library. *>
module magic::random;
import std::math::random;

<* A random number generator that gets its seed from the system on its first use. *>
struct Generator
{
    DefaultRandom generator;
    bool seeded;
}

<*
 @param [&inout] self
 @param [out] bytes
*>
fn void Generator.fill_bytes(&self, char[] bytes) => source(self).next_bytes(bytes);

<* @param [&inout] self *>
fn uint Generator.next_uint(&self) => source(self).next_int();

<* @param [&inout] self *>
fn ulong Generator.next_ulong(&self) => source(self).next_long();

<*
 Makes a random id with the layout of a version 4 UUID.

 @param [&inout] self
*>
fn Id Generator.new_id(&self)
{
    Id id = { self.next_ulong(), self.next_ulong() };
    id.high = (id.high & ~0xF000UL) | 0x4000;
    id.low = (id.low & ~(0xC000UL << 48)) | (0x8000UL << 48);
    return id;
}

module magic::random @private;
import std::math::random;

<*
 Gives the generator, with a seed from the system on the first call.

 @param [&inout] self
*>
fn DefaultRandom* source(Generator* self)
{
    if (!self.seeded)
    {
        random::seed_entropy(&self.generator);
        self.seeded = true;
    }
    return &self.generator;
}
