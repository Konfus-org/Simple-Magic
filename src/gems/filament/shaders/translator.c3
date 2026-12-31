<* Makes a material definition of Filament, for `matc`, from a shader of Magic. `assets::Shader` has the format. *>
module filament::shaders;
import std::collections::list, magic;

// --- Constants and faults ---

<* The shader is wrong. The log says where and why. *>
excuse BAD_SHADER;

// --- Types ---

<* How the light falls on the surface. *>
enum Shading : char (String name)
{
    NONE { "" },
    LIT { "lit" },
    UNLIT { "unlit" },
    CLOTH { "cloth" },
}

<* What a shader can ask for beside its shading. *>
enum Extra : char (String name, String define)
{
    TRANSPARENT { "transparent", "USES_TRANSPARENT" },
    CUTOUT { "cutout", "USES_CUTOUT" },
    TWO_SIDED { "two_sided", "USES_TWO_SIDED" },
    CLEAR_COAT { "clear_coat", "USES_CLEAR_COAT" },
    REFRACTION { "refraction", "USES_REFRACTION" },
}

// --- Public API ---

<*
 Gives the material definition of the shader in the file `path`.

 @param [&inout] files
 @param [&inout] log : "gets what is wrong with the shader"
 @return "owned by the caller"
 @return? BAD_SHADER
*>
fn String? try_translate(Allocator allocator, platform::FileSystem* files, debug::Log* log, String path) => @pool()
{
    Translator translator = { .files = files, .log = log };
    translator.output.tinit();
    translator.header.tinit();
    translator.try_read_file(path)!;
    translator.try_read_header()!;
    translator.try_read_names()!;
    translator.try_check()!;
    translator.write();
    return translator.output.str_view().copy(allocator);
}

// --- Private API ---

module filament::shaders @private;
import std::collections::list, magic;

const String VERTEX_PRELUDE = (String)$embed("vertex.glsl");

const String FRAGMENT_PRELUDE = (String)$embed("fragment.glsl");

<* What the preludes declare for a shader. *>
const String[*] CONTRACT_NAMES = { "time", "surface", "vertex", "Surface", "Vertex" };

const String[*] CONTRACT_FIELDS = {
    "uv", "position", "view", "normal", "color", "opacity", "metallic", "roughness", "emission", "clear_coat",
    "clear_coat_roughness", "sheen_color", "subsurface_color", "transmission", "refraction_index", "thickness",
    "absorption"
};

<* What can come before a name that it does not declare. *>
const String[*] KEYWORDS = {
    "return", "else", "do", "case", "in", "out", "inout", "const", "lowp", "mediump", "highp", "precise", "precision",
    "invariant", "flat", "smooth", "centroid", "layout", "if", "for", "while", "switch", "break", "continue",
    "default", "discard", "true", "false"
};

const String[*] PRECISIONS = { "lowp", "mediump", "highp" };

const String[*] MATRIX_SIZES = {
    "2", "3", "4", "2x2", "2x3", "2x4", "3x2", "3x3", "3x4", "4x2", "4x3", "4x4"
};

const NO_NEST = -1;

<* A uniform, and what Filament calls it. *>
struct Uniform
{
    String name;
    String value;
}

<* Where the reader of the names is in the code. *>
struct Place
{
    int nest; // The number of open brackets.
    int braces; // The number of open braces in the text, with those of each branch and of the macros.
    sz first_brace; // The line of the brace that is open the longest, as its index.
    int list_nest; // The depth of the list that declares names, such as `float a, b`. `NO_NEST` for none.
    int struct_nest; // The depth of the fields of a struct. `NO_NEST` for none.
    bool is_after_type; // The last token can be a type.
    String last_token;
    List{String} statement; // The tokens from the last `;`, `{` or `}` on.
}

<* Reads one shader. All its memory is from the temp allocator. *>
struct Translator
{
    platform::FileSystem* files; // Not owned.
    debug::Log* log; // Not owned.
    DString output; // The result.
    DString header; // The parameters of the material.

    List{Line} lines; // With the lines of an included file in the place of its `#include`.
    List{String} paths; // Of each file, in the order of the first use.
    List{String} open_paths; // The files that include the one that is read now.
    bool in_comment;

    // What the header asks for. A line is its index plus 1, and 0 if there is none.
    sz[Stage::len] starts;
    sz[Extra::len] extras;
    Shading shading;
    bool has_block;
    List{String} parameters;
    List{Uniform} uniforms;

