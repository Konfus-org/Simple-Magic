<* The lines of a shader, and the tokens in them. *>
module filament::shaders;
import std::collections::list;

// --- Types ---

<* The part of a shader that a line is for. *>
enum Stage : char
{
    BOTH,
    VERTEX,
    FRAGMENT,
}

enum TokenKind : char
{
    SIGN, // One character.
    SPACE,
    NUMBER,
    NAME,
    FIELD, // A name that stands for a field, or for a parameter of a macro.
}

struct Token
{
    String text; // Not owned.
    TokenKind kind;
}

<* One line of a shader, with no comment. *>
struct Line
{
    String text;
    List{Token} tokens;
    sz file; // The index of its file in the shader. 0 is the shader itself.
    int number; // From 1.
    Stage stage;
}

// --- Public API ---

<*
 Gives `text` with a space in the place of each comment, from the temp allocator.

 @param [&inout] in_comment : "true if the text starts in a comment; the same variable for all the lines"
*>
fn String without_comments(String text, bool* in_comment)
{
    DString made = dstring::temp();
    while (text.len)
    {
        if (*in_comment)
        {
            sz? end = text.index_of("*/");
            if (catch end) break;
            text = text[end + 2..];
            *in_comment = false;
            continue;
        }
        sz at;
        while (at < text.len && !text[at..].starts_with("//") && !text[at..].starts_with("/*")) at++;
        made.append(text[:at]);
        if (at == text.len) break;
        made.append(' ');
        if (text[at + 1] == '/') break;
        text = text[at + 2..];
        *in_comment = true;
    }
    return made.str_view();
}

<*
 Splits the text into the tokens.

 @param [&inout] self
*>
fn void Line.read_tokens(&self)
{
    self.tokens.tinit();
    String text = self.text;
    while (text.len)
    {
        Token token = { .text = text[:1] };
        if (is_name_start(text[0]))
        {
            token = { leading(text, &is_name_part), NAME };
        }
        else if (text[0].is_digit())
        {
            token = { leading(text, fn bool(char c) => c == '.' || is_name_part(c)), NUMBER };
        }
        else if (is_blank(text[0]))
        {
            token = { leading(text, &is_blank), SPACE };
        }
        self.tokens.push(token);
        text = text[token.text.len..];
    }
}

<* @param [&in] self *>
fn bool Line.is_directive(&self) => self.text.trim(BLANKS).starts_with("#");

<*
 Gives what comes after the name of the directive, or a fault if the line is not this directive.

     #pragma lit    // "lit" for the directive "pragma"

 @param [&in] self
 @return? NOT_FOUND
*>
fn String? Line.try_directive(&self, String name)
{
    String text = self.text.trim(BLANKS);
    if (!text.starts_with("#")) return NOT_FOUND~;
    text = text[1..].trim(BLANKS);
    if (!text.starts_with(name)) return NOT_FOUND~;
    text = text[name.len..];
    if (text.len && is_name_part(text[0])) return NOT_FOUND~;
    return text.trim(BLANKS);
}

<* Says if `text` has `word` with no other name characters beside it. *>
fn bool has_word(String text, String word)
{
    while (try sz at = text.index_of(word))
    {
        String after = text[at + word.len..];
        if ((!at || !is_name_part(text[at - 1])) && (!after.len || !is_name_part(after[0]))) return true;
        text = after;
    }
    return false;
}

<* Says if `text` can be the name of a variable. *>
fn bool is_name(String text) => text.len > 0 && is_name_start(text[0]) && leading(text, &is_name_part).len == text.len;

// --- Private API ---

module filament::shaders @private;

const String BLANKS = " \t";

alias CharTest = fn bool(char c);

fn bool is_blank(char c) => c == ' ' || c == '\t';

fn bool is_name_start(char c) => c.is_alpha() || c == '_';

fn bool is_name_part(char c) => c.is_alnum() || c == '_';

<* Gives the characters at the start of `text` that pass the test. *>
fn String leading(String text, CharTest test)
{
    sz size;
    while (size < text.len && test(text[size])) size++;
    return text[:size];
}
