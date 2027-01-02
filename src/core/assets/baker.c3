<*
 The baker: it makes normal asset files from what a person made, such as a compiled shader, or a model with its simpler
 versions. An asset type bakes if it has a baker. That is the only way to bake.

 For the type `Model` and the file `Trees/Fir.fbx`, the folder of the baked files gets:

     Trees/Fir.fbx.model     Trees/Fir.fbx.model.meta        With the id of `Fir.fbx`. An app loads it in its place.
     Trees/Fir.fbx.1.model   Trees/Fir.fbx.1.model.meta      The first asset that a baker added, with an id of its own.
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

<*
 What bakes the assets of one type. Make one with `assets::baker`. A type can have more than one: each gets the asset as
 the one before it left it, in the order of the registration. The baker of a gem that reloads goes to the end. The
 assets then bake again in the new order, but only if the versions of the bakers are different.
*>
struct Baker
{
    TypeId type; // The asset type.
    String name; // Of the asset type, such as `Model`. Not owned.
    ulong version;
    assets::BakeFn{void} bake; // `void` for the same reason as in `Serializer`.
    void* state; // For `Bake.state`. `Gem.register` sets it. Not owned.
}

// `Baked` and not the name of `baker`, because `BakeFn{void}` would also make each function of that name for `void`.

<*
 Changes `asset`, and adds new ones with `bake.add`. It writes no file: the registry does that after the last baker.
 The baked meta file gets the traits of the asset as the bakers leave them. A baker logs each mistake with the path. It
 reads a different file only with `bake.source.registry.files.try_read_text`, so that a change of that file bakes the
 asset again.

 @param [&inout] bake
 @param [&inout] asset : "what it owns is from the allocator of the registry"
*>
alias BakeFn <Baked> = fn void?(assets::Bake* bake, Baked* asset);

<* One asset while it bakes. *>
struct Bake
{
    assets::Source source; // What the person wrote.
    void* state; // The state slot of the gem whose baker runs now. Null for a baker of the program. Not owned.
    List{DString} added; // The files of the added assets. Owned.
}

// --- Public API ---

<*
 Makes a baker for the type `Bakeable`.

 The extension of the baked file is the name of the type in small letters. A serializer of the type must save and load
 it, such as the one that `assets::json_serializer` gives.

     gem.register(assets::baker{assets::Model}(&try_make_levels, VERSION));

 @param version : "a new number after a change of `bake`, so that the assets of the type bake again"
 @require bake != null
*>
fn assets::Baker baker(assets::BakeFn{Bakeable} bake, ulong version = 0) <Bakeable>
{
    return {
        .type = type_id(Bakeable),
        .name = Bakeable::name,
        .version = version,
        .bake = (assets::BakeFn{void})bake,
    };
}

<*
 Writes one more asset beside the one that bakes, such as a simpler version of a model. Keep the handle in a trait, so
 that an app can find the asset. Do not write the id in a file of a person: an app that is not a release knows the asset
 only after the first load of the one that bakes, or the first look for a trait of it.

 @param [&inout] self
 @param [&in] asset : "of the type that bakes"
 @return "a handle that stays the same after the next bake, if the bakers add the assets in the same order"
*>
macro Bake.add(&self, asset)
{
    self.add_file(type_id($Typeof(*asset)), asset);
    return (assets::Handle{$Typeof(*asset)}){ added_id(self.source.id, (uint)self.added.len()) };
}

<*
 Bakes the asset file at `path`, if its type has a baker and the baked file is not there or is old. The registry calls
 it before each load. In a release, it does nothing.

 @param [&inout] registry
 @return "the path of the file to load: the baked file, or `path`; from the temporary allocator"
 @return? NOT_BAKED
*>
fn String? bake(assets::Registry* registry, String path)
{
    if (assets::Serializer* source = registry.find_unbaked(path))
    {
        registry.log.error("'%s' is not baked, and no gem here bakes a '%s'.", path, source.name);
        return NOT_BAKED~;
    }
    $if build::CAN_BAKE: return registry.try_bake(path); $else return path; $endif
}

<*
 Adds `baker`. The assets of its type in use load again at the next `try_get`. In a release, it does nothing. A gem
 calls `Gem.register`.

 @param [&inout] self
 @require baker.bake != null
 @require !self.is_busy() : "a serializer must not add a baker"
*>
fn void Registry.register_baker(&self, assets::Baker baker)
{
    $if build::CAN_BAKE:
        self.drop_baked(baker.type); // Before the baker is there, because it says which serializer frees them.
        self.bakers.register(baker);
    $endif
}

<*
 Removes `baker`. The assets of its type in use load again at the next `try_get`.

 @param [&inout] self
 @require !self.is_busy() : "a serializer must not remove a baker"
