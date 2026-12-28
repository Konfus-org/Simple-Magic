<* A unique identity. *>
module magic::random;

// --- Constants and faults ---

<* The id that `Generator.new_id` does not make. *>
const random::Id NIL_ID = {};

// --- Types ---

<* A 128-bit identity that `Generator.new_id` makes. *>
struct Id
{
    ulong high;
    ulong low;
}

// --- Methods and internal helpers ---

<* @pure *>
fn bool Id.is_valid(self) => self.high != 0 || self.low != 0;

<* @pure *>
fn bool Id.is_equal(self, random::Id other) @operator(==) => self.high == other.high && self.low == other.low;
