<*
 The baker: it makes what an app loads from what a person wrote, such as the code of a shader or the simpler versions of
 a model. The build does this with the option `--bake` of the app, so that a mistake in a file stops the build. An app
 that is not a release also does it, for a file that changed. A release loads only baked files.

 A baked file has the values of the fields of the asset one after the other, and of each part that a step adds.

 The cache keeps the results, so that a file bakes one time and not at each start of the app. An entry is one file. Its
 first line says what baked it. Then it has each file that the data is made of with its hash, the hash of the data, and
 the data:

     magic.assets.Shader 0 4f1be0aa27c0d3c5
     9ae16a3b2f90404f Assets/water.glsl
     05b4a1ff2b1e7c10 Assets/waves.glsl
     data c96c5795d7870f42
*>
module magic::assets;
import std::collections::list, std::core::dstring, magic;

// --- Constants and faults ---

<* What a baked file starts with. A text has no byte that is 0. *>
const char[16] BAKED_MARK = "\0magic is baked\n";

<* The file has a mistake, or its loader bakes nothing. The log says what is wrong with a file. *>
excuse NOT_BAKED;

<* The baked data stops early, has a count that is too large, or does not have the part. *>
excuse BAD_BAKED_DATA;

// --- Types ---

<* What the option `--bake` asks for. *>
struct BakeRequest
{
    bool is_due;
    String output; // The folder for `Registry.bake_all`. Empty for none. Not owned.
}

<*
 One step of the bake of an asset type. Make it with `assets::bake_step`. A type can have more than one, and they run in
 the order of their registration.
*>
struct BakeStep
{
    String name; // The name of the asset type, as `Loader.name` has it. Not owned.
    ulong version; // Give it a new number after a change of `run`, so that the assets of the type bake again.
    assets::UntypedStepFn run;
}

<*
 Changes `asset` before it bakes, and gives the parts that the file gets after the ones of the steps before it.
 `assets::part` gives the handle of a part. It logs each mistake with the path. It reads a different file only with
 `source.registry.files.try_read_text`, so that a change of that file bakes the asset again.

 @param [&in] source : "its `data` is what the person wrote"
 @param [&inout] asset : "what it owns is from the allocator of the registry"
 @return "also from the allocator of the registry, which the baker frees; empty for no part"
*>
alias BakeStepFn <Stepped> = fn Stepped[]?(assets::Source* source, Stepped* asset);

<* A `BakeStepFn` of any type. The pointer and the count of the slice are the ones of the real type. *>
alias UntypedStepFn @private = fn char[]?(assets::Source* source, void* asset);

<* How the baker writes and reads an asset type. `BakedForm.write` is null for a type that does not bake. *>
struct BakedForm
{
    assets::WriteBakedFn write;
    assets::ReadBakedFn read;
    assets::FreeFieldsFn free;
}

alias WriteBakedFn @private = fn void(DString* out, void* asset);

alias ReadBakedFn @private = fn void?(assets::Registry* registry, char[] data, void* asset);

alias FreeFieldsFn @private = fn void(Allocator allocator, void* asset);

// --- Public API ---

// `BakedAsset` and not `Asset`, because C3 makes each function of a module that has the same name for its type: each
// JSON asset would have a baked form too.

<*
 Makes the loader of the struct `BakedAsset` for a file format that only the baker reads. An app loads the baked file,
 in which each handle is a user of its asset, as `assets::json_loader` says.

     assets::baked_loader{assets::Model}({ "glb", "gltf" }, &try_read_model)

 A field can be a number, an enum, a text, a slice, or a struct or an array of them.

 @param [in] extensions : "of the files that the loader reads, without the dot"
 @param load : "fills in the asset from what the person wrote, with all that it owns from the allocator of the registry"
 @param version : "a new number after a change of `load`, so that the cache does not count"
 @require extensions.len > 0 && extensions.len <= MAX_EXTENSIONS : "a loader has 1 to 4 extensions"
 @require load != null
*>
fn assets::Loader baked_loader(
    String[] extensions,
    assets::LoadFn{BakedAsset} load,
    ulong version = 0
) <BakedAsset>
{
    assets::Loader made = loader{BakedAsset}(extensions, load, &unload_fields{BakedAsset});
    made.form = { &write_asset{BakedAsset}, &try_read_asset{BakedAsset}, &free_fields{BakedAsset} };
    made.bake_version = version * 31 + baked_version{BakedAsset}();
    return made;
}

<*
 Makes a step for the type `Stepped`. It runs for each loader from `assets::baked_loader`.

     gem.register_bake_step(assets::bake_step{assets::Model}(&try_make_levels, VERSION));

 @require run != null
