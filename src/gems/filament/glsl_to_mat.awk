# Makes a material definition of Filament, for `matc`, from a shader of Magic. src/core/assets/shader.c3 has the format.
#
#   awk -v prelude=<folder of vertex.glsl and fragment.glsl> -f glsl_to_mat.awk water.glsl > water.mat
#
# It must run with each awk: the one of macOS, mawk and gawk.

function fail(i, text) {
    printf "%s:%d: %s\n", files[file_of[i]], number_of[i], text > "/dev/stderr"
    exit 1
}

function trim(text) {
    gsub(/^[ \t]+|[ \t]+$/, "", text)
    return text
}

# The text with no comment. `in_comment` stays from one line to the next.
function without_comments(text,    made, at) {
    made = ""
    while (text != "") {
        if (in_comment) {
            at = index(text, "*/")
            if (!at) return made
            text = substr(text, at + 2)
            in_comment = 0
        } else if (match(text, /\/[\/*]/)) {
            made = made substr(text, 1, RSTART - 1) " "
            if (substr(text, RSTART, 2) == "//") return made
            text = substr(text, RSTART + 2)
            in_comment = 1
        } else {
            return made text
        }
    }
    return made
}

# Fills in `lines`, with the lines of an included file in the place of its `#include`.
function read_shader(path, includer, name,    text, result, number, file, folder) {
    if (path in is_open) fail(includer, "`" path "` includes itself.")
    is_open[path] = 1
    file = file_count++
    files[file] = path
    # Without a brace, because `matc` counts those in a comment too.
    gsub(/[{}]/, "", name)
    if (includer) print "// File " file " is " name "."
    folder = path
    if (!sub(/[^\/]*$/, "", folder)) folder = ""
    while ((result = (getline text < path)) > 0) {
        sub(/\r$/, "", text)
        line_count++
        lines[line_count] = without_comments(text)
        file_of[line_count] = file
        number_of[line_count] = ++number
        if (lines[line_count] ~ /^[ \t]*#[ \t]*include[ \t]*"[^"]+"[ \t]*$/) {
            text = lines[line_count]
            gsub(/^[^"]*"|"[ \t]*$/, "", text)
            lines[line_count] = ""
            read_shader(folder text, line_count, text)
        }
    }
    if (result < 0) {
        if (includer) fail(includer, "Cannot read `" path "`.")
        print path ": Cannot read it." > "/dev/stderr"
        exit 1
    }
    close(path)
    delete is_open[path]
}

function add_parameter(i, type, name) {
    # A material sets each one by its name.
    if (name in is_parameter) fail(i, "`" name "` is there two times.")
    is_parameter[name] = 1
    # With quotes, because `matc` takes a name such as `t` for the start of `true`.
    parameters = parameters (parameters ? ", " : "") "{ type : " type ", name : \"" name "\" }"
}

# `value` is what Filament calls the uniform.
function add_macro(i, name, value) {
    if (name in taken) fail(i, "`" name "` is a name of the contract of the shaders.")
    if (name in macro) fail(i, "`" name "` is there two times.")
    macro[name] = value
}

# Reads `Params { vec4 color; float speed, height; } params`.
function add_block(i, text,    parts, fields, names, count, name_count, f, n, type, name) {
    if (split(text, parts, /[{}]/) != 3) {
        fail(i, "A uniform block has the form `uniform Params { float speed; } params;`.")
    }
    if (has_block++) fail(i, "A shader can have only one uniform block.")
    count = split(parts[2], fields, ";")
    for (f = 1; f <= count; f++) {
        fields[f] = trim(fields[f])
        if (fields[f] == "") continue
        sub(/^(lowp|mediump|highp)[ \t]+/, "", fields[f])
        type = fields[f]
        sub(/[ \t].*$/, "", type)
        name_count = split(substr(fields[f], length(type) + 1), names, ",")
        if (!(type in types) || !name_count) fail(i, "`" fields[f] "` is not a type of 1 to 4 numbers and a name.")
        for (n = 1; n <= name_count; n++) {
            name = trim(names[n])
            if (name !~ NAME) fail(i, "`" fields[f] "` is not a type of 1 to 4 numbers and a name.")
            add_parameter(i, types[type], name)
        }
    }
    name = trim(parts[3])
    if (name !~ NAME) fail(i, "A uniform block needs one name after its `}`.")
    add_macro(i, name, "materialParams")
}

function add_uniform(i, text,    words) {
    sub(/;[ \t]*$/, "", text)
    if (text ~ /\{/) {
        add_block(i, text)
        return
    }
    sub(/^[ \t]*uniform[ \t]+/, "", text)
    sub(/^(lowp|mediump|highp)[ \t]+/, "", text)
    if (split(trim(text), words, /[ \t]+/) != 2 || words[1] != "sampler2D" || words[2] !~ NAME) {
        fail(i, "A uniform is one `sampler2D`, or a block with the numbers.")
    }
    add_parameter(i, "sampler2d", words[2])
    add_macro(i, words[2], "materialParams_" words[2])
}

function read_pragma(i, name) {
    if (name == "vertex" || name == "fragment") {
        if (name in starts) fail(i, "`#pragma " name "` is there two times.")
        starts[name] = i
        stage = name
    } else if (name == "lit" || name == "unlit" || name == "cloth") {
        if (shading) fail(i, "The shader is already `" shading "`.")
        shading = name
    } else if (name in extra_names) {
        extras[name] = i
    } else {
        fail(i, "`#pragma " name "` is not one that Magic knows.")
    }
}

# Finds the pragmas and the uniforms, and takes them out of the lines.
function read_header(    i, code, uniform, start) {
    for (i = 1; i <= line_count; i++) {
        code = lines[i]
        if (code ~ /^[ \t]*#[ \t]*pragma[ \t]/) {
            sub(/^[ \t]*#[ \t]*pragma[ \t]+/, "", code)
            read_pragma(i, trim(code))
            lines[i] = ""
        } else if (uniform != "" || code ~ /(^|[ \t)])uniform([ \t]|$)/) {
            if (uniform == "") start = i
            if (stage != "") fail(i, "A uniform must be before `#pragma vertex` and `#pragma fragment`.")
            uniform = uniform code " "
            lines[i] = ""
            # The `;` after a field is not the end of the block.
            if (uniform ~ /;[ \t]*$/ && (uniform !~ /\{/ || uniform ~ /\}[^}]*;[ \t]*$/)) {
                add_uniform(start, uniform)
                uniform = ""
            }
        }
        stage_of[i] = stage
    }
    if (uniform != "") fail(start, "This uniform has no end.")
}

# Splits a line into names, numbers, spaces and single characters.
function read_tokens(i,    text, count, size) {
    text = lines[i]
    while (text != "") {
        size = 1
        count++
        if (match(text, /^[A-Za-z_][A-Za-z_0-9]*/)) {
            size = RLENGTH
            is_name[i, count] = 1
        } else if (match(text, /^([0-9][A-Za-z_0-9.]*|[ \t]+)/)) {
            size = RLENGTH
        }
        tokens[i, count] = substr(text, 1, size)
        text = substr(text, size + 1)
    }
    token_count[i] = count + 0
}

# A name in a function needs a new one only if Filament can have a macro with it. Those have capital letters.
function declare(name) {
    if (!(name in taken) && (nest == 0 || name !~ /[a-z]/)) own[name] = 1
}

function read_directive(i, is_first,    n, token, before, word) {
    # The parameters of a macro keep their names, because one can stand for a field.
    if (is_first) {
        split("", is_macro_parameter)
        in_parameters = 0 # Not local, because the parameters can go on in the next line.
    }
    for (n = 1; n <= token_count[i]; n++) {
        token = tokens[i, n]
        if (token ~ /^[ \t]/) continue
        if ((i, n) in is_name) {
            word++
            if (in_parameters) is_macro_parameter[token] = 1
            if (before == "." || (token in is_macro_parameter)) is_field[i, n] = 1
            if (is_first && word == 1) {
                # Each branch of an `#if` starts at the same depth.
                if (token ~ /^if/) nest_of[++if_count] = nest
                if (token ~ /^el/ && if_count) nest = nest_of[if_count]
                if (token == "endif" && if_count) if_count--
            } else if (is_first && word == 2 && before == "define") {
                if (token in taken) fail(i, "`" token "` is a name of the contract of the shaders.")
                if (token in macro) fail(i, "`" token "` is also the name of a uniform.")
                # An old shader can define `highp` as nothing.
                if (!(token in words)) own[token] = is_define[token] = 1
                # Only a `(` with no space before it starts the parameters.
                in_parameters = tokens[i, n + 1] == "("
            }
        } else if (token == ")") {
            in_parameters = 0
        }
        before = token
    }
}

# Two names in a row are a type and the name that it declares. More names can come after a `,` at the same depth.
function read_code(i,    n, token) {
    for (n = 1; n <= token_count[i]; n++) {
        token = tokens[i, n]
        if (token ~ /^[ \t]/) continue
        statement = statement " " token
        if ((i, n) in is_name) {
            if (last_token == ".") {
                is_field[i, n] = 1
            } else if ((after_type || (last_token == "," && nest == list_nest)) && !(token in words) &&
                    token !~ BUILT_IN_TYPE) {
                if (nest == struct_nest) is_field[i, n] = 1
                else declare(token)
                list_nest = nest
            }
            after_type = !(token in words)
        } else {
            after_type = token == "]"
            if (token == "{") {
                if (statement ~ /^ void (surface \( inout Surface|vertex \( inout Vertex) [A-Za-z_0-9]+ \) \{$/) {
                    has_body[stage_of[i], statement ~ /^ void surface/ ? "surface" : "vertex"] = 1
                }
                if (statement ~ / struct ([A-Za-z_0-9]+ )?\{$/) struct_nest = nest + 1
            } else if (token == "}" && nest == struct_nest) {
                struct_nest = -1
                after_type = 1
            }
            if (index("{([", token)) nest++
            if (index("})]", token)) nest--
            if (token ~ /[{};]/) {
                statement = ""
                list_nest = -1
            }
        }
        last_token = token
    }
}

# Fills in `own` with the names that the shader declares, because Filament can have the same ones.
function read_names(    i, is_directive, was_directive) {
    for (i = 1; i <= line_count; i++) {
        if (i == 1 || stage_of[i] != stage_of[i - 1]) {
            nest = 0
            list_nest = struct_nest = -1
            statement = last_token = ""
            after_type = 0
        }
        read_tokens(i)
        was_directive = is_directive
        is_directive = was_directive || lines[i] ~ /^[ \t]*#/
        if (is_directive) {
            read_directive(i, !was_directive)
            is_directive = lines[i] ~ /\\$/
        } else {
            read_code(i)
        }
    }
}

# The line with the names that Filament needs.
function translated(i,    made, n, token) {
    made = ""
    for (n = 1; n <= token_count[i]; n++) {
        token = tokens[i, n]
        if ((i, n) in is_field) {
            if ((token in is_define) && !(token in contract_fields)) made = made "user"
        } else if ((i, n) in is_name) {
            if (token in macro) token = macro[token]
            else if (token in own) made = made "user"
        }
        made = made token
    }
    return made
}

function print_file(path,    line, result) {
    while ((result = (getline line < path)) > 0) print line
    if (result < 0) {
        print path ": Cannot read it." > "/dev/stderr"
        exit 1
    }
    close(path)
}

function print_stage(part,    i, name, last) {
    if (!(part in starts)) return
    print "\n" part " {"
    for (name in extras) print "#define USES_" toupper(name)
    print_file(prelude "/" part ".glsl")
    last = 0
    for (i = 1; i <= line_count; i++) {
        if (stage_of[i] != "" && stage_of[i] != part) continue
        # An error of `matc` then has the number of the file, 0 for the shader itself, and the line in it.
        if (!last || file_of[i] != file_of[last] || number_of[i] != number_of[last] + 1) {
            print "#line " number_of[i] " " file_of[i]
        }
        print translated(i)
        last = i
    }
    print "}"
}

# `matc` crashes if this function has no body.
function check_function(part, name, form) {
    if ((part in starts) && !((part, name) in has_body) && !(("", name) in has_body)) {
        fail(starts[part], "This part needs `" form " { ... }`.")
    }
}

BEGIN {
    NAME = "^[A-Za-z_][A-Za-z_0-9]*$"
    split("bool int uint float", kinds, " ")
    for (i in kinds) types[kinds[i]] = kinds[i]
    for (i = 2; i <= 4; i++) {
        types["bvec" i] = "bool" i
        types["ivec" i] = "int" i
        types["uvec" i] = "uint" i
        types["vec" i] = "float" i
    }
    split("time surface vertex Surface Vertex", names, " ")
    for (i in names) taken[names[i]] = 1
    split("uv position view normal color opacity metallic roughness emission " \
        "clear_coat clear_coat_roughness sheen_color subsurface_color transmission refraction_index thickness " \
        "absorption", names, " ")
    for (i in names) contract_fields[names[i]] = 1
    split("transparent cutout two_sided clear_coat refraction", names, " ")
    for (i in names) extra_names[names[i]] = 1
    # What can come before a name that it does not declare.
    split("return else do case in out inout const lowp mediump highp precise precision invariant flat smooth " \
        "centroid layout if for while switch break continue default discard true false", names, " ")
    for (i in names) words[names[i]] = 1
    BUILT_IN_TYPE = "^(void|bool|int|uint|float|[biu]?vec[234]|mat[234](x[234])?|[iu]?sampler[A-Za-z0-9]+)$"

    if (ARGC != 2) {
        print "glsl_to_mat.awk needs one shader." > "/dev/stderr"
        exit 1
    }
    read_shader(ARGV[1])
    read_header()
    if (!line_count || !("fragment" in starts)) {
        print ARGV[1] ": A shader needs `#pragma fragment`." > "/dev/stderr"
        exit 1
    }
    read_names()
    check_function("fragment", "surface", "void surface(inout Surface surface)")
    check_function("vertex", "vertex", "void vertex(inout Vertex vertex)")
    if (!shading) shading = "lit"
    if (("clear_coat" in extras) && shading != "lit") {
        fail(extras["clear_coat"], "A clear coat is only for a `lit` shader.")
    }
    if (("cutout" in extras) && ("transparent" in extras)) {
        fail(extras["cutout"], "A shader cannot be `cutout` and `transparent`.")
    }
    if (("refraction" in extras) && (shading != "lit" || ("transparent" in extras))) {
        fail(extras["refraction"], "Refraction is only for a `lit` shader that is not `transparent`.")
    }

    print "material {"
    print "    name : shader,"
    if (parameters != "") print "    parameters : [ " parameters " ],"
    print "    requires : [ uv0, tangents ],"
    print "    shadingModel : " shading ","
    if ("refraction" in extras) print "    refractionMode : screenspace,\n    refractionType : solid,"
    if ("two_sided" in extras) print "    doubleSided : true,"
    if ("cutout" in extras) print "    maskThreshold : 0.5,"
    print "    blending : " (("transparent" in extras) ? "fade" : ("cutout" in extras) ? "masked" : "opaque")
    print "}"
    print_stage("vertex")
    print_stage("fragment")
}