*>
fn void Registry.unregister_baker(&self, assets::Baker baker)
{
    $if build::CAN_BAKE:
        self.drop_baked(baker.type);
        self.bakers.unregister(baker);
    $endif
}

// --- Private API ---

module magic::assets @private;
import std::collections::list, std::core::dstring, std::hash::fnv64a, magic;

<*
 @param [&in] self
 @param [&in] other
*>
fn bool Baker.is_same(&self, assets::Baker* other) => self.bake == other.bake;

<* The bit in the id of each added asset, so that it is not in the range of the ids that a person counts up. *>
const ulong ADDED_BIT = 1UL << 62;

<* Gives the id of an asset that a baker added. It is the same in each bake and on each machine. *>
fn ulong added_id(ulong id, uint number)
{
    ulong[2] key = { id, number };
    return (fnv64a::hash(((char*)&key)[:ulong[2]::size]) & (ADDED_BIT - 1)) | ADDED_BIT;
}

<*
 @param [&inout] self
 @param type : "the asset type"
 @param [&in] asset
*>
fn void Bake.add_file(&self, TypeId type, void* asset)
{
    DString file;
    file.init(mem);
    assets::Serializer* serializer = self.source.registry.baked_serializer_of(type);
    // If nothing can save it, the baker cannot save the asset that bakes either, and the log says so.
    if (serializer && serializer.save) serializer.save(asset, &file);
    self.added.push(file);
}

<*
 Gives the extension of the baked files of a type, such as `.model` for `assets::Model`.

 @param name : "of the type"
 @return "from the temporary allocator"
*>
fn String baked_extension(String name) => string::tformat(".%s", name.to_lower_tcopy());

<*
 Gives the serializer that saves and loads the baked files of a type, or null.

 @param [&in] self
*>
fn assets::Serializer* Registry.baked_serializer_of(&self, TypeId type) => @pool()
{
    assets::Serializer* serializer = self.serializers.find(type);
    return serializer ? self.reader_of(type, baked_extension(serializer.name)) : null;
}

<*
 Frees the assets of a type that bakes or stops to bake.

 @param [&inout] self