*>
fn assets::BakeStep bake_step(assets::BakeStepFn{Stepped} run, ulong version = 0) <Stepped>
{
    return { .name = Stepped::cname, .version = version, .run = (assets::UntypedStepFn)run };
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
        if (!entry.value.part && self.baker_of(&entry.value)) paths.push(entry.value.path);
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

<* @param [in] data : "what a file has" *>
fn bool is_baked(char[] data)
{
    return data.len >= BAKED_MARK.len && data[:BAKED_MARK.len] == BAKED_MARK[..];
}

// --- Private API ---

module magic::assets @private;
import std::collections::list, std::collections::object, std::core::dstring, std::hash::fnv64a, magic;

// --- Types ---

struct BakedReader
{
    Allocator allocator;
    char[] data; // What is not read. Not owned.
}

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
        if (loader.can_read(file.path) && file.has_meta_type(loader.name)) return loader.form.write ? loader : null;
    }
    return null;
}

<*
 Fills in `asset` from the data that the build baked, or that the loader bakes now.

 @param [&in] self
 @param [&inout] source
 @param part : "of the file; 0 for the asset itself"
 @param [&inout] asset
*>
fn void? Loader.try_fill(&self, assets::Source* source, uint part, void* asset) => @pool()
{
    if (!self.form.write) return part ? BAD_BAKED_DATA~ : self.load(source, asset);
    char[] data = source.data;
    if (!is_baked(data))
    {
        $if build::HOT_RELOAD:
            data = source.registry.try_bake_with(tmem, self, source.path)!;
        $else
            source.registry.log.error("The build did not bake '%s', and a release does not.", source.path);
            return NOT_BAKED~;
        $endif
    }
    return self.form.read(source.registry, try_find_part(data[BAKED_MARK.len..], part)!, asset);
}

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
    assets::Source source = {
        .registry = self, .id = self.id_of(path), .path = path, .meta = meta, .data = (char[])data
    };
    void* asset = self.new_asset(loader);
    defer alloc::free(self.allocator, asset);
    loader.load(&source, asset)!;
    defer loader.form.free(self.allocator, asset);

    List{DString} forms;
    forms.tinit();
    forms.push({}); // Of the asset itself, which each step can change.
    foreach (step : self.bake_steps)
    {
        if (step.name != loader.name) continue;
        char[] parts = step.run(&source, asset)!;
        for (sz i = 0; i < parts.len; i++)
        {
            void* part = parts.ptr + i * loader.size;
            forms.push(loader.form_of(part));
            loader.form.free(self.allocator, part);
        }
        alloc::free(self.allocator, parts.ptr);
    }
    forms[0] = loader.form_of(asset);

    DString made;
    made.tinit();
    made.append((String)BAKED_MARK[..]);
    foreach (baked : forms)
    {
        append_count(&made, baked.len());
        made.append(baked.str_view());
    }
    return (char[])made.copy_str(allocator);
}

<*
 @param [&in] self
 @param [&in] asset
 @return "from the temporary allocator"
*>
fn DString Loader.form_of(&self, void* asset)
{
    DString made;
    made.tinit();
    self.form.write(&made, asset);
    return made;
}

<*
 Gives the form of one part in the data of a baked file.

 @param [in] data : "what comes after `BAKED_MARK`"
 @return "a part of `data`"
 @return? BAD_BAKED_DATA
