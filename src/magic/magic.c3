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
