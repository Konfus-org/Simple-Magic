<*
 The baker: it makes normal asset files from what a person made, such as a compiled shader, or a model with its simpler
 versions. An asset type bakes if it has a bake step. That is the only way to bake.

 For the type `Model` and the file `Trees/Fir.fbx`, the folder of the baked files gets:

     Trees/Fir.fbx.model     Trees/Fir.fbx.model.meta        With the id of `Fir.fbx`. An app loads it in its place.
     Trees/Fir.fbx.1.model   Trees/Fir.fbx.1.model.meta      The first asset that a step added, with an id of its own.
     Trees/Fir.fbx.baked                                     What they are made of, to bake only after a change.

 A release has no baker. Its folder of assets has the baked files in place of `Fir.fbx`, and it loads them as it loads
 each other asset.
*>
module magic::assets;
import std::collections::list, std::core::dstring, magic;

// --- Constants and faults ---

<* The file has a mistake. The log says which one. *>
excuse NOT_BAKED;

// --- Types ---

<* What the option `--bake` asks for. *>
struct BakeRequest
{
    bool is_due;
    String output; // A copy of the folder of the assets, which gets the baked files. Empty for none. Not owned.
}

<* One step of the bake of an asset type. Make it with `assets::bake_step`. A type can have more than one. *>
struct BakeStep
{
    String name; // The name of the asset type, as `Loader.name` has it. Not owned.
    String extension; // Of the baked files, with the dot. Not owned.
    ulong version;
    assets::UntypedStepFn run;
    assets::WriteFn write;
}

<*
 Changes `asset` before the baker writes it. The baked meta file gets the traits of the asset as the step leaves them. A
 step logs each mistake with the path. It reads a different file only with
 `bake.source.registry.files.try_read_text`, so that a change of that file bakes the asset again.

 @param [&inout] bake
 @param [&inout] asset : "what it owns is from the allocator of the registry"
*>
alias BakeStepFn <Stepped> = fn void?(assets::Bake* bake, Stepped* asset);

<* A `BakeStepFn` of any type. *>
alias UntypedStepFn @private = fn void?(assets::Bake* bake, void* asset);

<* The method `write` of any type. *>
alias WriteFn @private = fn void(DString* out, void* asset);

<* One asset while it bakes. *>
struct Bake
{
    assets::Source source; // What the person wrote.
    List{DString} added; // The files of the added assets. Owned.
}

// --- Public API ---

<*
 Makes a step for the type `Stepped`, whose assets then bake. The steps of a type run in the order in which they were
 registered.

 The type must have a method `fn void write(&self, DString* out)`, which writes the baked file. Its extension
 is the name of the type in small letters, and a loader of the type must read it. `assets::write_json` can write most
 types.

     gem.register_bake_step(assets::bake_step{assets::Model}(&try_make_levels, VERSION));

 @param version : "a new number after a change of `run`, so that the assets of the type bake again"
 @require run != null
*>
fn assets::BakeStep bake_step(assets::BakeStepFn{Stepped} run, ulong version = 0) <Stepped>
{
    $assert $defined(Stepped.write) : "A type that bakes must have a method `write`.";
    return {
        .name = Stepped::cname,
        .extension = "." +++ Stepped::name,
        .version = version,
        .run = (assets::UntypedStepFn)run,
        .write = &write_stepped{Stepped},
    };
}

<*
 Writes one more asset beside the one that bakes, such as a simpler version of a model. Keep the handle in a trait, so
 that an app can find the asset. Do not write the id in a file of a person: an app that is not a release knows the asset
 only after the first load of the one that bakes, or the first look for a trait of it.

 @param [&inout] self
 @param [&in] asset : "of the type that bakes"
 @return "a handle that stays the same after the next bake, if the step adds the assets in the same order"