*>
fn char[]? try_find_part(char[] data, uint part)
{
    BakedReader reader = { .data = data };
    while (true)
    {
        sz size = reader.try_read_count(1)!;
        if (!part--) return reader.data[:size];
        reader.data = reader.data[size..];
    }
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
    ulong tools = self.version_of_steps(loader.name);
    graphics::ShaderCompiler* compiler = self.shader_compiler;
    if (compiler && loader.name == assets::Shader::cname) tools = tools * 31 + compiler.api.version(compiler);
    return string::tformat("%s %x %016x", loader.name, loader.bake_version, tools);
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

<*
 The `WriteBakedFn` of a type.

 @param [&inout] out
 @param [&in] asset
*>
fn void write_asset(DString* out, void* asset) <BakedAsset> => write_value{BakedAsset}(out, (BakedAsset*)asset);

<*
 The `ReadBakedFn` of a type. The asset owns nothing after a fault.

 @param [&inout] registry
 @param [in] data
 @param [&inout] asset
*>
fn void? try_read_asset(assets::Registry* registry, char[] data, void* asset) <BakedAsset>
{
    BakedAsset* made = asset;
    *made = {};
    defer catch free_fields{BakedAsset}(registry.allocator, made);
    BakedReader reader = { registry.allocator, data };
    try_read_baked{BakedAsset}(&reader, made)!;
    try_use_fields{BakedAsset}(registry, made)!;
}

<*
 The `FreeFieldsFn` of a type. It unloads no asset, because what the baker reads is a user of none.

 @param [&inout] asset
*>
fn void free_fields(Allocator allocator, void* asset) <BakedAsset>
{
    object::recursively_free{BakedAsset}(allocator, (BakedAsset*)asset);
}

<*
 Gives a number that is new after a change of the baked form or of the fields of the type. A release bakes nothing, so
 it gives 0.
*>
fn ulong baked_version() <BakedAsset>
{
    $if build::HOT_RELOAD:
        return add_layout{BakedAsset}(fnv64a::hash($embed("baker.c3")));
    $else
        return 0;
    $endif
}

<* Gives `version` with the names and the kinds of all that `BakedValue` has. *>
fn ulong add_layout(ulong version) <BakedValue>
{
    version = version * 31 + (ulong)BakedValue::kind.ordinal * 31 + BakedValue::size;
    $switch BakedValue::kind:
        $case STRUCT:
            $foreach $member : BakedValue::members:
                version = add_layout{$member.type}(version * 31 + fnv64a::hash($member.name));
            $endforeach
        $case ENUM:
            foreach (name : BakedValue::names) version = version * 31 + fnv64a::hash(name);
        $case SLICE:
        $case ARRAY:
        $case VECTOR:
        $case TYPEDEF:
        $case CONSTDEF:
            version = add_layout{BakedValue::inner}(version);
        $default:
    $endswitch
    return version;
}

<* Says if a copy of the bytes of a value is a copy of the value. *>
macro bool is_flat($Type) @const
{
    $switch $Type::kind:
        $case STRUCT:
            $foreach $member : $Type::members:
                $if !is_flat($member.type): return false; $endif
            $endforeach
            return true;
        $case ARRAY:
        $case VECTOR:
        $case TYPEDEF:
        $case CONSTDEF:
            return is_flat($Type::inner);
        $case BOOL:
        $case ENUM:
        $case SIGNED_INT:
        $case UNSIGNED_INT:
        $case FLOAT:
            return true;
        $default:
            return false;
    $endswitch
}

<*
 @param [&inout] out
 @param [&in] value
*>
fn void write_value(DString* out, BakedValue* value) <BakedValue>
{
    $if is_flat(BakedValue):
        append_data(out, value, BakedValue::size);
    $else
        $switch BakedValue::kind:
            $case STRUCT:
                $foreach $member : BakedValue::members:
                    write_value{$member.type}(out, &value.$member);
                $endforeach
            $case ARRAY:
                foreach (&item : *value) write_value{BakedValue::inner}(out, item);
            $case TYPEDEF:
                var $Inner = BakedValue::inner;
                write_value{$Inner}(out, ($Inner*)value);
            $case SLICE:
                var $Item = BakedValue::inner;
                append_count(out, (sz)value.len);
                $if is_flat($Item):
                    append_data(out, value.ptr, (sz)value.len * $Item::size);
                $else
                    foreach (&item : *value) write_value{$Item}(out, item);
                $endif
            $default:
                $error "The baked form has no place for a field of the type " +++ BakedValue::qname +++ ".";
        $endswitch
    $endif
}

<* @param [&inout] out *>
fn void append_count(DString* out, sz count)
{
    uint written = (uint)count;
    append_data(out, &written, uint::size);
}

<*
 @param [&inout] out
 @param [in] data
*>
fn void append_data(DString* out, void* data, sz size) => out.append((String)((char*)data)[:size]);

<*
 @param [&inout] reader
 @param [&inout] value : "its slices are not freed first; the caller frees them, also after a fault"
 @return? BAD_BAKED_DATA
*>
fn void? try_read_baked(BakedReader* reader, BakedValue* value) <BakedValue>
{
    $if is_flat(BakedValue):
        reader.try_read(value, BakedValue::size)!;
    $else
        $switch BakedValue::kind:
            $case STRUCT:
                $foreach $member : BakedValue::members:
                    try_read_baked{$member.type}(reader, &value.$member)!;
                $endforeach
            $case ARRAY:
                foreach (&item : *value) try_read_baked{BakedValue::inner}(reader, item)!;
            $case TYPEDEF:
                var $Inner = BakedValue::inner;
                try_read_baked{$Inner}(reader, ($Inner*)value)!;
            $case SLICE:
                var $Item = BakedValue::inner;
                // An item that is not flat has a count.
                sz count = reader.try_read_count(is_flat($Item) ? $Item::size : uint::size)!;
                *value = alloc::new_array(reader.allocator, $Item, count);
                $if is_flat($Item):
                    reader.try_read(value.ptr, count * $Item::size)!;
                $else
                    foreach (&item : *value) try_read_baked{$Item}(reader, item)!;
                $endif
            $default:
        $endswitch
    $endif
}

<*
 @param [&inout] self
 @param [out] to
 @return? BAD_BAKED_DATA : "the data stops before"
*>
fn void? BakedReader.try_read(&self, void* to, sz size)
{
    if (size > self.data.len) return BAD_BAKED_DATA~;
    if (!size) return;
    mem::copy(to, self.data.ptr, size);
    self.data = self.data[size..];
}

<*
 @param [&inout] self
 @param least : "what one of the counted things takes at least, so that a bad count allocates nothing"
 @return? BAD_BAKED_DATA
*>
fn sz? BakedReader.try_read_count(&self, sz least)
{
    uint count;
    self.try_read(&count, uint::size)!;
    if (count * least > self.data.len) return BAD_BAKED_DATA~;
    return count;
}
