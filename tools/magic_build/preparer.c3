<*
 Prepares the assets of a folder, and keeps the results in a cache.

 The cache has two files for each asset. The one with `.data` is the prepared file. The one with `.needs` has the
 version of the gems and then each file that the data is made of, with its hash:

     1.77.0 4021190877
     9ae16a3b2f90404f water.glsl
     05b4a1ff2b1e7c10 waves.glsl
     end
*>
module magic_build;
import std::collections::list, std::hash::fnv64a, magic;

// --- Types ---

struct Preparer
{
    assets::Registry* assets; // Not owned.
    String folder; // Of the assets. Not owned.
    String cache; // The folder of the cache. Not owned.
    String version; // Of the gems that prepare. An entry of a different version does not count. Not owned.
}

// --- Public API ---

<*
 Puts the prepared data in the place of each file whose loader prepares it. If one file has a mistake, no file changes,
 and the log has the mistakes of all.

 @param [&inout] self
 @return "false if a file is not prepared"
*>
fn bool Preparer.prepare_all(&self) => @pool()
{
    bool is_right = true;
    String[] names = self.preparable_names();
    self.assets.files.create_dir(self.cache);
    foreach (name : names) if (!self.is_cached(name) && !self.fill_cache(name)) is_right = false;
    // After the last one, because a file can include one that is prepared too.
    if (!is_right) return false;
    foreach (name : names) if (!self.replace_file(name)) is_right = false;
    return is_right;
}

<*
 Puts the data of the cache in the place of each file that it has. The others stay as a person wrote them, and
 `list_path` gets one line for each: a stamp and the name. The stamp is new after a change of the file, and of a file
 that it can include.

 @param [&inout] self
 @return "false if a file did not take its data"
*>
fn bool Preparer.list_changed(&self, String list_path) => @pool()
{
    bool is_right = true;
    List{String} cached;
    cached.tinit();
    DString list;
    list.tinit();
    foreach (name : self.preparable_names())
    {
        if (self.is_cached(name))
        {
            cached.push(name);
            continue;
        }
        list.appendf("%016x %s\n", self.stamp_of(name), name);
    }
    foreach (name : cached) if (!self.replace_file(name)) is_right = false;
    return self.write(list_path, (char[])list.str_view()) && is_right;
}

// --- Private API ---

module magic_build @private;
import std::collections::list, std::hash::fnv64a, magic;

<* Stands before the files of the app, and keeps the path of each one that is read. *>
struct Reads
{
    platform::ReadFileFn next;
    void* backend; // What `next` gets. Not owned.
    List{String} paths; // From the heap, because a temporary text of a loader is gone after its call. Owned.
}

<*
 @param [&in] self
 @return "the names in the folder of the files that a loader prepares, from the temporary allocator"
*>
fn String[] Preparer.preparable_names(&self)
{
    List{String} names;
    names.tinit();
    foreach (name : self.assets.files.read_dir(tmem, self.folder, assets::META_EXT, recursive: true))
    {
        if (!name.ends_with(assets::META_EXT)) continue;
        name = name[:name.len - assets::META_EXT.len];
        if (self.assets.can_prepare(self.path_of(name)) && !self.is_done(name)) names.push(name);
    }
    return names.array_view();
}

<*
 Says if the file is prepared already, such as by a run before this one on the same folder.

 @param [&in] self
*>
fn bool Preparer.is_done(&self, String name) => @pool()
{
    String? data = self.assets.files.try_read_text(tmem, self.path_of(name));
    return @ok(data) && assets::is_prepared((char[])data ?? {});
}

<*
 @param [&in] self
 @return "from the temporary allocator"
*>
fn String Preparer.path_of(&self, String name) => string::tformat("%s/%s", self.folder, name);

<*
 Gives the path of a file of the cache. The name of an asset can have folders, so the file has the hash of it.

 @param [&in] self
 @return "from the temporary allocator"
*>
fn String Preparer.entry_of(&self, String name, String kind)
{
    return string::tformat("%s/%016x.%s", self.cache, fnv64a::hash((char[])name), kind);
}

<*
 Says if the cache has the data of the file as it is now.

 @param [&in] self
*>
fn bool Preparer.is_cached(&self, String name) => @pool()
{
    String? needs = self.assets.files.try_read_text(tmem, self.entry_of(name, "needs"));
    if (catch needs) return false;
    String[] lines = needs.tsplit("\n", skip_empty: true);
    // With no `end`, the write of the file stopped part way.
    if (lines.len < 3 || lines[0] != self.version || lines[^1] != "end") return false;
    // Two names can have the same hash, and the first file that it needs is the asset itself.
    if (!lines[1].ends_with(string::tformat(" %s", name))) return false;
    foreach (line : lines[1..^2]) if (line != self.need_of(line[17..])) return false;
    return self.assets.files.has_file(self.entry_of(name, "data"));
}