    // What the code declares.
    List{String} renamed; // The names that Filament can also have, so they get a new name.
    List{String} defines;
    List{String} macro_parameters; // Of the `#define` that is read now.
    bool in_macro_parameters;
    List{int} if_nests; // The depth at each open `#if`.
    Place place;
    bool[Stage::len] has_surface; // The stage has the body of the function `surface`.
    bool[Stage::len] has_vertex;
}

<*
 Logs what is wrong at the line with the index `at`.

 @param [&inout] self
*>
fn fault Translator.fail(&self, sz at, String fmt, args...) => @pool()
{
    Line* line = &self.lines[at];
    self.log.at(ERROR, self.paths[line.file], line.number, "%s", string::tformat(fmt, ...args));
    return BAD_SHADER;
}

<*
 Logs what is wrong with the whole file.

 @param [&inout] self
*>
fn fault Translator.fail_file(&self, String path, String reason)
{
    self.log.at(ERROR, path, 0, "%s", reason);
    return BAD_SHADER;
}

<*
 Reads the lines of a file and of each file that it includes.

 @param [&inout] self
 @return? BAD_SHADER
*>
fn void? Translator.try_read_file(&self, String path)
{
    String? text = self.files.try_read_text(tmem, path);
    if (catch text)
    {
        if (!self.lines.len()) return self.fail_file(path, "Cannot read it.")~;
        return self.fail(self.lines.len() - 1, "Cannot read `%s`.", path)~;
    }
    sz file = self.paths.len();
    self.paths.push(path);
    self.open_paths.push(path);
    defer (void)self.open_paths.pop();

    if (text.ends_with("\n")) text = text[:^1];
    foreach (i, raw : text.tsplit("\n"))
    {
        if (raw.ends_with("\r")) raw = raw[:^1];
        self.lines.push({ .text = without_comments(raw, &self.in_comment), .file = file, .number = (int)i + 1 });
        Line* line = &self.lines[^1];
        String? name = line.try_directive("include");
        if (catch name) continue;
        if (name.len < 3 || name[0] != '"' || name[^1] != '"') continue; // `matc` says what is wrong.
        name = name[1..^2];
        line.text = "";
        self.try_include(path, name)!;
    }
}

<*
 @param [&inout] self
 @param path : "the file with the `#include`, which is the last line"
 @return? BAD_SHADER
*>
fn void? Translator.try_include(&self, String path, String name)
{
    sz folder = (path.rindex_of("/") ?? -1) + 1;
    String included = string::tformat("%s%s", path[:folder], name);
    if (self.open_paths.contains(included))
    {
        return self.fail(self.lines.len() - 1, "`%s` includes itself.", included)~;
    }
    // From the folder of the shader, where `explain` looks for it. Without a brace, because `matc` counts those in a
    // comment too.
    sz start = (self.paths[0].rindex_of("/") ?? -1) + 1;
    String shown = included[start..].treplace("{", "").treplace("}", "");
    self.output.appendf("// File %d is %s.\n", self.paths.len(), shown);
    self.try_read_file(included)!;
}

<*
 Finds the pragmas and the uniforms, and takes them out of the lines.

 @param [&inout] self
 @return? BAD_SHADER
*>
fn void? Translator.try_read_header(&self)
{
    Stage stage;
    DString uniform = dstring::temp();
    sz start;
    foreach (i, &line : self.lines)
    {
        if (try name = line.try_directive("pragma"))
        {
            self.try_read_pragma(i, name, &stage)!;
            line.text = "";
        }
        else if (uniform.len() || has_word(line.text, "uniform"))
        {
            if (!uniform.len()) start = i;
            if (stage != BOTH)
            {
                return self.fail(i, "A uniform must be before `#pragma vertex` and `#pragma fragment`.")~;
            }
            uniform.appendf("%s ", line.text);
            line.text = "";
            String text = uniform.str_view().trim(BLANKS);
            // The `;` after a field is not the end of the block.
            if (text.ends_with(";") && (!text.contains("{") || text.contains("}")))
            {
                self.try_add_uniform(start, text[:^1].tcopy())!;
                uniform.clear();
            }
        }
        line.stage = stage;
    }
    if (uniform.len()) return self.fail(start, "This uniform has no end.")~;
}

<*
 @param [&inout] self
 @param [&inout] stage : "the part that the next lines are for"
 @return? BAD_SHADER