*>
macro Bake.add(&self, asset)
{
    DString file;
    file.init(mem);
    asset.write(&file);
    self.added.push(file);
    return (assets::Handle{$Typeof(*asset)}){ added_id(self.source.id, (uint)self.added.len()) };
}

<*
 Bakes the asset file at `path`, if its type has a step and the baked file is not there or is old. The registry calls it
 before each load. In a release, it does nothing.

 @param [&inout] registry
 @return "the path of the file to load: the baked file, or `path`; from the temporary allocator"
 @return? NOT_BAKED
*>
fn String? bake(assets::Registry* registry, String path)
{
    $if build::CAN_BAKE: return registry.try_bake(path); $else return path; $endif
}

<*
 Adds `step`. The assets of its type in use load again at the next `try_get`. In a release, it does nothing. A gem calls
 `Gem.register_bake_step`.

 @param [&inout] self
 @require step.run != null
 @require !self.is_busy() : "a loader must not add a step"
*>
fn void Registry.register_bake_step(&self, assets::BakeStep step)
{
    $if build::CAN_BAKE:
        self.drop_baked(step.name); // Before the step is there, because it says which loader frees them.
        self.bake_steps.register(step);
    $endif
}

<*
 Removes `step`. The assets of its type in use load again at the next `try_get`.

 @param [&inout] self
 @require !self.is_busy() : "a loader must not remove a step"
*>
fn void Registry.unregister_bake_step(&self, assets::BakeStep step)
{
    $if build::CAN_BAKE:
        self.drop_baked(step.name);
        self.bake_steps.unregister(step);
    $endif
}

// --- Private API ---

module magic::assets @private;
import std::collections::list, std::core::dstring, std::hash::fnv64a, magic;

<*
 @param [&in] self
 @param [&in] other
*>
fn bool BakeStep.is_same(&self, assets::BakeStep* other) => self.run == other.run;

<* The bit in the id of each added asset, so that it is not in the range of the ids that a person counts up. *>
const ulong ADDED_BIT = 1UL << 62;

<* Gives the id of an asset that a step added. It is the same in each bake and on each machine. *>
fn ulong added_id(ulong id, uint number)
{
    ulong[2] key = { id, number };
    return (fnv64a::hash(((char*)&key)[:ulong[2]::size]) & (ADDED_BIT - 1)) | ADDED_BIT;
}

<*
 @param [&inout] out
 @param [&in] asset
*>
fn void write_stepped(DString* out, void* asset) <Stepped> => ((Stepped*)asset).write(out);

<*
 Frees the assets of a type that bakes or stops to bake.

 @param [&inout] self
*>
fn void Registry.drop_baked(&self, String name)
{
    self.retry_failed();
    self.by_id.@each_entry(; entry)
    {
        if (entry.value.asset_type == name) self.drop_asset(&entry.value);
        entry.value.free_traits(self.allocator); // A step can change them, also the ones of an asset with no user.
    };
}

<*
 Says if the baker made the file.

 @param [&in] self
*>
fn bool Registry.is_baked(&self, String path)
{
    String folder = self.baked_folder;
    return path.len > folder.len && path.starts_with(folder) && path[folder.len] == '/';
}

<* What the baker of an app has. A release registers no step, so nothing bakes there. *>
module magic::assets @private;
import std::collections::list, std::core::dstring, std::hash::fnv64a, magic;

<*
 @param [&inout] self
 @return "from the temporary allocator, or `path`"
 @return? NOT_BAKED
