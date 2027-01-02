<* The asset types, the loaders and the files that the assets tests share. *>
module magic::tests::assets;
import std::core::dstring, magic, magic::tests::assets::other;

// --- Constants and faults ---

const assets::Handle{Note} FIRST = { 1 };

const assets::Handle{Note} SECOND = { 2 };

const assets::Handle{Page} PAGE = { 3 };

const FakeFile FIRST_FILE = { "first.txt", "one" };

const FakeFile FIRST_META = { "first.txt.meta", `{ "id": 1, "type": "Note" }` };

const FakeFile[*] NOTE_WITH_NO_TYPE = { FIRST_FILE, { "first.txt.meta", `{ "id": 1 }` } };

const FakeFile PAGE_FILE = { "deep/a.page", "" };

const FakeFile PAGE_META = { "deep/a.page.meta", `{ "id": 3, "type": "Page" }` };

// --- Types ---

<* An asset that keeps what its file holds, after a mark of the loader that made it. *>
struct Note
{
    String text; // Owned.
}

<* An asset from JSON. *>
struct Tint
{
    int value;
}

<* An asset that needs a `Note`. *>
struct Page
{
    assets::Handle{Note} note;
}

// --- Public API ---

fn assets::Loader note_loader() => assets::loader{Note}({ "txt", "md" }, &try_load_note, &unload_note);

fn assets::Loader meta_loader() => assets::loader{Note}({ "txt" }, &try_load_meta, &unload_note);

fn assets::Loader page_loader() => assets::loader{Page}({ "page" }, &try_load_page, &unload_page);

<* Runs the body with the registry of an app that has `files` and a loader for notes and pages. *>
macro @with_assets(FakeFile[] files; @body(assets::Registry* registry, Machine* machine))
{
    support::@with_app(files: files; app::Application* app, Machine* machine)
    {
        app.assets.register_loader(note_loader());
        app.assets.register_loader(page_loader());
        @body(&app.assets, machine);
    };
}

<*
 The text of a note that is in use, or "" if it is not.

 @param [&inout] registry
*>
fn String text_of(assets::Registry* registry, assets::Handle{Note} handle)
{
    Note*? note = assets::try_get(registry, handle);
    if (catch note) return "";
    return note.text;
}

<*
 Gives the baked file of an asset that has only a text, such as a `Note`, with the texts of its parts after it.

 @return "from the temporary allocator"
*>
fn String baked_file(String... texts)
{
    DString file;
    file.tinit();
    file.append((String)assets::BAKED_MARK[..]);
    foreach (text : texts)
    {
        append_number(&file, (uint)text.len + uint::size); // The size of the form: a text with its size.
        append_number(&file, (uint)text.len);
        file.append(text);
    }
    return file.str_view();
}

// --- Private API ---

<* @param [&inout] file *>
fn void append_number(DString* file, uint number) => file.append((String)((char*)&number)[:uint::size]);

<*
 @param [&in] source
 @param [&inout] note
*>
fn void? try_load_note(assets::Source* source, Note* note)
{
    if (!source.data.len) return NOT_FOUND~;
    note.text = ((String)source.data).copy(source.registry.allocator);
}

<*
 @param [&inout] registry
 @param [&inout] note
*>
fn void unload_note(assets::Registry* registry, Note* note) => note.text.free(registry.allocator);

<*
 Keeps the text of the meta file in place of the data.

 @param [&in] source
 @param [&inout] note
*>
fn void? try_load_meta(assets::Source* source, Note* note)
{
    note.text = source.meta.copy(source.registry.allocator);
}

<*
 @param [&in] source
 @param [&inout] page
*>
fn void? try_load_page(assets::Source* source, Page* page)
{
    page.note = FIRST;
    assets::try_load(source.registry, page.note)!;
}

<*
 @param [&inout] registry
 @param [&in] page
*>
fn void unload_page(assets::Registry* registry, Page* page) => assets::unload(registry, page.note);

<*
 @param [&in] source
 @param [&inout] page
*>
fn void? try_load_itself(assets::Source* source, Page* page) => (void)assets::try_load(source.registry, PAGE)!;

<*
 @param [&in] source
 @param [&inout] page
*>
fn void? try_load_itself_if_it_has_text(assets::Source* source, Page* page)
{
    if (source.data.len) try_load_itself(source, page)!;
}

<*
 @param [&in] source
 @param [&inout] page
*>
fn void? try_load_empty_page(assets::Source* source, Page* page)
{
    page.note = FIRST;
}

<*
 Breaks the rule that an `UnloadFn` loads nothing.

 @param [&inout] registry
 @param [&in] page
*>
fn void unload_page_with_a_load(assets::Registry* registry, Page* page) => (void)assets::try_load(registry, page.note);

<*
 @param [&in] source
 @param [&inout] page
*>
fn void? try_load_page_and_register(assets::Source* source, Page* page)
{
    source.registry.register_loader(page_loader());
}

<*
 @param [&in] source
 @param [&inout] note
*>
fn void? try_load_other(assets::Source* source, other::Note* note)
{
    note.lines = 1;
}

<* A type that has the name of an asset type of the tests, in a different module. *>
module magic::tests::assets::other;

struct Note
{
    int lines;
}
