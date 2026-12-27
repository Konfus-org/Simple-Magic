<*
 Magic: a small, gem-driven game engine core.

 Everything shared by the engine lives under `magic::`. The core is compiled
 into the host executable and into every gem; a gem shares the host's state
 because everything it uses is handed to it (see `magic::gems`).
*>
module magic;
