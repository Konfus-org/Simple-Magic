<*
 The cache of the baked assets, so that a file is baked one time and not at each start of the app.

 An entry of the cache is one file. Its first line says what baked it. Then it has each file that the data is made of
 with its hash, the hash of the data, and the data:

     magic.assets.Shader 0 4f1be0aa27c0d3c5 1d7a90c2be63f8a4
     9ae16a3b2f90404f Assets/water.glsl
     05b4a1ff2b1e7c10 Assets/waves.glsl
     data c96c5795d7870f42
*>
module magic::assets;
import std::collections::list, magic;

// --- Types ---

<* What the option `--bake` asks for. *>
struct BakeRequest
{
    bool is_due;
    String output; // The folder for `Registry.bake_all`. Empty for none. Not owned.
}

// --- Public API ---

<*
 Bakes each asset whose loader bakes it, and fills the cache. The log has the mistakes of all the files.

 @param [&inout] self
 @param folder : "the one of `init`"
 @param output : "a copy of `folder`, whose files get the baked data if no file has a mistake; empty for none"
 @return "false if a file is not baked"
*>
fn bool Registry.bake_all(&self, String folder, String output = "") => @pool()
{
    List{String} paths;
    paths.tinit();
    self.by_id.@each_entry(; entry)
    {
        if (self.baker_of(&entry.value)) paths.push(entry.value.path);
    };

    List{char[]} baked;
    baked.tinit();
    foreach (path : paths)
    {
        char[]? data = self.try_bake(tmem, path);
        if (try data) baked.push(data);
    }
    if (baked.len() != paths.len()) return false;
    if (!output.len) return true;

    bool is_right = true;
    foreach (i, path : paths)
    {
        String target = string::tformat("%s%s", output, path[folder.len..]);
        if (self.replace_file(target, baked[i])) continue;
        self.log.error("Cannot write '%s'.", target);
        is_right = false;
    }
    return is_right;
}

// --- Private API ---

module magic::assets @private;
import std::collections::list, magic;

<*
 Bakes the file at `path` with `loader`, or takes the data from the cache.

 @param [&inout] self
 @param [&in] loader
 @return "with `BAKED_MARK`; from `allocator`"
 @return? NOT_BAKED
*>
fn char[]? Registry.try_bake_with(&self, Allocator allocator, assets::Loader* loader, String path) => @pool()
{
    List{platform::FileRead} reads;
    reads.init(mem); // Not the temporary allocator, because a loader can read in a `@pool` of its own.
    defer
    {
        foreach (read : reads) read.path.free(mem);
        reads.free();
    }
    char[]? cached = self.try_read_cache(allocator, loader, path, &reads);
    if (try cached)
    {
        self.set_needs(path, reads.array_view());
        return cached;
    }

    foreach (read : reads) read.path.free(mem);
    reads.clear();
    self.log.info("Baking '%s'.", path);
    List{platform::FileRead}* outer = self.files.reads;
    self.files.reads = &reads;
    char[]? made = self.try_make(allocator, loader, path);
    self.files.reads = outer;
    // Also after a mistake, which can be in one of the files.
    self.set_needs(path, reads.array_view());
    if (catch err = made)
    {
        self.log.error("'%s' is not baked: %s.", path, err);
        return NOT_BAKED~;
    }
    self.write_cache(loader, path, reads.array_view(), made);
    return made;
}

<*
 Bakes the file with no cache.

 @param [&inout] self
 @param [&in] loader
*>
fn char[]? Registry.try_make(&self, Allocator allocator, assets::Loader* loader, String path) => @pool()
{
    String data = self.files.try_read_text(tmem, path)!;
    if (is_baked((char[])data)) return (char[])data.copy(allocator);
    String meta = self.files.try_read_text(tmem, string::tformat("%s%s", path, META_EXT))!;
    assets::Source source = { .registry = self, .path = path, .meta = meta, .data = (char[])data };
    char[] made = loader.bake(&source, tmem)!;
    char[] marked = alloc::new_array(allocator, char, BAKED_MARK.len + made.len);
    marked[:BAKED_MARK.len] = BAKED_MARK[..];
    marked[BAKED_MARK.len..] = made[..];
    return marked;
}

<*
 Keeps the files that the data of an asset is made of, so that a change of one of them loads the asset again.

 @param [&inout] self
 @param [in] needs
*>
fn void Registry.set_needs(&self, String path, platform::FileRead[] needs) => @pool()
{
    assets::File*? file = self.by_id.get_ref(self.id_of(path));
    if (catch file) return;
    file.free_needs(self.allocator);
    file.needs = alloc::new_array(self.allocator, String, needs.len);
    foreach (i, need : needs) file.needs[i] = plain_path(need.path).copy(self.allocator);
}

<*
 Gives the path as a watch of the files gives it, such as `Assets/waves.glsl` for `Assets/Lake/../waves.glsl`.

 @return "from the temporary allocator"
*>
fn String plain_path(String path)
{
    List{String} parts;
    parts.tinit();
    foreach (part : path.tsplit("/"))
    {
        if (part == ".") continue;
        if (part == ".." && parts.len() && parts[^1] != "..")
        {
            parts.remove_last();
            continue;
        }
        parts.push(part);
    }
    return string::tjoin(parts.array_view(), "/");
}