*>
fn void? Translator.try_read_pragma(&self, sz at, String name, Stage* stage)
{
    if (name == "vertex" || name == "fragment")
    {
        *stage = name == "vertex" ? VERTEX : FRAGMENT;
        if (self.starts[stage.ordinal]) return self.fail(at, "`#pragma %s` is there two times.", name)~;
        self.starts[stage.ordinal] = at + 1;
        return;
    }
    foreach (shading : Shading::values)
    {
        if (shading == NONE || name != shading.name) continue;
        if (self.shading != NONE) return self.fail(at, "The shader is already `%s`.", self.shading.name)~;
        self.shading = shading;
        return;
    }
    foreach (extra : Extra::values)
    {
        if (name != extra.name) continue;
        self.extras[extra.ordinal] = at + 1;
        return;
    }
    return self.fail(at, "`#pragma %s` is not one that Magic knows.", name)~;
}

<*
 @param [&inout] self
 @param text : "with no `;` at the end"
 @return? BAD_SHADER
*>
fn void? Translator.try_add_uniform(&self, sz at, String text)
{
    if (text.contains("{")) return self.try_add_block(at, text);
    if (text.starts_with("uniform")) text = without_precision(text["uniform".len..].trim(BLANKS));
    String type = leading(text, &is_name_part);
    String name = text[type.len..].trim(BLANKS);
    if (type != "sampler2D" || !is_name(name))
    {
        return self.fail(at, "A uniform is one `sampler2D`, or a block with the numbers.")~;
    }
    self.try_add_parameter(at, "sampler2d", name)!;
    self.try_name_uniform(at, name, string::tformat("materialParams_%s", name))!;
}

<*
 Reads `Params { vec4 color; float speed, height; } params`.

 @param [&inout] self
 @return? BAD_SHADER
*>
fn void? Translator.try_add_block(&self, sz at, String text)
{
    String[] parts = text.treplace("}", "{").tsplit("{");
    if (parts.len != 3)
    {
        return self.fail(at, "A uniform block has the form `uniform Params { float speed; } params;`.")~;
    }
    if (self.has_block) return self.fail(at, "A shader can have only one uniform block.")~;
    self.has_block = true;
    foreach (field : parts[1].tsplit(";"))
    {
        field = without_precision(field.trim(BLANKS));
        if (!field.len) continue;
        String type = leading(field, fn bool(char c) => !is_blank(c));
        String filament_type = filament_type_of(type);
        foreach (name : field[type.len..].tsplit(","))
        {
            name = name.trim(BLANKS);
            if (!filament_type.len || !is_name(name))
            {
                return self.fail(at, "`%s` is not a type of 1 to 4 numbers and a name.", field)~;
            }
            self.try_add_parameter(at, filament_type, name)!;
        }
    }
    String name = parts[2].trim(BLANKS);
    if (!is_name(name)) return self.fail(at, "A uniform block needs one name after its `}`.")~;
    self.try_name_uniform(at, name, "materialParams")!;
}

<*
 @param [&inout] self
 @return? BAD_SHADER
*>
fn void? Translator.try_add_parameter(&self, sz at, String type, String name)
{
    // A material sets each one by its name.
    if (self.parameters.contains(name)) return self.fail(at, "`%s` is there two times.", name)~;
    if (self.parameters.len()) self.header.append(", ");
    self.parameters.push(name);
    // With quotes, because `matc` takes a name such as `t` for the start of `true`.
    self.header.appendf(`{ type : %s, name : "%s" }`, type, name);
}

<*
 @param [&inout] self
 @return? BAD_SHADER
*>
fn void? Translator.try_name_uniform(&self, sz at, String name, String value)
{
    if (is_one_of(name, &CONTRACT_NAMES))
    {
        return self.fail(at, "`%s` is a name of the contract of the shaders.", name)~;
    }
    if (self.uniform_value(name).len) return self.fail(at, "`%s` is there two times.", name)~;
    self.uniforms.push({ name, value });
}

<*
 Finds the names that the shader declares, because Filament can have the same ones.

 @param [&inout] self
 @return? BAD_SHADER
*>
fn void? Translator.try_read_names(&self)
{
    bool in_directive; // A `\` at the end of a line makes the next one a part of the directive.
    Place both; // The end of the lines before the parts. Each part has a copy of them, so its braces start there.
    foreach (i, &line : self.lines)
    {
        if (!i || line.stage != self.lines[i - 1].stage)
        {
            if (i && self.lines[i - 1].stage == BOTH)
            {
                both = self.place;
            }
            else
            {
                self.try_end_part()!;
            }
            self.place = {
                .list_nest = NO_NEST,
                .struct_nest = NO_NEST,
                .braces = both.braces,
                .first_brace = both.first_brace,
            };
            self.place.statement.tinit();
        }
        line.read_tokens();
        if (in_directive || line.is_directive())
        {
            self.try_read_directive(i, line, is_first: !in_directive)!;
            in_directive = line.text.ends_with("\\");
        }
        else
        {
            self.try_read_code(i, line)!;
        }
    }
    self.try_end_part()!;
}