*>
fn String? Registry.try_bake(&self, String path)
{
    ulong id = self.id_of(path);
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file) return path;
    assets::BakeStep* step = self.step_for(file);
    if (!step) return path;

    String target = self.target_of(path);
    @pool()
    {
        List{platform::FileRead} reads;
        reads.init(mem); // Not the temporary allocator, because a loader can read in a `@pool` of its own.
        defer
        {
            foreach (read : reads) read.path.free(mem);
            reads.free();
        }
        assets::Loader* loader = self.baker_of(file);
        uint? count = self.try_read_record(loader, target);
        bool is_new = @catch(count) != (fault){};
        if (is_new)
        {
            self.log.info("Baking '%s'.", path);
            List{platform::FileRead}* outer = self.files.reads;
            self.files.reads = &reads;
            count = self.try_make(loader, step, id, file, target);
            self.files.reads = outer;
            // Also after a mistake, which can be in one of the files: a change of it then loads the asset again.
            String result = string::tformat("adds %d", count) ?? "failed";
            self.write_record(loader, target, reads.array_view(), result);
        }
        if (catch err = count)
        {
            self.log.error("'%s' is not baked: %s.", path, err);
            return NOT_BAKED~;
        }
        self.find_added(id, step, target, count, is_new);
    };
    return baked_path(target, 0, step);
}

<*
 Gives the first step of a file, or null if it does not bake.

 @param [&in] self
 @param [&in] file
*>
fn assets::BakeStep* Registry.step_for(&self, assets::File* file)
{
    if (self.is_baked(file.path)) return null;
    assets::Loader* baker = self.baker_of(file);
    return baker ? self.step_of(baker.name) : null;
}

<*
 Gives the loader of what the person made, or null.

 @param [&in] self
 @param [&in] file
*>
fn assets::Loader* Registry.baker_of(&self, assets::File* file)
{
    if (file.asset_type.len) return self.reader_of(file.asset_type, file.path);
    foreach_r (&loader : self.loaders.items) if (loader.can_read(file.path)) return loader;
    return null;
}

<*
 Gives the path of the asset file `path` in the folder of the baked files.

 @param [&in] self
 @return "from the temporary allocator"
*>
fn String Registry.target_of(&self, String path)
{
    return string::tformat("%s%s", self.baked_folder, path[self.folder.len..]);
}

<*
 Gives the path of a baked file.

 @param target : "the path of the asset file, in the folder of the baked files"
 @param number : "of the added asset; 0 for the asset itself"
 @return "from the temporary allocator"
*>
fn String baked_path(String target, uint number, assets::BakeStep* step)
{
    String extension = step.extension.to_lower_tcopy();
    return number ? string::tformat("%s.%d%s", target, number, extension) : string::tformat("%s%s", target, extension);
}

<*
 Loads what the person made, runs the steps and writes the baked files.

 @param [&inout] self
 @param [&in] loader
 @param [&in] first : "the first step of the type"
 @param [&inout] file
 @return "the number of the added assets"
*>
fn uint? Registry.try_make(
    &self,
    assets::Loader* loader,
    assets::BakeStep* first,
    ulong id,
    assets::File* file,
    String target
) => @pool()
{
    assets::FileState before = file.state;
    file.state = BAKING;
    file.free_traits(self.allocator); // They can be from before the last save.
    defer
    {
        file.free_traits(self.allocator); // The baked meta file has them now.
        file.state = before;
    }
    String path = file.path;
    String data = self.files.try_read_text(tmem, path)!;
    String meta = self.files.try_read_text(tmem, string::tformat("%s%s", path, META_EXT))!;
    Bake bake = {
        .source = { .registry = self, .id = id, .path = path, .meta = meta, .data = (char[])data }
    };
    bake.added.init(mem);
    defer
    {
        foreach (added : bake.added) added.free();
        bake.added.free();
    }

    void* asset = self.new_asset(loader);
    defer alloc::free(self.allocator, asset);
    loader.load(&bake.source, asset)!;
    defer if (loader.unload) loader.unload(self, asset);
    foreach (step : self.bake_steps.items) if (step.name == loader.name) step.run(&bake, asset)!;

    self.files.delete_file(record_of(target)); // First, so that a write that stops part way bakes again.
    self.files.create_dir(target[:target.rindex_of_char('/') ?? 0]);
    DString main;
    main.tinit();
    first.write(&main, asset);
    self.try_write(baked_path(target, 0, first), main.str_view(), file.baked_meta(meta)!)!;
    foreach (i, added : bake.added)
    {
        String added_meta = string::tformat(`{ "id": %d }`, added_id(id, (uint)i + 1));
        self.try_write(baked_path(target, (uint)i + 1, first), added.str_view(), added_meta)!;
    }
    return (uint)bake.added.len();
}