<* @param [&inout] self *>
fn void File.free_needs(&self, Allocator allocator)
{
    foreach (need : self.needs) need.free(allocator);
    alloc::free(allocator, self.needs.ptr);
    self.needs = {};
}

<*
 Loads each asset again that is made of the file at `path`, but not the asset of that file.

 @param [&inout] self
*>
fn void Registry.reload_users_of(&self, String path) => @pool()
{
    List{String} users;
    users.tinit();
    self.by_id.@each_entry(; entry)
    {
        // A copy, because a reload can change the path.
        if (entry.value.is_made_of(path)) users.push(entry.value.path.tcopy());
    };
    foreach (user : users) self.reload(user);
}

<* @param [&in] self *>
fn bool File.is_made_of(&self, String path)
{
    if (!self.path.len || self.path == asset_path(path)) return false;
    foreach (need : self.needs) if (need == path) return true;
    return false;
}

<*
 Gives the path of the entry. The path of an asset has folders, so the entry has the hash of it.

 @param [&in] self
 @return "from the temporary allocator"
*>
fn String Registry.entry_of(&self, String path)
{
    return string::tformat("%s/%016x.baked", self.cache_folder, platform::hash_of((char[])path));
}

<*
 Gives the first line of an entry, which is new after a change of what bakes.

 @param [&in] self
 @param [&in] loader
 @return "from the temporary allocator"
*>
fn String Registry.baker_line(&self, assets::Loader* loader)
{
    graphics::ShaderCompiler* compiler = self.shader_compiler;
    ulong compiler_version = compiler ? compiler.api.version(compiler) : 0;
    assets::Simplifier* simplifier = self.simplifier;
    ulong simplifier_version = simplifier ? simplifier.api.version(simplifier) : 0;
    return string::tformat(
        "%s %x %016x %016x",
        loader.name,
        loader.bake_version,
        compiler_version,
        simplifier_version
    );
}

<* @return "the line of a file in an entry, from the temporary allocator" *>
fn String need_line(platform::FileRead need) => string::tformat("%016x %s", need.hash, need.path);

<*
 @param [&in] self
 @return "0 if there is no such file, because a file that comes later can change the result too"
*>
fn ulong Registry.hash_of(&self, String path) => @pool()
{
    String? text = self.files.try_read_text(tmem, path);
    if (catch text) return 0;
    return platform::hash_of((char[])text);
}

<*
 Gives the data of an entry that fits the files as they are now.

 @param [&in] self
 @param [&in] loader
 @param [&inout] needs : "gets each file that the data is made of"
 @return "from `allocator`"
 @return? NOT_FOUND, platform::FILE_NOT_FOUND
*>
fn char[]? Registry.try_read_cache(
    &self,
    Allocator allocator,
    assets::Loader* loader,
    String path,
    List{platform::FileRead}* needs
) => @pool()
{
    if (!self.cache_folder.len) return NOT_FOUND~;
    String rest = self.files.try_read_text(tmem, self.entry_of(path))!;
    if (try_take_line(&rest)! != self.baker_line(loader)) return NOT_FOUND~;
    while (true)
    {
        String line = try_take_line(&rest)!;
        if (line.starts_with("data "))
        {
            // Two paths can have the same hash, and the first file is the asset itself.
            if (!needs.len() || needs.first()!.path != path) return NOT_FOUND~;
            // A write that stopped part way, or two apps that wrote at the same time, give a different hash.
            if (line != data_line((char[])rest)) return NOT_FOUND~;
            return (char[])rest.copy(allocator);
        }
        if (line.len < 18) return NOT_FOUND~;
        platform::FileRead need = { .path = line[17..] };
        need.hash = self.hash_of(need.path);
        if (line != need_line(need)) return NOT_FOUND~;
        need.path = need.path.copy(needs.allocator);
        needs.push(need);
    }
}

<*
 @param [in] data
 @return "from the temporary allocator"
*>
fn String data_line(char[] data) => string::tformat("data %016x", platform::hash_of(data));

<*
 Gives the first line of `text` and takes it away from there.

 @param [&inout] text
 @return "a part of `text`"
 @return? NOT_FOUND : "there is no line that ends"
*>
fn String? try_take_line(String* text)
{
    sz end = text.index_of_char('\n')!;
    String line = (*text)[:end];
    *text = (*text)[end + 1..];
    return line;
}

<*
 Puts the data in the cache. If that fails, the next app bakes the file again.

 @param [&inout] self
 @param [&in] loader
 @param [in] needs
 @param [in] data
*>
fn void Registry.write_cache(
    &self,
    assets::Loader* loader,
    String path,
    platform::FileRead[] needs,
    char[] data
) => @pool()
{
    if (!self.cache_folder.len) return;
    DString entry;
    entry.tinit();
    entry.appendf("%s\n", self.baker_line(loader));
    foreach (need : needs) entry.appendf("%s\n", need_line(need));
    entry.appendf("%s\n", data_line(data));
    entry.append((String)data);
    self.files.create_dir(self.cache_folder);
    if (self.replace_file(self.entry_of(path), (char[])entry.str_view())) return;
    self.log.warn("The cache did not take '%s'.", path);
}

<*
 @param [&inout] self
 @param [in] data
*>
fn bool Registry.replace_file(&self, String path, char[] data)
{
    self.files.delete_file(path); // A write goes to the end of the file.
    return self.files.write_file(path, data);
}