<*
 Counts as Filament does, which looks for the end of a part in the text before it reads a directive.

 @param [&inout] self
 @return? BAD_SHADER
*>
fn void? Translator.try_count_brace(&self, sz at, String sign)
{
    Place* place = &self.place;
    if (sign == "{" && !place.braces++) place.first_brace = at;
    if (sign == "}" && --place.braces < 0) return self.fail(at, "This `}` has no `{`.")~;
}

<*
 Finds a brace that nothing closes. The compiler of Filament would give a line of the material definition.

 @param [&inout] self
 @return? BAD_SHADER
*>
fn void? Translator.try_end_part(&self)
{
    if (self.place.braces > 0) return self.fail(self.place.first_brace, "The `{` of this line has no `}`.")~;
}

<*
 @param [&inout] self
 @param [&inout] line
 @param is_first : "false for a line that goes on with the directive of the line before it"
 @return? BAD_SHADER
*>
fn void? Translator.try_read_directive(&self, sz at, Line* line, bool is_first)
{
    // The parameters of a macro keep their names, because one can stand for a field.
    if (is_first)
    {
        self.macro_parameters.clear();
        self.in_macro_parameters = false;
    }
    String before;
    uint words;
    foreach (n, &token : line.tokens)
    {
        String text = token.text;
        switch
        {
            case token.kind == SPACE:
                continue;
            case token.kind != NAME:
                self.try_count_brace(at, text)!;
                if (text == ")") self.in_macro_parameters = false;
            default:
                words++;
                if (self.in_macro_parameters) self.macro_parameters.push(text);
                if (before == "." || self.macro_parameters.contains(text)) token.kind = FIELD;
                if (is_first && words == 1) self.follow_branch(text);
                if (is_first && words == 2 && before == "define")
                {
                    self.try_add_define(at, text)!;
                    // Only a `(` with no space before it starts the parameters.
                    self.in_macro_parameters = n + 1 < line.tokens.len() && line.tokens[n + 1].text == "(";
                }
        }
        before = text;
    }
}

<*
 Keeps the depth right, because each branch of an `#if` starts at the same one.

 @param [&inout] self
*>
fn void Translator.follow_branch(&self, String directive)
{
    if (directive.starts_with("if"))
    {
        self.if_nests.push(self.place.nest);
        return;
    }
    if (!self.if_nests.len()) return;
    if (directive.starts_with("el")) self.place.nest = self.if_nests[^1];
    if (directive == "endif") (void)self.if_nests.pop();
}

<*
 @param [&inout] self
 @return? BAD_SHADER
*>
fn void? Translator.try_add_define(&self, sz at, String name)
{
    if (is_one_of(name, &CONTRACT_NAMES))
    {
        return self.fail(at, "`%s` is a name of the contract of the shaders.", name)~;
    }
    if (self.uniform_value(name).len) return self.fail(at, "`%s` is also the name of a uniform.", name)~;
    if (is_one_of(name, &KEYWORDS)) return; // An old shader can define `highp` as nothing.
    if (!self.renamed.contains(name)) self.renamed.push(name);
    self.defines.push(name);
}

<*
 Two names in a row are a type and the name that it declares. More names can come after a `,` at the same depth.

 @param [&inout] self
 @param [&inout] line
 @return? BAD_SHADER
*>
fn void? Translator.try_read_code(&self, sz at, Line* line)
{
    Place* place = &self.place;
    foreach (&token : line.tokens)
    {
        if (token.kind == SPACE) continue;
        String text = token.text;
        place.statement.push(text);
        if (token.kind == NAME)
        {
            bool is_keyword = is_one_of(text, &KEYWORDS);
            bool is_in_list = place.last_token == "," && place.nest == place.list_nest;
            if (place.last_token == ".")
            {
                token.kind = FIELD;
            }
            else if ((place.is_after_type || is_in_list) && !is_keyword && !is_built_in_type(text))
            {
                if (place.nest == place.struct_nest)
                {
                    token.kind = FIELD;
                }
                else
                {
                    self.declare(text);
                }
                place.list_nest = place.nest;
            }
            place.is_after_type = !is_keyword;
        }
        else
        {
            self.try_read_sign(at, text, line.stage)!;
        }
        place.last_token = text;
    }
}