<*
 @param [&in] self
 @return "the line of a file in `.needs`, from the temporary allocator"
*>
fn String Preparer.need_of(&self, String name) => string::tformat("%016x %s", self.hash_of(name), name);

<*
 @param [&in] self
 @return "0 if there is no such file, because a file that comes later can change the result too"
*>
fn ulong Preparer.hash_of(&self, String name) => @pool()
{
    String? text = self.assets.files.try_read_text(tmem, self.path_of(name));
    if (catch text) return 0;
    return fnv64a::hash((char[])text);
}

<*
 Prepares one file and puts the data in the cache.

 @param [&inout] self
 @return "false if the file has a mistake, or if the cache did not take the data"
*>
fn bool Preparer.fill_cache(&self, String name) => @pool()
{
    platform::FileSystem* files = self.assets.files;
    self.assets.log.info("Preparing '%s'.", name);
    Reads reads = { .next = files.api.try_read_file, .backend = files.backend };
    reads.paths.init(mem);
    defer
    {
        foreach (path : reads.paths) path.free(mem);
        reads.paths.free();
    }
    reads.paths.push(self.path_of(name).copy(mem)); // The first line is the asset itself.
    files.api.try_read_file = &try_read_and_keep;
    files.backend = &reads;
    char[]? data = self.assets.try_prepare(tmem, self.path_of(name));
    files.api.try_read_file = reads.next;
    files.backend = reads.backend;
    if (catch data) return false;

    DString needs;
    needs.tinit();
    needs.appendf("%s\n", self.version);
    foreach (path : reads.paths)
    {
        if (!path.starts_with(self.path_of("")))
        {
            self.assets.log.error("'%s' needs '%s', which is not in the folder of the assets.", name, path);
            return false;
        }
        needs.appendf("%s\n", self.need_of(path[self.folder.len + 1..]));
    }
    needs.append("end\n");
    // The needs last, so that an entry whose write stopped part way does not count.
    files.delete_file(self.entry_of(name, "needs"));
    return self.write(self.entry_of(name, "data"), data)
        && self.write(self.entry_of(name, "needs"), (char[])needs.str_view());
}

<*
 @param [&inout] files : "whose `backend` is a `Reads`"
*>
fn char[]? try_read_and_keep(platform::FileSystem* files, Allocator allocator, String path)
{
    Reads* reads = files.backend;
    if (!reads.paths.contains(path)) reads.paths.push(path.copy(mem));
    files.backend = reads.backend;
    defer files.backend = reads;
    return reads.next(files, allocator, path);
}

<*
 Puts the data of the cache in the place of the file.

 @param [&inout] self
*>
fn bool Preparer.replace_file(&self, String name) => @pool()
{
    String? data = self.assets.files.try_read_text(tmem, self.entry_of(name, "data"));
    if (catch data) return false;
    return self.write(self.path_of(name), (char[])data);
}

<*
 @param [&inout] self
 @param [in] data
*>
fn bool Preparer.write(&self, String path, char[] data)
{
    self.assets.files.delete_file(path); // A write goes to the end of the file.
    if (self.assets.files.write_file(path, data)) return true;
    self.assets.log.error("Cannot write '%s'.", path);
    return false;
}

<*
 Gives a number that is new after a change of the file, its meta file or a file that it can include. Nothing says which
 files it includes before it is prepared, so each file counts that is no asset or that has the same extension.

 @param [&in] self
*>
fn ulong Preparer.stamp_of(&self, String name) => @pool()
{
    String extension = name[(name.rindex_of_char('.') ?? 0)..];
    ulong stamp = self.hash_of(string::tformat("%s%s", name, assets::META_EXT));
    foreach (other : self.assets.files.read_dir(tmem, self.folder, recursive: true))
    {
        if (other.ends_with(assets::META_EXT)) continue;
        String path = self.path_of(other);
        if (!self.assets.files.has_file(path)) continue; // A folder.
        if (!other.ends_with(extension) && self.assets.files.has_file(path.tconcat(assets::META_EXT))) continue;
        // The hash has the name too, and the sum does not depend on the order of the files.
        stamp += fnv64a::hash((char[])self.need_of(other));
    }
    return stamp;
}
