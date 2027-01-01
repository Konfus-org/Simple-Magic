<*
 The files that a loader bakes, such as a shader, which must compile. The build does this with the option `--bake` of
 the app, so that a mistake in a file stops the build. An app that is not a release also does it, for a file that
 changed. The cache has the results. A release loads only baked files.
*>
module magic::assets;
import magic;

// --- Constants and faults ---

<* What a baked file starts with. A text has no byte that is 0. The size keeps the data after it aligned. *>
const char[16] BAKED_MARK = "\0magic is baked\n";

<* The file has a mistake, or its loader bakes nothing. The log says what is wrong with a file. *>
excuse NOT_BAKED;

// --- Types ---

<*
 Makes the data that the `LoadFn` of the same loader gets from the file that a person wrote. It logs each mistake with
 the path and the line. It reads a different file only with `source.registry.files.try_read_text`, so that a
 change of that file bakes the asset again.

 @param [&in] source : "its `data` is what the person wrote"
 @return "from `allocator`"
*>
alias BakeFn = fn char[]?(assets::Source* source, Allocator allocator);

// --- Public API ---

<*
 @param [&in] self
 @param path : "of an asset file"
*>
fn bool Registry.can_bake(&self, String path)
{
    assets::File*? file = self.by_id.get_ref(self.id_of(path));
    if (catch file) return false;
    return self.baker_of(file) != null;
}

<*
 Gives the baked data of the file at `path`, from the cache if that has it. The log says what is wrong with the file.

 @param [&inout] self
 @param path : "of an asset file"
 @return "with `BAKED_MARK`; from `allocator`"
 @return? NOT_BAKED
*>
fn char[]? Registry.try_bake(&self, Allocator allocator, String path)
{
    assets::File*? file = self.by_id.get_ref(self.id_of(path));
    if (catch file) return NOT_BAKED~;
    assets::Loader* loader = self.baker_of(file);
    if (!loader) return NOT_BAKED~;
    return self.try_bake_with(allocator, loader, path);
}

<* @param [in] data : "what a file has" *>
fn bool is_baked(char[] data)
{
    return data.len >= BAKED_MARK.len && data[:BAKED_MARK.len] == BAKED_MARK[..];
}

// --- Private API ---

module magic::assets @private;
import magic;

<*
 Gives the loader that bakes the file, or null. It is the last one that reads the file, which is also the one that
 loads it.

 @param [&in] self
 @param [&in] file
*>
fn assets::Loader* Registry.baker_of(&self, assets::File* file)
{
    foreach_r (&loader : self.loaders)
    {
        if (loader.can_read(file.path) && file.has_meta_type(loader.name)) return loader.bake ? loader : null;
    }
    return null;
}

<*
 Fills in `asset` from the data that the build baked, or that the loader bakes now.

 @param [&in] self
 @param [&inout] source
 @param [&inout] asset
*>
fn void? Loader.try_fill(&self, assets::Source* source, void* asset) => @pool()
{
    if (self.bake)
    {
        if (!is_baked(source.data))
        {
            $if build::HOT_RELOAD:
                source.data = source.registry.try_bake_with(tmem, self, source.path)!;
            $else
                source.registry.log.error("The build did not bake '%s', and a release does not.", source.path);
                return NOT_BAKED~;
            $endif
        }
        source.data = source.data[BAKED_MARK.len..];
    }
    return self.load(source, asset);
}