<*
 @param [&inout] self
 @return? BAD_SHADER
*>
fn void? Translator.try_read_sign(&self, sz at, String sign, Stage stage)
{
    self.try_count_brace(at, sign)!;
    Place* place = &self.place;
    place.is_after_type = sign == "]";
    switch (sign)
    {
        case "{":
            bool is_surface = place.is_start_of("surface", "Surface");
            bool is_vertex = place.is_start_of("vertex", "Vertex");
            if ((is_surface || is_vertex) && self.if_nests.len())
            {
                // The compiler of Filament crashes if the branch is off, and with it the app.
                String name = is_surface ? "surface" : "vertex";
                return self.fail(at, "The function `%s` cannot be in an `#if`. Put the `#if` in it.", name)~;
            }
            if (is_surface) self.has_surface[stage.ordinal] = true;
            if (is_vertex) self.has_vertex[stage.ordinal] = true;
            if (place.is_start_of_struct()) place.struct_nest = place.nest + 1;
        case "}":
            if (place.nest != place.struct_nest) break;
            place.struct_nest = NO_NEST;
            place.is_after_type = true;
    }
    switch (sign)
    {
        case "{":
        case "(":
        case "[":
            place.nest++;
        case "}":
        case ")":
        case "]":
            place.nest--;
    }
    if (sign == "{" || sign == "}" || sign == ";")
    {
        place.statement.clear();
        place.list_nest = NO_NEST;
    }
}

<*
 A name in a function needs a new one only if Filament can have a macro with it. Those have capital letters.

 @param [&inout] self
*>
fn void Translator.declare(&self, String name)
{
    if (is_one_of(name, &CONTRACT_NAMES)) return;
    if (self.place.nest != 0)
    {
        foreach (c : name) if (c.is_lower()) return;
    }
    if (!self.renamed.contains(name)) self.renamed.push(name);
}

<*
 Says if the statement is `void <function>(inout <type> name) {`.

 @param [&in] self
*>
fn bool Place.is_start_of(&self, String function, String type)
{
    String[*] form = { "void", function, "(", "inout", type, "", ")", "{" };
    if (self.statement.len() != form.len) return false;
    foreach (i, text : form)
    {
        if (text.len && self.statement[i] != text) return false;
    }
    return true;
}

<*
 Says if the statement ends in `struct {` or `struct Name {`.

 @param [&in] self
*>
fn bool Place.is_start_of_struct(&self)
{
    sz count = self.statement.len();
    if (count >= 2 && self.statement[count - 2] == "struct") return true;
    return count >= 3 && self.statement[count - 3] == "struct" && is_name(self.statement[count - 2]);
}

<*
 Finds what `matc` would not explain. It also crashes if a function of the contract has no body.

 @param [&inout] self
 @return? BAD_SHADER
*>
fn void? Translator.try_check(&self)
{
    sz fragment = self.starts[Stage.FRAGMENT.ordinal];
    if (!fragment) return self.fail_file(self.paths[0], "A shader needs `#pragma fragment`.")~;
    if (!self.has_surface[Stage.BOTH.ordinal] && !self.has_surface[Stage.FRAGMENT.ordinal])
    {
        return self.fail(fragment - 1, "This part needs `void surface(inout Surface surface) { ... }`.")~;
    }
    sz vertex = self.starts[Stage.VERTEX.ordinal];
    if (vertex && !self.has_vertex[Stage.BOTH.ordinal] && !self.has_vertex[Stage.VERTEX.ordinal])
    {
        return self.fail(vertex - 1, "This part needs `void vertex(inout Vertex vertex) { ... }`.")~;
    }

    if (self.shading == NONE) self.shading = LIT;
    sz cutout = self.extras[Extra.CUTOUT.ordinal];
    sz clear_coat = self.extras[Extra.CLEAR_COAT.ordinal];
    sz refraction = self.extras[Extra.REFRACTION.ordinal];
    bool is_transparent = self.has(TRANSPARENT);
    if (cutout && is_transparent)
    {
        return self.fail(cutout - 1, "A shader cannot be `cutout` and `transparent`.")~;
    }
    if (clear_coat && self.shading != LIT)
    {
        return self.fail(clear_coat - 1, "A clear coat is only for a `lit` shader.")~;
    }
    if (refraction && (self.shading != LIT || is_transparent))
    {
        return self.fail(refraction - 1, "Refraction is only for a `lit` shader that is not `transparent`.")~;
    }
}

