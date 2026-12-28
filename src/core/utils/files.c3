<* What the standard library does not do with files. *>
module magic::utils;

// --- Constants and faults ---

<* The characters, with the control characters, that a file name cannot have on each OS. *>
const String FORBIDDEN_IN_FILE_NAME @private = `<>:"/\|?*`;

// --- Public API ---

<*
 Gives a copy of `text` that each OS takes as a file name, with `_` in place of each character that it cannot have.
 It is a copy because `text` can be a literal, which is read-only.

 @return "a text from `allocator`, which the caller frees"
*>
fn String to_file_name(Allocator allocator, String text)
{
    String name = text.copy(allocator);
    foreach (&c : name)
    {
        if (*c < ' ' || @ok(FORBIDDEN_IN_FILE_NAME.index_of_char(*c))) *c = '_';
    }
    return name;
}
