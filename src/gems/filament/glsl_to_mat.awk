# Makes a material definition of Filament, for `matc`, from a shader of Magic. src/core/assets/shader.c3 has the format.
#
#   awk -v prelude=<folder of vertex.glsl and fragment.glsl> -f glsl_to_mat.awk water.glsl > water.mat

function fail(line, text) {
    printf "%s:%d: %s\n", FILENAME, line, text > "/dev/stderr"
    failed = 1
    exit 1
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

# A name that the contract uses would change the contract, because each parameter becomes a macro.
function add_macro(line, name, value) {
    if (name in taken) fail(line, "`" name "` is a name of the contract of the shaders.")
    macros = macros "#define " name " " value "\n"
}

function add_parameter(type, name) {
    parameters = parameters (parameters ? ", " : "") "{ type : " type ", name : " name " }"
}

# Reads `Params { vec4 color; float speed; } params`.
function add_block(line, text,    parts, fields, words, count, i, name) {
    if (split(text, parts, /[{}]/) != 3) fail(line, "A uniform block has the form `uniform Params { float speed; } params;`.")
    name = parts[3]
    gsub(/[ \t]/, "", name)
    if (name !~ /^[A-Za-z_][A-Za-z_0-9]*$/) fail(line, "A uniform block needs one name after its `}`.")
    if (has_block++) fail(line, "A shader can have only one uniform block.")
    count = split(parts[2], fields, ";")
    for (i = 1; i <= count; i++) {
        if (fields[i] ~ /^[ \t]*$/) continue
        sub(/^[ \t]+/, "", fields[i])
        if (split(fields[i], words, /[ \t]+/) < 2 || !(words[1] in types) || fields[i] !~ /^[a-z0-9]+[ \t]+[A-Za-z_][A-Za-z_0-9]*[ \t]*$/)
            fail(line, "`" fields[i] "` is not a type of 1 to 4 numbers and one name.")
        add_parameter(types[words[1]], words[2])
    }
    add_macro(line, name, "materialParams")
}

function add_uniform(line, text,    words) {
    sub(/^[ \t]*uniform[ \t]+/, "", text)
    sub(/;[ \t]*$/, "", text)
    if (text ~ /\{/) {
        add_block(line, text)
    } else if (split(text, words, /[ \t]+/) == 2 && words[1] == "sampler2D" && words[2] ~ /^[A-Za-z_][A-Za-z_0-9]*$/) {
        add_parameter("sampler2d", words[2])
        add_macro(line, words[2], "materialParams_" words[2])
    } else {
        fail(line, "A uniform is one `sampler2D`, or a block with the numbers.")
    }
}

function print_file(path,    line, result) {
    while ((result = (getline line < path)) > 0) print line
    if (result < 0) fail(0, "Cannot read " path)
    close(path)
}

function print_stage(stage,    i, extra) {
    if (!(stage in starts)) return
    print "\n" stage " {"
    for (extra in extras) print "#define USES_" toupper(extra)
    print_file(prelude "/" stage ".glsl")
    printf "%s", macros
    # An error of `matc` then has the line of the shader.
    print "#line 1"
    for (i = 1; i <= NR; i++) print stage_of[i] == "" || stage_of[i] == stage ? lines[i] : ""
    print "}"
}

BEGIN {
    split("bool int uint float", kinds, " ")
    for (i in kinds) types[kinds[i]] = kinds[i]
    for (i = 2; i <= 4; i++) {
        types["bvec" i] = "bool" i
        types["ivec" i] = "int" i
        types["uvec" i] = "uint" i
        types["vec" i] = "float" i
    }
    split("time surface vertex uv position view normal color opacity metallic roughness emission " \
        "clear_coat clear_coat_roughness sheen_color subsurface_color transmission refraction_index thickness absorption", names, " ")
    for (i in names) taken[names[i]] = 1
    shading = "lit"
    blending = "opaque"
}

{
    sub(/\r$/, "")
    lines[NR] = $0
    code = without_comments($0)
    if (code ~ /^[ \t]*#[ \t]*pragma[ \t]/) {
        sub(/^[ \t]*#[ \t]*pragma[ \t]+/, "", code)
        sub(/[ \t]+$/, "", code)
        if (code == "vertex" || code == "fragment") {
            if (code in starts) fail(NR, "`#pragma " code "` is there two times.")
            starts[code] = NR
            stage = code
        } else if (code == "lit" || code == "unlit" || code == "cloth") {
            shading = code
        } else if (code == "transparent") {
            blending = "fade"
        } else if (code == "clear_coat" || code == "refraction") {
            extras[code] = NR
        } else {
            fail(NR, "`#pragma " code "` is not one that Magic knows.")
        }
        lines[NR] = ""
    } else if (uniform != "" || code ~ /(^|[ \t)])uniform[ \t]/) {
        if (uniform == "") uniform_line = NR
        if (stage != "") fail(NR, "A uniform must be before `#pragma vertex` and `#pragma fragment`.")
        uniform = uniform code " "
        lines[NR] = ""
        # The `;` after a field is not the end of the block.
        if (uniform ~ /;[ \t]*$/ && (uniform !~ /\{/ || uniform ~ /\}[^}]*;[ \t]*$/)) {
            add_uniform(uniform_line, uniform)
            uniform = ""
        }
    }
    stage_of[NR] = stage
    # `matc` crashes if a function has no body.
    if (code ~ /void[ \t]+surface[ \t]*\(/) has_function["fragment"] = 1
    if (code ~ /void[ \t]+vertex[ \t]*\(/) has_function["vertex"] = 1
}

END {
    if (failed) exit 1
    if (uniform != "") fail(uniform_line, "This uniform has no end.")
    if (!("fragment" in starts)) fail(NR, "A shader needs `#pragma fragment`.")
    if (!has_function["fragment"]) fail(starts["fragment"], "This part needs `void surface(inout Surface surface)`.")
    if (("vertex" in starts) && !has_function["vertex"])
        fail(starts["vertex"], "This part needs `void vertex(inout Vertex vertex)`.")
    if (("clear_coat" in extras) && shading == "unlit") fail(extras["clear_coat"], "A clear coat needs light.")
    if (("refraction" in extras) && (shading != "lit" || blending != "opaque"))
        fail(extras["refraction"], "Refraction is only for a `lit` shader that is not `transparent`.")
    print "material {"
    print "    name : shader,"
    if (parameters != "") print "    parameters : [ " parameters " ],"
    print "    requires : [ uv0, tangents ],"
    print "    shadingModel : " shading ","
    if ("refraction" in extras) print "    refractionMode : screenspace,\n    refractionType : solid,"
    print "    blending : " blending
    print "}"
    print_stage("vertex")
    print_stage("fragment")
}
