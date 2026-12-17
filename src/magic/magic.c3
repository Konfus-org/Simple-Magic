<*
 Magic: a small, gem-driven game engine core.

 Everything shared by the engine lives under `magic::`. The core is compiled
 into the host executable and into every gem; a gem shares the host's state
 because the loader hands it the host's pointers before anything else runs
 (see `magic::gems::Host`).
*>
module magic;

<* Engine time: milliseconds, as a double. *>
alias Millis = double;

<* A width and height, in pixels. *>
struct Size
{
	uint width;
	uint height;
}

const usz KILOBYTE = 1024;
const usz MEGABYTE = 1024 * KILOBYTE;

<* The tolerance `approx_eq` compares within. *>
const double EPSILON = 1e-6;

<*
 Whether two floating point values are within EPSILON of each other.

 @pure
*>
macro bool approx_eq(a, b) => (a > b ? a - b : b - a) < EPSILON;