<* @param [&inout] self *>
fn void Translator.write(&self)
{
    self.output.append("material {\n    name : shader,\n");
    if (self.header.len()) self.output.appendf("    parameters : [ %s ],\n", self.header.str_view());
    self.output.append("    requires : [ uv0, tangents ],\n");
    self.output.appendf("    shadingModel : %s,\n", self.shading.name);
    if (self.has(REFRACTION))
    {
        self.output.append("    refractionMode : screenspace,\n    refractionType : solid,\n");
    }
    if (self.has(TWO_SIDED)) self.output.append("    doubleSided : true,\n");
    if (self.has(CUTOUT)) self.output.append("    maskThreshold : 0.5,\n");
    String blending = self.has(TRANSPARENT) ? "fade" : self.has(CUTOUT) ? "masked" : "opaque";
    self.output.appendf("    blending : %s\n}\n", blending);
    if (self.starts[Stage.VERTEX.ordinal]) self.write_stage(VERTEX, "vertex", VERTEX_PRELUDE);
    self.write_stage(FRAGMENT, "fragment", FRAGMENT_PRELUDE);
}

<* @param [&inout] self *>
fn void Translator.write_stage(&self, Stage stage, String name, String prelude)
{
    self.output.appendf("\n%s {\n", name);
    foreach (extra : Extra::values)
    {
        if (self.has(extra)) self.output.appendf("#define %s\n", extra.define);
    }
    self.output.append(prelude);
    Line* last;
    foreach (&line : self.lines)
    {
        if (line.stage != BOTH && line.stage != stage) continue;
        // An error of `matc` then has the number of the file, 0 for the shader itself, and the line in it.
        if (!last || line.file != last.file || line.number != last.number + 1)
        {
            self.output.appendf("#line %d %d\n", line.number, line.file);
        }
        foreach (token : line.tokens) self.write_token(token);
        self.output.append('\n');
        last = line;
    }
    self.output.append("}\n");
}

<*
 Writes the token with the name that Filament needs.

 @param [&inout] self
*>
fn void Translator.write_token(&self, Token token)
{
    const String PREFIX = "user";
    String text = token.text;
    if (token.kind == FIELD && self.defines.contains(text) && !is_one_of(text, &CONTRACT_FIELDS))
    {
        self.output.append(PREFIX);
    }
    if (token.kind == NAME)
    {
        String value = self.uniform_value(text);
        if (!value.len && self.renamed.contains(text)) self.output.append(PREFIX);
        text = value ?: text;
    }
    self.output.append(text);
}

<* @param [&in] self *>
fn bool Translator.has(&self, Extra extra) => self.extras[extra.ordinal] != 0;

<*
 Gives what Filament calls the uniform, or an empty text if there is no such uniform.

 @param [&in] self
*>
fn String Translator.uniform_value(&self, String name)
{
    foreach (uniform : self.uniforms) if (uniform.name == name) return uniform.value;
    return "";
}

fn bool is_one_of(String name, String[] names)
{
    foreach (known : names) if (known == name) return true;
    return false;
}

fn String without_precision(String text)
{
    String word = leading(text, &is_name_part);
    return is_one_of(word, &PRECISIONS) ? text[word.len..].trim(BLANKS) : text;
}

<* Gives the type of a parameter of Filament, or an empty text if a parameter cannot have the type. *>
fn String filament_type_of(String type)
{
    switch (type)
    {
        case "bool":
        case "int":
        case "uint":
        case "float":
            return type;
    }
    sz? at = type.index_of("vec");
    if (catch at) return "";
    String size = type[at + 3..];
    if (size != "2" && size != "3" && size != "4") return "";
    switch (type[:at])
    {
        case "":
            return string::tformat("float%s", size);
        case "b":
            return string::tformat("bool%s", size);
        case "i":
            return string::tformat("int%s", size);
        case "u":
            return string::tformat("uint%s", size);
        default:
            return "";
    }
}

fn bool is_built_in_type(String text)
{
    if (text == "void" || filament_type_of(text).len) return true;
    if (text.starts_with("mat")) return is_one_of(text[3..], &MATRIX_SIZES);
    if (text.starts_with("isampler") || text.starts_with("usampler")) text = text[1..];
    if (!text.starts_with("sampler") || text == "sampler") return false;
    return !text.contains("_"); // A variable can have the name `sampler_size`.
}
