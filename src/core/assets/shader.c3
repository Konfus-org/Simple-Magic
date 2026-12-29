<* The shader asset: a program for the GPU that says how a surface looks. *>
module magic::assets;

// --- Types ---

<*
 A program that a material can name. The core does not read it: the gem of the renderer has the loader, and says what a
 `.shader` file has in it.
*>
struct Shader
{
    char[] code; // What the renderer gives to the GPU. Owned.
}