<*
 Gives the meta file of the baked asset: the one of the person, with the traits as the steps left them.

 @param [&in] self
 @param meta : "what the person wrote"
 @return "from the temporary allocator"
*>
fn String? File.baked_meta(&self, String meta)
{
    DString made;
    made.tinit();
    foreach (entry : try_split_json(meta)!)
    {
        if (!self.has_trait(entry.name)) append_entry(&made, entry.name, (String)entry.value);
    }
    for (FileTrait* trait = self.traits; trait; trait = trait.next)
    {
        if (!trait.data) continue;
        DString json;
        json.tinit();
        trait.type.write(&json, trait.data);
        append_entry(&made, utils::short_name(trait.type.name), json.str_view());
    }
    made.append(" }\n");
    return made.str_view();
}

<*
 @param [&in] self
 @param name : "without the module"
*>
fn bool File.has_trait(&self, String name)
{
    for (FileTrait* trait = self.traits; trait; trait = trait.next)
    {
        if (trait.data && utils::short_name(trait.type.name) == name) return true;
    }
    return false;
}

<* @param [&inout] meta *>
fn void append_entry(DString* meta, String name, String value)
{
    meta.append(meta.len() ? ", " : "{ ");
    write_json{String}(meta, &name);
    meta.appendf(": %s", value);
}

<*
 Writes an asset file and its meta file.

 @param [&inout] self
 @return? NOT_BAKED
*>
fn void? Registry.try_write(&self, String path, String data, String meta)
{
    String meta_path = string::tformat("%s%s", path, META_EXT);
    if (self.replace_file(path, data) && self.replace_file(meta_path, meta)) return;
    self.log.error("Cannot write '%s'.", path);
    return NOT_BAKED~;
}

<* @param [&inout] self *>
fn bool Registry.replace_file(&self, String path, String data)
{
    self.files.delete_file(path); // A write goes to the end of the file.
    return self.files.write_file(path, (char[])data);
}

<*
 Makes each added asset known to the registry. In a release, the search for the assets finds them.

 @param [&inout] self
 @param [&in] step
 @param is_new : "true if the baker wrote the files now, so that the ones in use load again"
*>
fn void Registry.find_added(&self, ulong id, assets::BakeStep* step, String target, uint count, bool is_new)
{
    for (uint i = 1; i <= count; i++)
    {
        String path = baked_path(target, i, step);
        assets::File*? known = self.by_id.get_ref(added_id(id, i));
        if (try known && known.path == path)
        {
            if (!is_new) continue;
            (void)self.refresh(known); // The log says why it did not load.
            continue;
        }
        (void)self.add_file(path);
    }
    self.lose_added(id, count + 1); // The ones that the steps no longer add.
}

<*
 @param [&inout] self
 @param id : "of the asset that baked"
 @param first : "the number of the first added asset that goes"
*>
fn void Registry.lose_added(&self, ulong id, uint first)
{
    for (uint i = first; true; i++)
    {
        assets::File*? gone = self.by_id.get_ref(added_id(id, i));
        if (catch gone) return;
        if (gone.state != MISSING) self.lose_file(gone);
    }
}

<*
 Does what the option `--bake` asks for. The log has the mistakes of all the files.

 @param [&inout] self
 @param output : "a copy of the folder of the assets, which gets the baked files in place of the others; empty for none"
 @return "false if a file is not baked"
