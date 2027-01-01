<* The compiler of the shaders: the table of functions that a gem can replace. *>
module magic::graphics;
import magic;

// --- Constants and faults ---

const graphics::ShaderCompilerApi COMPILER_DEFAULTS = {
    .compile_shader = fn(compiler, allocator, path) => { .error = "No gem compiles shaders.".copy(allocator) },
    .version = fn(compiler) => 0,
};

// --- Types ---

<*
 The functions of a shader compiler. It is a table of its own, because the code that it makes is for the renderer of the
 same gem, but an app whose shaders are all compiled needs only the renderer.
*>
struct ShaderCompilerApi
{
    graphics::CompileShaderFn compile_shader;
    graphics::CompilerVersionFn version;
}

<* What compiles the shaders of an app while it runs. *>
struct ShaderCompiler
{
    graphics::ShaderCompilerApi api;
    void* backend; // The data of the implementation.
}

<* What a compiler makes from a shader. One of the two is empty. *>
struct CompiledShader
{
    char[] code; // What the renderer gives to the GPU. Owned.
    String error; // What is wrong: one line for each mistake, such as `Assets/water.glsl:12: ...`. Owned.
}

<*
 Compiles the shader in the file `path`, in the format of `assets::Shader`. The app waits for it.

 @param [&inout] compiler
 @param path : "and not the text, because a shader can include the files beside it"
 @return "owned by the caller, from `allocator`"
*>
alias CompileShaderFn = fn graphics::CompiledShader(
    graphics::ShaderCompiler* compiler,
    Allocator allocator,
    String path
);

<*
 Gives a number that is new after a change of the compiler, so that each shader compiles again.

 @param [&in] compiler
*>
alias CompilerVersionFn = fn ulong(graphics::ShaderCompiler* compiler);
