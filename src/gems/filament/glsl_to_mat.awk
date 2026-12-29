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
function read_shader(path, includer,    text, result, number, file, folder) {
    if (path in is_open) fail(includer, "`" path "` includes itself.")
    is_open[path] = 1
    file = file_count++
    files[file] = path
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
            read_shader(folder text, line_count)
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

function add_parameter(type, name) {
    # With quotes, because `matc` takes a name such as `t` for the start of `true`.
    parameters = parameters (parameters ? ", " : "") "{ type : " type ", name : \"" name "\" }"
}

# Each uniform becomes a macro, so a name of the contract would change the contract.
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
            add_parameter(types[type], name)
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
    add_parameter("sampler2d", words[2])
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
    } else if (name == "transparent" || name == "clear_coat" || name == "refraction") {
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

# Takes the names from one declaration outside of each function. `ending` is what comes after it: `;` or `{`.
function read_declaration(text, ending, part,    names, count, n) {
    gsub(/(^|[ \t])(const|lowp|mediump|highp|precise|invariant)[ \t]+/, " ", text)
    text = trim(text)
    if (text ~ /^struct[ \t]/) {
        sub(/^struct[ \t]+/, "", text)
        own[text] = 1
        return
    }
    if (!match(text, /^[A-Za-z_][A-Za-z_0-9]*[ \t]*(\[[^]]*\])?[ \t]+/)) return
    text = substr(text, RLENGTH + 1)
    if (text ~ /^[A-Za-z_][A-Za-z_0-9]*[ \t]*\(/) {
        sub(/[ \t]*\(.*$/, "", text)
        own[text] = 1
        if (ending == "{") has_body[part, text] = 1
        return
    }
    while (gsub(/\([^()]*\)/, "", text)) continue
    count = split(text, names, ",")
    for (n = 1; n <= count; n++) {
        sub(/[ \t]*[=[].*$/, "", names[n])
        names[n] = trim(names[n])
        if (names[n] ~ NAME) own[names[n]] = 1
    }
}

# Fills in `own` with each name that the shader defines, because Filament can have the same one.
function read_names(    i, c, at, text, name, is_directive, depth, declaration, part) {
    for (i = 1; i <= line_count; i++) {
        text = lines[i]
        if (stage_of[i] != part) declaration = ""
        part = stage_of[i]
        if (is_directive || text ~ /^[ \t]*#/) {
            if (!is_directive && text ~ /^[ \t]*#[ \t]*define[ \t]/) {
                name = text
                sub(/^[ \t]*#[ \t]*define[ \t]+/, "", name)
                sub(/[^A-Za-z_0-9].*$/, "", name)
                own[name] = 1
            }
            is_directive = text ~ /\\$/
            continue
        }
        for (at = 1; at <= length(text); at++) {
            c = substr(text, at, 1)
            if (c == "}") {
                depth--
            } else if (c == "{") {
                if (!depth++) {
                    read_declaration(declaration, c, part)
                    declaration = ""
                }
            } else if (depth <= 0) {
                if (c == ";") {
                    read_declaration(declaration, c, part)
                    declaration = ""
                } else {
                    declaration = declaration c
                }
            }
        }
        declaration = declaration " "
    }
    for (name in own) if (name in taken) delete own[name]
}

# The text with `user` before each name that the shader defines.
function with_own_names(text,    made, name, before) {
    made = ""
    before = ""
    while (match(text, /[A-Za-z_][A-Za-z_0-9]*/)) {
        name = substr(text, RSTART, RLENGTH)
        if (RSTART > 1) before = substr(text, RSTART - 1, 1)
        made = made substr(text, 1, RSTART - 1)
        # Not the `e5` of `1e5`, and not the `xy` of `at.xy`.
        if ((name in own) && before !~ /[0-9]/ && !(before == "." && name ~ /^([xyzw]+|[rgba]+|[stpq]+)$/)) {
            made = made "user"
        }
        made = made name
        text = substr(text, RSTART + RLENGTH)
        before = "_"
    }
    return made text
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
    for (name in macro) print "#define " name " " macro[name]
    last = 0
    for (i = 1; i <= line_count; i++) {
        if (stage_of[i] != "" && stage_of[i] != part) continue
        # An error of `matc` then has the number of the file, 0 for the shader itself, and the line in it.
        if (!last || file_of[i] != file_of[last] || number_of[i] != number_of[last] + 1) {
            print "#line " number_of[i] " " file_of[i]
        }
        print with_own_names(lines[i])
        last = i
    }
    # The code of Filament that comes next has names such as `shadow` too.
    for (name in macro) print "#undef " name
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
    split("time surface vertex Surface Vertex uv position view normal color opacity metallic roughness emission " \
        "clear_coat clear_coat_roughness sheen_color subsurface_color transmission refraction_index thickness " \
        "absorption", names, " ")
    for (i in names) taken[names[i]] = 1

    if (ARGC != 2) {
        print "glsl_to_mat.awk needs one shader." > "/dev/stderr"
        exit 1
    }
    read_shader(ARGV[1], 0)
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
    if (("refraction" in extras) && (shading != "lit" || ("transparent" in extras))) {
        fail(extras["refraction"], "Refraction is only for a `lit` shader that is not `transparent`.")
    }

    print "material {"
    print "    name : shader,"
    if (parameters != "") print "    parameters : [ " parameters " ],"
    print "    requires : [ uv0, tangents ],"
    print "    shadingModel : " shading ","
    if ("refraction" in extras) print "    refractionMode : screenspace,\n    refractionType : solid,"
    print "    blending : " (("transparent" in extras) ? "fade" : "opaque")
    print "}"
    print_stage("vertex")
    print_stage("fragment")
}