*>
fn bool Registry.bake_all(&self, String output) => @pool()
{
    List{String} paths;
    paths.tinit();
    // A copy, because a bake can take the path away from an asset that a step no longer adds.
    self.by_id.@each_entry(; entry) { if (entry.value.path.len) paths.push(entry.value.path.tcopy()); };
    bool is_right = true;
    foreach (path : paths) if (catch bake(self, path)) is_right = false;
    if (!is_right || !output.len) return is_right;

    if (self.is_own_folder(output))
    {
        self.log.error("'%s' is the folder of the assets, and not a copy of it.", output);
        return false;
    }
    // All of them before the first copy, because a baked file can have the name of a different file of the person.
    foreach (path : paths)
    {
        assets::File*? file = self.by_id.get_ref(self.id_of(path));
        if (catch file) continue; // A file that a step no longer adds.
        if (!self.step_for(file)) continue;
        String name = path[self.folder.len..];
        self.files.delete_file(string::tformat("%s%s", output, name));
        self.files.delete_file(string::tformat("%s%s%s", output, name, META_EXT));
    }
    foreach (path : paths) if (!self.copy_baked(path, output)) is_right = false;
    return is_right;
}

<*
 Says if `output` is the folder of the assets, also by a different path. A bake would delete the files of the person.

 @param [&inout] self
*>
fn bool Registry.is_own_folder(&self, String output) => @pool()
{
    const String PROBE = "/magic.probe";
    String path = string::tformat("%s%s", output, PROBE);
    self.replace_file(path, "probe");
    bool is_own = self.files.has_file(string::tformat("%s%s", self.folder, PROBE));
    self.files.delete_file(path);
    return is_own;
}

<*
 Puts the baked files of one asset in `output`.

 @param [&inout] self
 @return "false if a file is not there; the log says which one"
*>
fn bool Registry.copy_baked(&self, String path, String output) => @pool()
{
    ulong id = self.id_of(path);
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file) return true; // A file that a step added, or that is gone.
    assets::BakeStep* step = self.step_for(file);
    if (!step) return true;

    String name = path[self.folder.len..];
    List{String} names; // In each of the two folders.
    names.tinit();
    names.push(baked_path(name, 0, step));
    for (uint i = 1; true; i++)
    {
        assets::File*? added = self.by_id.get_ref(added_id(id, i));
        if (catch added) break;
        if (added.state == MISSING) break;
        names.push(baked_path(name, i, step));
    }
    foreach (baked : names)
    {
        foreach (extension : (String[2]){ "", META_EXT })
        {
            String from = string::tformat("%s%s%s", self.baked_folder, baked, extension);
            String to = string::tformat("%s%s%s", output, baked, extension);
            if (self.files.copy_file(from, to)) continue;
            self.log.error("Cannot write '%s'.", to);
            return false;
        }
    }
    return true;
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

<*
 Loads each asset in use again that is made of the file at `path`, but not the asset of that file.

 @param [&inout] self
*>
fn void Registry.reload_users_of(&self, String path) => @pool()
{
    List{String} users;
    users.tinit();
    self.by_id.@each_entry(; entry)
    {
        // A copy, because a reload can change the path.
        if (self.is_made_of(&entry.value, path)) users.push(entry.value.path.tcopy());
    };
    foreach (user : users) self.reload(user);
}

<*
 Says if the record of the last bake has the file at `path`. Only the record has it, because such a file, as one that a
 shader includes, can have no meta file and thus no id. An asset with no user counts, because one that its bake added
 can have some.

 @param [&in] self
 @param [&in] file
*>
fn bool Registry.is_made_of(&self, assets::File* file, String path) => @pool()
{
    if (!file.path.len || file.path == asset_path(path) || !self.step_for(file)) return false;
    String? record = self.files.try_read_text(tmem, record_of(self.target_of(file.path)));
    if (catch record) return false;
    foreach (line : record.tsplit("\n"))
    {
        if (line.len >= PATH_IN_LINE && plain_path(line[PATH_IN_LINE..]) == path) return true;
    }
    return false;
}

