<*
 The files that a loader prepares. `magic-build` does this in the build, so that a mistake in a file stops the build and
 the app starts fast. An app that is not a release also does it, for a file that changed while it runs.
*>
module magic::assets;
import magic;

// --- Constants and faults ---

<* What a prepared file starts with. A text has no byte that is 0. The size keeps the data after it aligned. *>
const char[16] PREPARED_MARK = "\0magic prepared\n";

<* The file has a mistake, or its loader prepares nothing. The log says what is wrong with a file. *>
excuse NOT_PREPARED;

// --- Types ---

<*
 Makes the data that the `LoadFn` of the same loader gets from the file that a person wrote. It logs each mistake with
 the path and the line. It reads a different file only through `source.registry.files`, so that the build knows which
 files the data is made of.

 @param [&in] source : "its `data` is what the person wrote"
 @return "from `allocator`"
*>
alias PrepareFn = fn char[]?(assets::Source* source, Allocator allocator);

// --- Public API ---

<*
 @param [&in] self
 @param path : "of an asset file"
*>
fn bool Registry.can_prepare(&self, String path) => self.preparer_of(path) != null;

<*
 Prepares the file at `path`, as `magic-build` writes it in the place of the file. The log says what is wrong with it.

 @param [&inout] self
 @param path : "of an asset file that is not prepared"
 @return "with `PREPARED_MARK`; from `allocator`"
 @return? NOT_PREPARED
*>
fn char[]? Registry.try_prepare(&self, Allocator allocator, String path) => @pool()
{
    assets::Loader* loader = self.preparer_of(path);
    if (!loader) return NOT_PREPARED~;
    String? meta = self.files.try_read_text(tmem, string::tformat("%s%s", path, META_EXT));
    String? data = self.files.try_read_text(tmem, path);
    if (catch meta, data)
    {
        self.log.error("'%s' is not prepared: the file or its meta file did not read.", path);
        return NOT_PREPARED~;
    }

    assets::Source source = { .registry = self, .path = path, .meta = meta, .data = (char[])data };
    char[]? made = loader.prepare(&source, tmem);
    if (catch err = made)
    {
        self.log.error("'%s' is not prepared: %s.", path, err);
        return NOT_PREPARED~;
    }
    char[] marked = alloc::new_array(allocator, char, PREPARED_MARK.len + made.len);
    marked[:PREPARED_MARK.len] = PREPARED_MARK[..];
    marked[PREPARED_MARK.len..] = made[..];
    return marked;
}

<* @param [in] data : "what a file has" *>
fn bool is_prepared(char[] data)
{
    return data.len >= PREPARED_MARK.len && data[:PREPARED_MARK.len] == PREPARED_MARK[..];
}

// --- Private API ---

module magic::assets @private;
import magic;

<*
 Gives the loader that prepares the file, or null. It is the last one that reads the file, which is also the one that
 loads it.

 @param [&in] self
*>
fn assets::Loader* Registry.preparer_of(&self, String path)
{
    assets::File*? file = self.by_id.get_ref(self.id_of(path));
    if (catch file) return null;
    foreach_r (&loader : self.loaders)
    {
        if (loader.can_read(path) && file.has_meta_type(loader.name)) return loader.prepare ? loader : null;
    }
    return null;
}

<*
 Fills in `asset` from the data that the build prepared, or that the loader prepares now.

 @param [&in] self
 @param [&inout] source
 @param [&inout] asset
*>
fn void? Loader.try_fill(&self, assets::Source* source, void* asset) => @pool()
{
    if (self.prepare)
    {
        if (is_prepared(source.data))
        {
            source.data = source.data[PREPARED_MARK.len..];
        }
        else if (build::HOT_RELOAD)
        {
            source.data = self.prepare(source, tmem)!;
        }
        else
        {
            source.registry.log.error("The build did not prepare '%s', and a release does not.", source.path);
            return NOT_PREPARED~;
        }
    }
    return self.load(source, asset);
}