*>
fn void Registry.drop_baked(&self, TypeId type)
{
    self.retry_failed();
    self.by_id.@each_entry(; entry)
    {
        if (entry.value.asset_type == type) self.drop_asset(&entry.value);
        entry.value.free_traits(self.allocator); // A baker can change them, also the ones of an asset with no user.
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

<* What the registry does with the bakers. A release registers none, so nothing bakes there. *>
module magic::assets @private;
import std::collections::list, std::core::dstring, std::encoding::json, std::hash::fnv64a, magic;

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
    assets::Serializer* source = self.source_serializer_of(file);
    if (!source) return path;

    String target = self.target_of(path);
    @pool()
    {
        List{platform::FileRead} reads;
        reads.init(mem); // Not the temporary allocator, because a serializer can read in a `@pool` of its own.
        defer
        {
            foreach (read : reads) read.path.free(mem);
            reads.free();
        }
        uint? count = self.try_read_record(source, target);
        bool is_new = @catch(count) != (fault){};
        if (is_new)
        {
            self.log.info("Baking '%s'.", path);
            List{platform::FileRead}* outer = self.files.reads;
            self.files.reads = &reads;
            count = self.try_make(source, id, file, target);
            self.files.reads = outer;
            // Also after a mistake, which can be in one of the files: a change of it then loads the asset again.
            String result = string::tformat("adds %d", count) ?? "failed";
            self.write_record(source, target, reads.array_view(), result);
        }
        if (catch err = count)
        {
            self.log.error("'%s' is not baked: %s.", path, err);
            return NOT_BAKED~;
        }
        self.find_added(id, source.name, target, count, is_new);
    };
    return baked_path(target, 0, source.name);
}

<*
 Gives the serializer of what the person made, or null if the file does not bake.

 @param [&in] self
 @param [&in] file
*>
fn assets::Serializer* Registry.source_serializer_of(&self, assets::File* file)
{
    if (self.is_baked(file.path)) return null;
    TypeId type = self.type_of(file);
    return self.bakers.find(type) ? self.reader_of(type, file.path) : null;
}

<*
 Gives the serializer of a file that is of no use before it bakes, if nothing bakes it, or null.

 @param [&in] self
*>
fn assets::Serializer* Registry.find_unbaked(&self, String path) => @pool()
{
    assets::File*? file = self.by_id.get_ref(self.id_of(path));
    if (catch file) return null;
    TypeId type = self.type_of(file);
    assets::Serializer* serializer = self.reader_of(type, path);
    if (!serializer || !serializer.needs_baker || self.bakers.find(type)) return null;
    return path.ends_with(baked_extension(serializer.name)) ? null : serializer;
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
 @param name : "of the asset type"
 @return "from the temporary allocator"
*>
fn String baked_path(String target, uint number, String name)
{
    String extension = baked_extension(name);
    return number ? string::tformat("%s.%d%s", target, number, extension) : string::tformat("%s%s", target, extension);
}

<*
 Loads what the person made, runs the bakers and writes the baked files.

 @param [&inout] self
 @param [&in] serializer
 @param [&inout] file
 @return "the number of the added assets"
*>
fn uint? Registry.try_make(
    &self,
    assets::Serializer* serializer,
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

    void* asset = self.new_asset(serializer);
    defer alloc::free(self.allocator, asset);
    serializer.load(&bake.source, asset)!;
    defer if (serializer.unload) serializer.unload(self, asset);
    foreach (baker : self.bakers.items)
    {
        if (baker.type != serializer.type) continue;
        bake.state = baker.state;
        baker.bake(&bake, asset)!;
    }

    self.files.delete_file(record_of(target)); // First, so that a write that stops part way bakes again.
    self.files.create_dir(target[:target.rindex_of_char('/') ?? 0]);
    self.try_save(baked_path(target, 0, serializer.name), serializer, asset, self.baked_meta(file, meta)!)!;
    foreach (i, added : bake.added)
    {
        String added_meta = string::tformat(`{ "id": %d }`, added_id(id, (uint)i + 1));
        self.try_write(baked_path(target, (uint)i + 1, serializer.name), added.str_view(), added_meta)!;
    }
    return (uint)bake.added.len();
}

<*
 Gives the meta file of the baked asset: the one of the person, with the traits as the bakers left them.

 @param [&in] self
 @param [&in] file
 @param meta : "what the person wrote"
 @return "from the temporary allocator"
*>
fn String? Registry.baked_meta(&self, assets::File* file, String meta)
{
    DString made;
    made.tinit();
    foreach (entry : try_split_json(meta)!)
    {
        if (!file.has_trait(entry.name)) append_entry(&made, entry.name, (String)entry.value)!;
    }
    for (FileTrait* trait = file.traits; trait; trait = trait.next)
    {
        if (!trait.data) continue;
        DString text;
        text.tinit();
        if (catch err = trait.type.write(trait.data, &text))
        {
            self.log.error("Cannot save the trait '%s' of '%s': %s.", trait.type.name, file.path, err);
            return err~;
        }
        append_entry(&made, trait.type.name, text.str_view())!;
    }
    made.append(" }\n");
    return made.str_view();
}

<*
 @param [&in] self
 @param name : "of the trait type"
*>
fn bool File.has_trait(&self, String name)
{
    for (FileTrait* trait = self.traits; trait; trait = trait.next)
    {
        if (trait.data && trait.type.name == name) return true;
    }
    return false;
}

<* @param [&inout] meta *>
fn void? append_entry(DString* meta, String name, String value)
{
    meta.append(meta.len() ? ", " : "{ ");
    json::marshal_to(meta, name)!;
    meta.appendf(": %s", value);
}

<*
 Saves an asset with the serializer that reads the baked file, and writes its meta file.

 @param [&inout] self
 @param [&in] source : "the serializer of what the person made"
 @param [&in] asset
 @return? NOT_BAKED
*>
fn void? Registry.try_save(
    &self,
    String path,
    assets::Serializer* source,
    void* asset,
    String meta
) => @pool()
{
    assets::Serializer* serializer = self.baked_serializer_of(source.type);
    if (!serializer || !serializer.save)
    {
        self.log.error("Cannot save '%s': no serializer of '%s' can do it.", path, source.name);
        return NOT_BAKED~;
    }
    DString data;
    data.tinit();
    serializer.save(asset, &data);
    self.try_write(path, data.str_view(), meta)!;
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
 @param name : "of the asset type"
 @param is_new : "true if the baker wrote the files now, so that the ones in use load again"
*>
fn void Registry.find_added(&self, ulong id, String name, String target, uint count, bool is_new)
{
    for (uint i = 1; i <= count; i++)
    {
        String path = baked_path(target, i, name);
        assets::File*? known = self.by_id.get_ref(added_id(id, i));
        if (try known && known.path == path)
        {
            if (!is_new) continue;
            (void)self.refresh(known); // The log says why it did not load.
            continue;
        }
        (void)self.add_file(path);
    }
    self.lose_added(id, count + 1); // The ones that the bakers no longer add.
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
 @return "false if a file is not baked, or did not load before"
*>
fn bool Registry.bake_all(&self, String output) => @pool()
{
    List{String} paths;
    paths.tinit();
    // A copy, because a bake can take the path away from an asset that a baker no longer adds.
    self.by_id.@each_entry(; entry) { if (entry.value.path.len) paths.push(entry.value.path.tcopy()); };
    bool is_right = true;
    foreach (path : paths) if (self.has_failed(path) || !@ok(bake(self, path))) is_right = false;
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
        if (catch file) continue; // A file that a baker no longer adds.
        if (!self.source_serializer_of(file)) continue;
        String name = path[self.folder.len..];
        self.files.delete_file(string::tformat("%s%s", output, name));
        self.files.delete_file(string::tformat("%s%s%s", output, name, META_EXT));
    }
    foreach (path : paths) if (!self.copy_baked(path, output)) is_right = false;
    return is_right;
}

<*
 Says if the asset at `path` did not load. A bake would only write the same mistake to the log again.

 @param [&in] self
*>
fn bool Registry.has_failed(&self, String path)
{
    assets::File*? file = self.by_id.get_ref(self.id_of(path));
    if (catch file) return false;
    return file.state == FAILED;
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
    if (catch file) return true; // A file that a baker added, or that is gone.
    assets::Serializer* source = self.source_serializer_of(file);
    if (!source) return true;

    String name = path[self.folder.len..];
    List{String} names; // In each of the two folders.
    names.tinit();
    names.push(baked_path(name, 0, source.name));
    for (uint i = 1; true; i++)
    {
        assets::File*? added = self.by_id.get_ref(added_id(id, i));
        if (catch added) break;
        if (added.state == MISSING) break;
        names.push(baked_path(name, i, source.name));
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
    if (!file.path.len || file.path == asset_path(path) || !self.source_serializer_of(file)) return false;
    String? record = self.files.try_read_text(tmem, record_of(self.target_of(file.path)));
    if (catch record) return false;
    foreach (line : record.tsplit("\n"))
    {
        if (line.len >= PATH_IN_LINE && plain_path(line[PATH_IN_LINE..]) == path) return true;
    }
    return false;
}

<*
 Gives the path of the record of a bake. The first line has the type id of the asset, the version of its serializer and
 the hash of what bakes it. Then come the hash of each file that went in, and the number of the added assets:

     2a61f075ad5a2d04 0 4f1be0aa27c0d3c5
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
 @param [&in] serializer
 @return "from the temporary allocator"
*>
fn String Registry.baker_line(&self, assets::Serializer* serializer)
{
    ulong tools = self.version_of_bakers(serializer.type) * 31 + core_version();
    assets::Serializer* saver = self.baked_serializer_of(serializer.type);
    if (saver) tools = tools * 31 + saver.version;
    return string::tformat("%016x %x %016x", (ulong)serializer.type, serializer.version, tools);
}

<* Gives the hash of the files of the core that say what a baked file has. *>
fn ulong core_version()
{
    ulong version = fnv64a::hash($embed("baker.c3"));
    version = version * 31 + fnv64a::hash($embed("trait.c3"));
    return version * 31 + fnv64a::hash($embed("bytes.c3"));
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
 @param [&in] serializer
 @return "the number of the added assets"
 @return? NOT_FOUND, platform::FILE_NOT_FOUND
*>
fn uint? Registry.try_read_record(&self, assets::Serializer* serializer, String target) => @pool()
{
    String rest = self.files.try_read_text(tmem, record_of(target))!;
    if (try_take_line(&rest)! != self.baker_line(serializer)) return NOT_FOUND~;
    while (true)
    {
        String line = try_take_line(&rest)!;
        if (line.starts_with("adds "))
        {
            uint count = line[5..].to_uint()!;
            // A person can delete one of them.
            for (uint i; i <= count; i++)
            {
                if (!self.has_files(baked_path(target, i, serializer.name))) return NOT_FOUND~;
            }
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
 @param [&in] serializer
 @param [in] needs
 @param result : "the last line"
*>
fn void Registry.write_record(
    &self,
    assets::Serializer* serializer,
    String target,
    platform::FileRead[] needs,
    String result
) => @pool()
{
    DString record;
    record.tinit();
    record.appendf("%s\n", self.baker_line(serializer));
    foreach (need : needs) record.appendf("%s\n", need_line(need));
    record.appendf("%s\n", result);
    self.files.create_dir(target[:target.rindex_of_char('/') ?? 0]);
    self.replace_file(record_of(target), record.str_view()); // Without it, the asset bakes again at the next load.
}

<*
 Gives a number that is new after a change of the bakers of one asset type.

 @param [&in] self
*>
fn ulong Registry.version_of_bakers(&self, TypeId type)
{
    ulong version;
    foreach (baker : self.bakers.items) if (baker.type == type) version = version * 31 + baker.version + 1;
    return version;
}