<*
 Gives the path of the record of a bake. It has the version of the baker, the hash of each file that went in, and the
 number of the added assets:

     magic.assets.Model 0 4f1be0aa27c0d3c5
     9ae16a3b2f90404f Assets/Trees/Fir.fbx
     05b4a1ff2b1e7c10 Assets/Trees/Fir.fbx.meta
     adds 3

 The last line is `failed` after a bake with a mistake. Such a record only says which files the asset is made of.

 @return "from the temporary allocator"
*>
fn String record_of(String target) => string::tformat("%s.baked", target);

<*
 Gives the first line of a record, which is new after a change of what bakes.

 @param [&in] self
 @param [&in] loader
 @return "from the temporary allocator"
*>
fn String Registry.baker_line(&self, assets::Loader* loader)
{
    ulong tools = self.version_of_steps(loader.name) * 31 + core_version();
    graphics::ShaderCompiler* compiler = self.shader_compiler;
    if (compiler && loader.name == assets::Shader::cname) tools = tools * 31 + compiler.api.version(compiler);
    return string::tformat("%s %x %016x", loader.name, loader.version, tools);
}

<* Gives the hash of the files of the core that say what a baked file has. *>
fn ulong core_version()
{
    ulong version = fnv64a::hash($embed("baker.c3"));
    version = version * 31 + fnv64a::hash($embed("json.c3"));
    version = version * 31 + fnv64a::hash($embed("model.c3"));
    return version * 31 + fnv64a::hash($embed("shader.c3"));
}

<* Where the path starts in the line of a file, after the hash. *>
const usz PATH_IN_LINE = 17;

<* @return "the line of a file in a record, from the temporary allocator" *>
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
 Reads the record of a bake, if it fits the files as they are now.

 @param [&in] self
 @param [&in] loader
 @return "the number of the added assets"
 @return? NOT_FOUND, platform::FILE_NOT_FOUND
*>
fn uint? Registry.try_read_record(&self, assets::Loader* loader, String target) => @pool()
{
    String rest = self.files.try_read_text(tmem, record_of(target))!;
    if (try_take_line(&rest)! != self.baker_line(loader)) return NOT_FOUND~;
    while (true)
    {
        String line = try_take_line(&rest)!;
        if (line.starts_with("adds "))
        {
            uint count = line[5..].to_uint()!;
            assets::BakeStep* step = self.step_of(loader.name);
            // A person can delete one of them.
            for (uint i; i <= count; i++) if (!self.has_files(baked_path(target, i, step))) return NOT_FOUND~;
            return count;
        }
        if (line.len <= PATH_IN_LINE) return NOT_FOUND~;
        String path = line[PATH_IN_LINE..];
        if (line != need_line({ path, self.hash_of(path) })) return NOT_FOUND~;
    }
}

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
 @param [&inout] self
 @param [&in] loader
 @param [in] needs
 @param result : "the last line"
*>
fn void Registry.write_record(
    &self,
    assets::Loader* loader,
    String target,
    platform::FileRead[] needs,
    String result
) => @pool()
{
    DString record;
    record.tinit();
    record.appendf("%s\n", self.baker_line(loader));
    foreach (need : needs) record.appendf("%s\n", need_line(need));
    record.appendf("%s\n", result);
    self.files.create_dir(target[:target.rindex_of_char('/') ?? 0]);
    self.replace_file(record_of(target), record.str_view()); // Without it, the asset bakes again at the next load.
}

<*
 Gives a number that is new after a change of the steps of one asset type.

 @param [&in] self
 @param name : "of the asset type"
*>
fn ulong Registry.version_of_steps(&self, String name)
{
    ulong version;
    foreach (step : self.bake_steps.items) if (step.name == name) version = version * 31 + step.version + 1;
    return version;
}
