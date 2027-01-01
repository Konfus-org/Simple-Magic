<* What makes the levels of a model: the table of functions that a gem can replace. *>
module magic::assets;
import magic;

// --- Constants and faults ---

const assets::SimplifierApi SIMPLIFIER_DEFAULTS = {
    .make_levels = fn(simplifier, allocator, model) => {},
    .version = fn(simplifier) => 0,
};

// --- Types ---

struct SimplifierApi
{
    assets::MakeLevelsFn make_levels;
    assets::SimplifierVersionFn version;
}

<* What makes the simpler versions of the models when they bake. *>
struct Simplifier
{
    assets::SimplifierApi api;
    void* backend; // The data of the implementation.
}

<*
 Makes the levels of `model`, as `assets::Model` has them. A model that is simple already needs none.

 @param [&inout] simplifier
 @param [&in] model : "its `levels` do not count"
 @return "owned by the caller, with each slice from `allocator`"
*>
alias MakeLevelsFn = fn assets::ModelLevel[](
    assets::Simplifier* simplifier,
    Allocator allocator,
    assets::Model* model
);

<*
 Gives a number that is new after a change of the simplifier, so that each model bakes again.

 @param [&in] simplifier
*>
alias SimplifierVersionFn = fn ulong(assets::Simplifier* simplifier);
