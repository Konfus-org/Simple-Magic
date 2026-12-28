<* The asset types, the loaders and the files that the assets tests share. *>
module magic::tests::assets;
import magic, magic::tests::assets::other;

<* An asset that keeps what its file holds, after a mark of the loader that made it. *>
struct Note
{
    String text; // Owned.
}

<* An asset that needs a `Note`. *>
struct Page
{
    assets::Handle{Note} note;
}

const assets::Handle{Note} FIRST = { 1 };

const assets::Handle{Note} SECOND = { 2 };

const assets::Handle{Page} PAGE = { 3 };

const FakeFile FIRST_FILE = { "first.txt", "one" };

const FakeFile FIRST_META = { "first.txt.meta", `{ "id": 1, "type": "Note" }` };

const FakeFile PAGE_FILE = { "deep/a.page", "" };

const FakeFile PAGE_META = { "deep/a.page.meta", `{ "id": 3, "type": "Page" }` };

<*
 @param [&in] source
 @param [&inout] note
*>
fn void? load_note(assets::Source* source, Note* note)
{
    if (!source.data.len) return NOT_FOUND~;
    note.text = ((String)source.data).copy(source.registry.allocator);
}

<*
 @param [&inout] registry
 @param [&inout] note
*>
fn void free_note(assets::Registry* registry, Note* note) => note.text.free(registry.allocator);

<*
 Keeps the settings of the sidecar in place of the data.

 @param [&in] source
 @param [&inout] note
*>
fn void? load_settings(assets::Source* source, Note* note)
{
    note.text = source.settings.copy(source.registry.allocator);
}

<*
 @param [&in] source
 @param [&inout] page
*>
fn void? load_page(assets::Source* source, Page* page)
{
    page.note = FIRST;
    source.registry.load(page.note)!;
}

<*
 @param [&inout] registry
 @param [&in] page
*>
fn void free_page(assets::Registry* registry, Page* page) => registry.release(page.note);

<*
 @param [&in] source
 @param [&inout] page
*>
fn void? load_itself(assets::Source* source, Page* page) => (void)source.registry.load(PAGE)!;

<*
 @param [&in] source
 @param [&inout] page
*>
fn void? load_empty_page(assets::Source* source, Page* page)
{
    page.note = FIRST;
}

<*
 Breaks the rule that a `FreeFn` loads nothing.

 @param [&inout] registry
 @param [&in] page
*>
fn void free_page_with_a_load(assets::Registry* registry, Page* page) => (void)registry.load(page.note);

<*
 @param [&in] source
 @param [&inout] page
*>
fn void? load_page_and_register(assets::Source* source, Page* page)
{
    source.registry.register(page_loader());
}

fn assets::Loader note_loader() => assets::loader{Note}({ "txt", "md" }, &load_note, &free_note);

fn assets::Loader settings_loader() => assets::loader{Note}({ "txt" }, &load_settings, &free_note);

fn assets::Loader page_loader() => assets::loader{Page}({ "page" }, &load_page, &free_page);

<* Runs the body with the registry of an app that has `files` and a loader for notes and pages. *>
macro @with_assets(FakeFile[] files; @body(assets::Registry* registry, Machine* machine))
{
    support::@with_app(files: files; app::Application* app, Machine* machine)
    {
        app.assets.register(note_loader());
        app.assets.register(page_loader());
        @body(&app.assets, machine);
    };
}

<*
 The text of a note that is in use, or "" if it is not.

 @param [&inout] registry
*>
fn String text_of(assets::Registry* registry, assets::Handle{Note} handle)
{
    Note*? note = registry.get(handle);
    if (catch note) return "";
    return note.text;
}

<*
 @param [&in] source
 @param [&inout] note
*>
fn void? load_other(assets::Source* source, other::Note* note)
{
    note.lines = 1;
}

<* A type that has the name of an asset type of the tests, in a different module. *>
module magic::tests::assets::other;

struct Note
{
    int lines;
}
