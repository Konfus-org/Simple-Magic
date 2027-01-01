<* A step of the bake of one asset type: what a gem adds to each asset of the type before the build writes it. *>
module magic::assets;
import magic;

// --- Types ---

<*
 One step of the bake. Make it with `assets::bake_step`. A type can have more than one, and they run in the order of
 their registration.
*>
struct BakeStep
{
    String name; // The name of the asset type, as `Loader.name` has it. Not owned.
    ulong version; // Give it a new number after a change of `run`, so that the assets of the type bake again.
    // `void` in place of the type, because the registry keeps the steps of all types in one list.
    assets::BakeStepFn{void} run;
}

// `Loaded` as in `LoadFn`. c3c 0.8.7 stops with a crash if `void` is the only type that a program gives a name here.

<*
 Changes `asset` before it bakes. It logs each mistake with the path. It reads a different file only with
 `source.registry.files.try_read_text`, so that a change of that file bakes the asset again.

 @param [&in] source : "its `data` is what the person wrote"
 @param allocator : "gives the memory that the asset gets, which is gone after the bake, so do not free what it had"
 @param [&inout] asset
*>
alias BakeStepFn <Loaded> = fn void?(assets::Source* source, Allocator allocator, Loaded* asset);

// --- Public API ---

<*
 Makes a step for the type `Asset`. It runs for the loaders that bake with `assets::bake`, such as each loader of
 `assets::baked_loader`.

     gem.register_bake_step(assets::bake_step{assets::Model}(&try_add_levels, VERSION));

 @require run != null
*>
fn assets::BakeStep bake_step(assets::BakeStepFn{Asset} run, ulong version = 0) <Asset>
{
    return { .name = Asset::cname, .version = version, .run = (assets::BakeStepFn{void})run };
}

<*
 Adds `step`. An asset that is loaded keeps the form that it has until it loads again. A gem calls
 `Gem.register_bake_step`.

 @param [&inout] self
 @require step.run != null
*>
fn void Registry.register_bake_step(&self, assets::BakeStep step) => self.bake_steps.push(step);

<* @param [&inout] self *>
fn void Registry.unregister_bake_step(&self, assets::BakeStep step)
{
    foreach_r (i, registered : self.bake_steps)
    {
        if (registered.run != step.run) continue;
        self.bake_steps.remove_at(i);
        return;
    }
}

// --- Private API ---

module magic::assets @private;
import magic;

<*
 Gives a number that is new after a change of the steps of one asset type.

 @param [&in] self
 @param name : "of the asset type"
*>
fn ulong Registry.version_of_steps(&self, String name)
{
    ulong version;
    foreach (step : self.bake_steps) if (step.name == name) version = version * 31 + step.version + 1;
    return version;
}
