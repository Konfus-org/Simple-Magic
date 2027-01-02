<* A gem that loads textures from picture files with SDL. *>
module sdl_textures;
import sdl3, magic;

// --- Constants and faults ---

<* SDL cannot read the file. The log says why. *>
excuse BAD_FILE @private;

// --- Public API ---

<* @param [&out] out *>
fn uint describe(void* out, uint abi) @export("mg_gem_describe")
{
    return gems::describe(
        out,
        abi,
        "SDL_textures",
        "1.0",
        "Loads textures from .png and .bmp files",
        "Jeremy Hummel",
        requires: { "SDL_base" },
        hooks: { .on_load = &on_load }
    );
}

// --- Private API ---

module sdl_textures @private;
import sdl3, magic;

<* @param [&inout] gem *>
fn void on_load(gems::Gem* gem)
{
    gem.register_asset_serializer(
        assets::serializer{assets::Texture}({ "png", "bmp" }, &try_load_texture, &unload_texture)
    );
}

<*
 @param [&in] source
 @param [&inout] texture
*>
fn void? try_load_texture(assets::Source* source, assets::Texture* texture)
{
    Surface* surface = open_as_rgba(source.data);
    if (!surface)
    {
        source.registry.log.error("SDL cannot read '%s': %s", source.path, sdl3::get_error());
        return BAD_FILE~;
    }
    defer sdl3::destroy_surface(surface);

    *texture = { .width = (uint)surface.w, .height = (uint)surface.h };
    sz row = (sz)surface.w * 4;
    texture.pixels = alloc::new_array(source.registry.allocator, char, row * surface.h);
    // SDL can put a space after each row.
    for (sz y; y < surface.h; y++)
    {
        texture.pixels[y * row:row] = ((char*)surface.pixels + y * surface.pitch)[:row];
    }
}

<*
 @param [&in] registry
 @param [&inout] texture
*>
fn void unload_texture(assets::Registry* registry, assets::Texture* texture)
{
    alloc::free(registry.allocator, texture.pixels);
}

<*
 Gives the picture with 4 bytes for each pixel, or null if SDL cannot read it.

 @param [in] data
*>
fn Surface* open_as_rgba(char[] data)
{
    Surface* surface = sdl3::load_surface_io(sdl3::io_from_const_mem(data.ptr, data.len), true);
    if (!surface) return null;
    defer sdl3::destroy_surface(surface);
    return sdl3::convert_surface(surface, sdl3::PIXELFORMAT_RGBA32);
}
