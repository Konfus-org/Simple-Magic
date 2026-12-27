<* Unique IDs. *>
module magic::random;

const Id NIL_ID = {};

<* A 128-bit identity: `Random.new_id` makes them. The nil id is all zeroes and never generated. *>
struct Id
{
    ulong high;
    ulong low;
}

<* @pure *>
fn bool Id.is_valid(self) => self.high != 0 || self.low != 0;

<* @pure *>
fn bool Id.eq(self, Id other) @operator(==) => self.high == other.high && self.low == other.low;
