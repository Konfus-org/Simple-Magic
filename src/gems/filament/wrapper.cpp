// The part of Filament that the gem uses, as C functions, because Filament has only a C++ API.
//
// The functions take the axes of Magic: +X right, +Y up and +Z forward, with the front of a triangle clockwise.
// Filament has -Z forward and the front counterclockwise, so this file turns the Z of each value around.
#include <filament/Box.h>
#include <filament/Camera.h>
#include <filament/ColorGrading.h>
#include <filament/ColorSpace.h>
#include <filament/Engine.h>
#include <filament/IndexBuffer.h>
#include <filament/IndirectLight.h>
#include <filament/LightManager.h>
#include <filament/Material.h>
#include <filament/MaterialChunkType.h>
#include <filament/MaterialEnums.h>
#include <filament/MaterialInstance.h>
#include <filament/RenderTarget.h>
#include <filament/RenderableManager.h>
#include <filament/Renderer.h>
#include <filament/Scene.h>
#include <filament/Skybox.h>
#include <filament/SwapChain.h>
#include <filament/Texture.h>
#include <filament/TextureSampler.h>
#include <filament/TransformManager.h>
#include <filament/VertexBuffer.h>
#include <filament/View.h>
#include <filament/Viewport.h>
#include <geometry/SurfaceOrientation.h>
#include <math/mat4.h>
#include <math/norm.h>
#include <math/quat.h>
#include <utils/EntityManager.h>
#include <utils/Log.h>
#include <utils/Panic.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <unordered_map>
#include <vector>

#if defined(HAS_COMPILER)
// In compiler.cpp.
std::vector<uint8_t> compile_material(filament::Engine& engine, const char* text, size_t size, std::string& error);
#endif

#if defined(_WIN32)
#define EXPORT extern "C" __declspec(dllexport)
#else
#define EXPORT extern "C" __attribute__((visibility("default")))
#endif

#if defined(__APPLE__)
void* make_layer(void* window, bool is_opengl);
void fit_layer(void* window, unsigned int* width, unsigned int* height);
#endif

#if defined(_WIN32)
// Not <windows.h>, which makes macros of words that Filament and this file use, such as `near`.
extern "C" __declspec(dllimport) int __stdcall IsIconic(void* window);
extern "C" __declspec(dllimport) void* __stdcall LoadLibraryA(const char* name);
extern "C" __declspec(dllimport) void* __stdcall GetProcAddress(void* library, const char* name);
#else
#include <dlfcn.h>
#endif

#if !defined(__APPLE__)
// The functions of Vulkan that Filament calls. The package does not have their header, so this is a part of it.
struct VkDevice_T;
struct VkFence_T;
struct VkPipeline_T;
struct VkQueryPool_T;
struct VkQueue_T;
struct VkSemaphore_T;
struct VkSwapchainKHR_T;
struct VkAllocationCallbacks;
struct VkSubmitInfo;
struct VkPresentInfoKHR;
enum VkResult { VK_SUCCESS = 0, VK_TIMEOUT = 2, VK_ERROR_DEVICE_LOST = -4 };

namespace bluevk {
extern VkResult (*vkQueueSubmit)(VkQueue_T*, uint32_t, const VkSubmitInfo*, VkFence_T*);
extern VkResult (*vkQueueWaitIdle)(VkQueue_T*);
extern VkResult (*vkDeviceWaitIdle)(VkDevice_T*);
extern VkResult (*vkWaitForFences)(VkDevice_T*, uint32_t, VkFence_T* const*, uint32_t, uint64_t);
extern VkResult (*vkGetFenceStatus)(VkDevice_T*, VkFence_T*);
extern VkResult (*vkAcquireNextImageKHR)(VkDevice_T*, VkSwapchainKHR_T*, uint64_t, VkSemaphore_T*, VkFence_T*,
                                         uint32_t*);
extern VkResult (*vkQueuePresentKHR)(VkQueue_T*, const VkPresentInfoKHR*);
extern VkResult (*vkGetQueryPoolResults)(VkDevice_T*, VkQueryPool_T*, uint32_t, uint32_t, size_t, void*, uint64_t,
                                         uint32_t);
extern void (*vkDestroyPipeline)(VkDevice_T*, VkPipeline_T*, const VkAllocationCallbacks*);
} // namespace bluevk
#endif

using namespace filament;
using namespace filament::math;

namespace {

// `matc` made these files from the shaders in src/core/resources.
const uint8_t OPAQUE_PACKAGE[] = {
#include "opaque.inc"
};
const uint8_t TRANSPARENT_PACKAGE[] = {
#include "transparent.inc"
};
const uint8_t PLACEHOLDER_PACKAGE[] = {
#include "placeholder.inc"
};

// The sky gives this part of the light of the sun, so that a side in the shadow is not black.
constexpr float SKY_PART = 0.25f;
constexpr uint32_t SKY_SIZE = 32;

using LogFn = void (*)(void* context, int is_error, const char* message);

struct Vertex {
    float3 position;
    float3 normal;
    float2 uv;
};

struct GpuVertex {
    float3 position;
    short4 tangents;
    float2 uv;
};

struct Mesh {
    VertexBuffer* vertices;
    IndexBuffer* indices;
    Box box;
};

// An entity of Filament, which a different entity of the game can use in the next frame.
struct Drawable {
    utils::Entity entity;
    const Mesh* mesh;
    const MaterialInstance* material;
    uint8_t layers; // The one bit of its layer.
};

struct Line {
    bool is_error;
    std::string text;
};

// The lines that Filament logs from any thread, until the thread of the game takes them.
struct Lines {
    std::mutex mutex;
    std::vector<Line> lines;

    void add(bool is_error, const char* text) {
        std::string line(text);
        while (!line.empty() && line.back() == '\n') line.pop_back();
        if (line.empty()) return;
        std::lock_guard<std::mutex> guard(mutex);
        lines.push_back({is_error, std::move(line)});
    }
};

// A light with a place: a point or a spot.
struct Lamp {
    utils::Entity entity;
    bool is_spot;
};

// What draws one camera of the game. The next frame can use it for a different one.
struct Eye {
    View* view;
    utils::Entity camera;
    Texture* target; // Null for the window.
    uint8_t layers;
};

struct State {
    Lines lines;
    LogFn log;
    void* log_context;
    void* window;
    std::thread::id thread;

    Engine* engine;
    SwapChain* swap_chain;
    Renderer* renderer;
    Scene* scene;
    std::vector<Eye> eyes;
    size_t seen; // The eyes that this frame uses.
    uint32_t width; // Of the window.
    uint32_t height;
    std::unordered_map<const Texture*, RenderTarget*> targets; // For each texture that a camera can draw into.
    ColorGrading* target_colors;
    // The targets that each material shows.
    std::unordered_map<const MaterialInstance*, std::vector<const Texture*>> screens;
    utils::Entity sun;
    Texture* sky_map;
    IndirectLight* sky_light;
    Skybox* sky;
    Material* opaque;
    Material* placeholder;
    Material* transparent;
    Texture* white;
    Texture* flat; // The normal map of a surface with no bumps.

    std::vector<Lamp> lamps;
    size_t lit; // The lamps that this frame uses.
    std::vector<Drawable> drawables;
    size_t drawn; // The drawables that this frame uses.
    bool is_behind; // The GPU did not take a frame in the last wait.
};

#if !defined(__APPLE__)
// Says if Vulkan has a GPU for Filament, which needs version 1.1. Filament looks for one on a thread of its own, and
// stops the app if there is none.
bool has_vulkan() {
#if defined(_WIN32)
    void* library = LoadLibraryA("vulkan-1.dll");
    auto find = [&](const char* name) { return GetProcAddress(library, name); };
#else
    void* library = dlopen("libvulkan.so.1", RTLD_NOW);
    auto find = [&](const char* name) { return dlsym(library, name); };
#endif
    if (!library) return false;

    // The package of Filament does not have the headers of Vulkan. This is `VkInstanceCreateInfo` with nothing in it.
    struct {
        int type = 1;
        const void* next = nullptr;
        uint32_t flags = 0;
        const void* app = nullptr;
        uint32_t layer_count = 0;
        const char* const* layers = nullptr;
        uint32_t extension_count = 0;
        const char* const* extensions = nullptr;
    } info;
    auto create = (int (*)(const void*, const void*, void**))find("vkCreateInstance");
    auto list_gpus = (int (*)(void*, uint32_t*, void**))find("vkEnumeratePhysicalDevices");
    auto describe = (void (*)(void*, void*))find("vkGetPhysicalDeviceProperties");
    auto destroy = (void (*)(void*, const void*))find("vkDestroyInstance");
    void* instance = nullptr;
    if (!create || !list_gpus || !describe || !destroy || create(&info, nullptr, &instance) != 0) return false;
    void* gpus[16];
    uint32_t count = 16;
    bool is_found = false;
    // An error is below 0. The value for a list that is too short is not.
    if (list_gpus(instance, &count, gpus) >= 0) {
        for (uint32_t i = 0; i < count; i++) {
            // Larger than `VkPhysicalDeviceProperties`, which has 824 bytes and starts with the version.
            alignas(8) uint32_t properties[512];
            describe(gpus[i], properties);
            const uint32_t version_1_1 = (1u << 22) | (1u << 12);
            is_found = is_found || properties[0] >= version_1_1;
        }
    }
    destroy(instance, nullptr);
    return is_found;
}
#endif

#if !defined(__APPLE__)
// Filament does not look at the error of a GPU that is gone, and then waits for it with no end. These functions stand
// between Filament and Vulkan. When the GPU is gone they say that all is well, so that Filament can close, and the gem
// then opens it again. Filament calls them on its own thread.
namespace watch {

constexpr uint64_t LONGEST_WAIT = 5'000'000'000; // In nanoseconds. Windows resets a GPU that is stuck after 2 seconds.

std::atomic<bool> is_lost;
thread_local VkQueue_T* queue_of_thread; // What this thread gave work to. Null for the thread that compiles shaders.

decltype(bluevk::vkQueueSubmit) submit;
decltype(bluevk::vkQueueWaitIdle) wait_queue;
decltype(bluevk::vkDeviceWaitIdle) wait_device;
decltype(bluevk::vkWaitForFences) wait_fences;
decltype(bluevk::vkGetFenceStatus) fence_status;
decltype(bluevk::vkAcquireNextImageKHR) acquire;
decltype(bluevk::vkQueuePresentKHR) present;
decltype(bluevk::vkGetQueryPoolResults) query_results;
decltype(bluevk::vkDestroyPipeline) destroy_pipeline;

VkResult check(VkResult result) {
    if (result == VK_ERROR_DEVICE_LOST) is_lost = true;
    return is_lost ? VK_SUCCESS : result;
}

// Puts the functions in place. Each new engine sets the pointers again.
void start() {
    is_lost = false;
    submit = bluevk::vkQueueSubmit;
    wait_queue = bluevk::vkQueueWaitIdle;
    wait_device = bluevk::vkDeviceWaitIdle;
    wait_fences = bluevk::vkWaitForFences;
    fence_status = bluevk::vkGetFenceStatus;
    acquire = bluevk::vkAcquireNextImageKHR;
    present = bluevk::vkQueuePresentKHR;
    query_results = bluevk::vkGetQueryPoolResults;
    destroy_pipeline = bluevk::vkDestroyPipeline;
    bluevk::vkQueueSubmit = [](VkQueue_T* queue, uint32_t count, const VkSubmitInfo* infos, VkFence_T* fence) {
        queue_of_thread = queue;
        return is_lost ? VK_SUCCESS : check(submit(queue, count, infos, fence));
    };
    bluevk::vkQueueWaitIdle = [](VkQueue_T* queue) { return is_lost ? VK_SUCCESS : check(wait_queue(queue)); };
    bluevk::vkDeviceWaitIdle = [](VkDevice_T* device) { return is_lost ? VK_SUCCESS : check(wait_device(device)); };
    bluevk::vkWaitForFences = [](VkDevice_T* device, uint32_t count, VkFence_T* const* fences, uint32_t all,
                                 uint64_t time) {
        if (is_lost) return VK_SUCCESS;
        VkResult result = wait_fences(device, count, fences, all, std::min(time, LONGEST_WAIT));
        if (result == VK_TIMEOUT && time > LONGEST_WAIT) result = VK_ERROR_DEVICE_LOST;
        return check(result);
    };
    bluevk::vkGetFenceStatus = [](VkDevice_T* device, VkFence_T* fence) {
        return is_lost ? VK_SUCCESS : check(fence_status(device, fence));
    };
    bluevk::vkAcquireNextImageKHR = [](VkDevice_T* device, VkSwapchainKHR_T* swap_chain, uint64_t time,
                                       VkSemaphore_T* semaphore, VkFence_T* fence, uint32_t* index) {
        *index = 0;
        if (is_lost) return VK_SUCCESS;
        VkResult result = acquire(device, swap_chain, std::min(time, LONGEST_WAIT), semaphore, fence, index);
        if (result == VK_TIMEOUT && time > LONGEST_WAIT) result = VK_ERROR_DEVICE_LOST;
        return check(result);
    };
    bluevk::vkQueuePresentKHR = [](VkQueue_T* queue, const VkPresentInfoKHR* info) {
        return is_lost ? VK_SUCCESS : check(present(queue, info));
    };
    bluevk::vkGetQueryPoolResults = [](VkDevice_T* device, VkQueryPool_T* pool, uint32_t first, uint32_t count,
                                       size_t size, void* data, uint64_t stride, uint32_t flags) {
        if (!is_lost) {
            VkResult result = check(query_results(device, pool, first, count, size, data, stride, flags));
            if (!is_lost) return result;
        }
        memset(data, 0, size);
        return VK_SUCCESS;
    };
    // Filament destroys a pipeline after a number of frames with no use, and also counts the frames that it skips
    // because the GPU is behind. The GPU can thus still read the pipeline, which stops it. This is rare, so a wait for
    // the GPU costs little.
    bluevk::vkDestroyPipeline = [](VkDevice_T* device, VkPipeline_T* pipeline, const VkAllocationCallbacks* memory) {
        if (queue_of_thread) bluevk::vkQueueWaitIdle(queue_of_thread);
        destroy_pipeline(device, pipeline, memory);
    };
}

} // namespace watch
#endif

float3 to_filament(float3 v) { return {v.x, v.y, -v.z}; }

quatf to_filament(quatf q) { return {q.w, -q.x, -q.y, q.z}; }

// Gives where the +Z of Magic points. The rotation has the order x, y, z, w.
float3 forward_of(const float* rotation) {
    return normalize(to_filament(quatf(rotation[3], rotation[0], rotation[1], rotation[2]) * float3(0, 0, 1)));
}

template <typename T>
void free_array(void* data, size_t, void*) {
    delete[] static_cast<T*>(data);
}

void write_lines(State* state) {
    std::vector<Line> lines;
    {
        std::lock_guard<std::mutex> guard(state->lines.mutex);
        lines.swap(state->lines.lines);
    }
    for (const Line& line : lines) state->log(state->log_context, line.is_error, line.text.c_str());
}

// Sends the log of Filament to `lines`, or back to the console if it is null.
void route_log(Lines* lines) {
    utils::io::ostream::ConsumerCallback info = [](void* to, char const* text) { ((Lines*)to)->add(false, text); };
    utils::io::ostream::ConsumerCallback error = [](void* to, char const* text) { ((Lines*)to)->add(true, text); };
    utils::slog.d.setConsumer(lines ? info : nullptr, lines);
    utils::slog.v.setConsumer(lines ? info : nullptr, lines);
    utils::slog.i.setConsumer(lines ? info : nullptr, lines);
    // Its warnings are for the people who make Filament.
    utils::slog.w.setConsumer(lines ? info : nullptr, lines);
    utils::slog.e.setConsumer(lines ? error : nullptr, lines);
}

// Filament calls this on any thread, and then most often stops the app. Its log must say why.
void log_panic(void* context, const utils::Panic& panic) {
    State* state = (State*)context;
    state->lines.add(true, panic.what());
    if (std::this_thread::get_id() == state->thread) {
        write_lines(state);
    } else {
        fprintf(stderr, "[Filament] %s\n", panic.what()); // The log of the game is for its own thread only.
    }
}

// The levels of a texture, of which the smallest is one pixel.
uint8_t level_count(uint32_t width, uint32_t height) {
    return (uint8_t)(std::floor(std::log2((double)std::max(width, height))) + 1);
}

Texture* make_texture(Engine& engine, const uint8_t* pixels, uint32_t width, uint32_t height, bool is_color) {
    uint8_t levels = level_count(width, height);
    Texture* texture = Texture::Builder()
                           .width(width)
                           .height(height)
                           .levels(levels)
                           .sampler(Texture::Sampler::SAMPLER_2D)
                           .format(is_color ? Texture::InternalFormat::SRGB8_A8 : Texture::InternalFormat::RGBA8)
                           .usage(Texture::Usage::DEFAULT | Texture::Usage::GEN_MIPMAPPABLE)
                           .build(engine);
    size_t size = (size_t)width * height * 4;
    uint8_t* copy = new uint8_t[size];
    memcpy(copy, pixels, size);
    texture->setImage(engine, 0,
                      Texture::PixelBufferDescriptor(copy, size, Texture::Format::RGBA, Texture::Type::UBYTE,
                                                     free_array<uint8_t>));
    if (levels > 1) texture->generateMipmaps(engine);
    return texture;
}

// Gives the space of the surface at each vertex: X is to the right in the texture, Y is up in it, and Z is the normal.
std::vector<short4> make_tangents(const Vertex* vertices, uint32_t vertex_count, const uint32_t* indices,
                                  uint32_t index_count) {
    std::vector<float3> positions(vertex_count);
    std::vector<float3> normals(vertex_count);
    std::vector<float2> uvs(vertex_count);
    for (uint32_t i = 0; i < vertex_count; i++) {
        positions[i] = to_filament(vertices[i].position);
        normals[i] = to_filament(vertices[i].normal);
        uvs[i] = vertices[i].uv;
    }
    // Filament gives a triangle with no area in the texture a direction that is not related to the others.
    std::vector<uint3> triangles;
    for (uint32_t i = 0; i < index_count; i += 3) {
        uint3 triangle = {indices[i], indices[i + 1], indices[i + 2]};
        float2 a = uvs[triangle.y] - uvs[triangle.x];
        float2 b = uvs[triangle.z] - uvs[triangle.x];
        if (a.x * b.y != a.y * b.x) triangles.push_back(triangle);
    }

    using Builder = geometry::SurfaceOrientation::Builder;
    std::unique_ptr<geometry::SurfaceOrientation> with_normals(
        Builder().vertexCount(vertex_count).normals(normals.data()).build());
    std::vector<short4> tangents(vertex_count);
    with_normals->getQuats(tangents.data(), vertex_count);
    if (triangles.empty()) return tangents;

    std::unique_ptr<geometry::SurfaceOrientation> with_uvs(Builder()
                                                               .vertexCount(vertex_count)
                                                               .normals(normals.data())
                                                               .positions(positions.data())
                                                               .uvs(uvs.data())
                                                               .triangleCount(triangles.size())
                                                               .triangles(triangles.data())
                                                               .build());
    std::vector<quatf> found(vertex_count);
    with_uvs->getQuats(found.data(), vertex_count);
    for (uint32_t i = 0; i < vertex_count; i++) {
        // The result has a wrong normal where the triangles of a vertex have opposite textures, as in the middle of a
        // mirrored model. Any direction in the surface is then as good.
        float3 normal = found[i] * float3(0, 0, 1);
        if (dot(normal, normals[i]) > 0.99f * length(normals[i])) tangents[i] = packSnorm16(found[i].xyzw);
    }
    return tangents;
}

// The colour of the sky in a direction, from 0 to 1 as a screen has it: the ground, the horizon and the top.
float3 sky_color(float up) {
    const float3 ground = {0.30f, 0.28f, 0.26f};
    const float3 horizon = {0.80f, 0.86f, 0.92f};
    const float3 top = {0.30f, 0.50f, 0.80f};
    if (up >= 0) return mix(horizon, top, std::pow(up, 0.6f));
    return mix(horizon, ground, std::min(1.0f, -up * 6));
}

// A sky with no clouds. It is small because it has no detail, and has one level because each rougher one is as smooth.
Texture* make_sky_map(Engine& engine) {
    const size_t face_size = SKY_SIZE * SKY_SIZE * 4;
    uint8_t* pixels = new uint8_t[face_size * 6];
    uint8_t* at = pixels;
    for (int face = 0; face < 6; face++) {
        for (uint32_t y = 0; y < SKY_SIZE; y++) {
            for (uint32_t x = 0; x < SKY_SIZE; x++) {
                float u = 2 * (x + 0.5f) / SKY_SIZE - 1;
                float v = 1 - 2 * (y + 0.5f) / SKY_SIZE;
                // The faces are +X, -X, +Y, -Y, +Z and -Z. Only the height of the direction has an effect.
                float up = face == 2 ? 1 : face == 3 ? -1 : v;
                float3 color = sky_color(up / std::sqrt(1 + u * u + v * v)) * 255;
                *at++ = (uint8_t)color.x;
                *at++ = (uint8_t)color.y;
                *at++ = (uint8_t)color.z;
                *at++ = 255;
            }
        }
    }
    Texture* map = Texture::Builder()
                       .width(SKY_SIZE)
                       .height(SKY_SIZE)
                       .levels(1)
                       .sampler(Texture::Sampler::SAMPLER_CUBEMAP)
                       .format(Texture::InternalFormat::SRGB8_A8)
                       .build(engine);
    map->setImage(engine, 0, 0, 0, 0, SKY_SIZE, SKY_SIZE, 6,
                  Texture::PixelBufferDescriptor(pixels, face_size * 6, Texture::Format::RGBA, Texture::Type::UBYTE,
                                                 free_array<uint8_t>));
    return map;
}

void make_scene(State* state) {
    Engine& engine = *state->engine;
    state->scene = engine.createScene();
    // A material reads linear colours from a texture, and not those for a screen.
    state->target_colors =
        ColorGrading::Builder().outputColorSpace(color::Rec709 - color::Linear - color::D65).build(engine);

    state->sky_map = make_sky_map(engine);
    // The light that comes from above and from below, as spherical harmonics. The order is 1, y, z, x.
    const float3 light[4] = {{0.55f, 0.62f, 0.72f}, {0.18f, 0.24f, 0.34f}, {0, 0, 0}, {0, 0, 0}};
    state->sky_light = IndirectLight::Builder().reflections(state->sky_map).irradiance(2, light).build(engine);
    state->sky = Skybox::Builder().environment(state->sky_map).showSun(true).build(engine);
    state->sky->setLayerMask(0xFF, 0xFF); // A camera that sees any layer sees it.
    state->scene->setIndirectLight(state->sky_light);
    state->scene->setSkybox(state->sky);

    LightManager::ShadowOptions shadows;
    shadows.mapSize = 2048;
    shadows.shadowCascades = 3;
    shadows.shadowFar = 200; // Farther away, a shadow is smaller than a pixel of its map.
    state->sun = utils::EntityManager::get().create();
    LightManager::Builder(LightManager::Type::SUN).castShadows(true).shadowOptions(shadows).build(engine, state->sun);
    state->scene->addEntity(state->sun);

    state->opaque = Material::Builder().package(OPAQUE_PACKAGE, sizeof(OPAQUE_PACKAGE)).build(engine);
    state->transparent = Material::Builder().package(TRANSPARENT_PACKAGE, sizeof(TRANSPARENT_PACKAGE)).build(engine);
    state->placeholder = Material::Builder().package(PLACEHOLDER_PACKAGE, sizeof(PLACEHOLDER_PACKAGE)).build(engine);
    const uint8_t white[4] = {255, 255, 255, 255};
    state->white = make_texture(engine, white, 1, 1, true);
    const uint8_t flat[4] = {128, 128, 255, 255};
    state->flat = make_texture(engine, flat, 1, 1, false);
}

// Gives null if `code` is a shader that `matc` made for this version of Filament and for a surface, or else what is wrong.
// Filament stops the app if it gets anything else.
const char* fault_of_shader(const uint8_t* code, size_t size) {
    // Each part of the file has a tag of 8 bytes, a size of 4 bytes and its data.
    const char* no_shader = "It is not compiled. ./build.sh compiles the shaders of a sample.";
    bool has_version = false;
    size_t at = 0;
    while (at < size) {
        uint64_t tag;
        uint32_t length;
        if (size - at < sizeof(tag) + sizeof(length)) return no_shader;
        memcpy(&tag, code + at, sizeof(tag));
        memcpy(&length, code + at + sizeof(tag), sizeof(length));
        at += sizeof(tag) + sizeof(length);
        if (length > size - at) return no_shader;
        if (tag == filamat::ChunkType::MaterialVersion && length == sizeof(uint32_t)) {
            uint32_t version;
            memcpy(&version, code + at, sizeof(version));
            if (version != MATERIAL_VERSION) return "It is compiled for a different version of Filament.";
            has_version = true;
        }
        if (tag == filamat::ChunkType::MaterialDomain && length && code[at] != (uint8_t)MaterialDomain::SURFACE) {
            return "Only a shader with the domain `surface` can draw a model.";
        }
        at += length;
    }
    return has_version ? nullptr : no_shader;
}

TextureSampler smooth_sampler() {
    TextureSampler sampler(TextureSampler::MinFilter::LINEAR_MIPMAP_LINEAR, TextureSampler::MagFilter::LINEAR,
                           TextureSampler::WrapMode::REPEAT);
    sampler.setAnisotropy(8);
    return sampler;
}

std::vector<Material::ParameterInfo> parameters_of(const Material* material) {
    std::vector<Material::ParameterInfo> parameters(material->getParameterCount());
    material->getParameters(parameters.data(), parameters.size());
    return parameters;
}

template <typename T>
void set_numbers(MaterialInstance* instance, const char* name, const float* numbers, uint32_t count) {
    T n[4] = {};
    for (uint32_t i = 0; i < count; i++) n[i] = (T)numbers[i];
    switch (count) {
        case 1: instance->setParameter(name, n[0]); break;
        case 2: instance->setParameter(name, filament::math::details::TVec2<T>(n[0], n[1])); break;
        case 3: instance->setParameter(name, filament::math::details::TVec3<T>(n[0], n[1], n[2])); break;
        case 4: instance->setParameter(name, filament::math::details::TVec4<T>(n[0], n[1], n[2], n[3])); break;
    }
}

// Gives false if the shader has no parameter with this name and this count of numbers.
bool set_value(MaterialInstance* instance, const char* name, const float* numbers, uint32_t count) {
    using Type = backend::UniformType;
    for (const Material::ParameterInfo& parameter : parameters_of(instance->getMaterial())) {
        if (strcmp(parameter.name, name)) continue;
        if (parameter.isSampler || parameter.isSubpass || parameter.count != 1 || !count || count > 4) return false;
        // Each kind has four types, for 1 to 4 numbers.
        uint32_t type = (uint32_t)parameter.type;
        if (parameter.type > Type::UINT4 || type % 4 != count - 1) return false;
        switch ((Type)(type - type % 4)) {
            case Type::BOOL: set_numbers<bool>(instance, name, numbers, count); break;
            case Type::FLOAT: set_numbers<float>(instance, name, numbers, count); break;
            case Type::INT: set_numbers<int32_t>(instance, name, numbers, count); break;
            default: set_numbers<uint32_t>(instance, name, numbers, count); break;
        }
        return true;
    }
    return false;
}

// A normal map that is not there leaves the surface flat.
const Texture* default_texture(const State* state, const char* name) {
    return strcmp(name, "normal_map") ? state->white : state->flat;
}

bool set_texture(State* state, MaterialInstance* instance, const char* name, const Texture* texture) {
    for (const Material::ParameterInfo& parameter : parameters_of(instance->getMaterial())) {
        if (strcmp(parameter.name, name) || !parameter.isSampler) continue;
        instance->setParameter(name, texture, smooth_sampler());
        if (state->targets.count(texture)) state->screens[instance].push_back(texture);
        return true;
    }
    return false;
}

void show(State* state, const Drawable& drawable, bool is_shown) {
    RenderableManager& renderables = state->engine->getRenderableManager();
    renderables.setLayerMask(renderables.getInstance(drawable.entity), 0xFF, is_shown ? drawable.layers : 0);
}

void remove_drawable(State* state, const Drawable& drawable) {
    state->scene->remove(drawable.entity);
    state->engine->destroy(drawable.entity);
    utils::EntityManager::get().destroy(drawable.entity);
}

void remove_lamp(State* state, const Lamp& lamp) {
    state->scene->remove(lamp.entity);
    state->engine->destroy(lamp.entity);
    utils::EntityManager::get().destroy(lamp.entity);
}

void close(State* state) {
    if (Engine* engine = state->engine) {
        for (const Drawable& drawable : state->drawables) remove_drawable(state, drawable);
        for (const Lamp& lamp : state->lamps) remove_lamp(state, lamp);
        engine->destroy(state->sun);
        utils::EntityManager::get().destroy(state->sun);
        engine->destroy(state->white);
        engine->destroy(state->flat);
        engine->destroy(state->opaque);
        engine->destroy(state->placeholder);
        engine->destroy(state->transparent);
        engine->destroy(state->sky);
        engine->destroy(state->sky_light);
        engine->destroy(state->sky_map);
        for (const Eye& eye : state->eyes) {
            engine->destroy(eye.view);
            engine->destroyCameraComponent(eye.camera);
            utils::EntityManager::get().destroy(eye.camera);
        }
        engine->destroy(state->target_colors);
        engine->destroy(state->scene);
        engine->destroy(state->renderer);
        engine->destroy(state->swap_chain);
        Engine::destroy(engine);
    }
    write_lines(state);
    route_log(nullptr);
    utils::Panic::setPanicHandler(nullptr, nullptr);
    delete state;
}

} // namespace

// `window` is the handle of the operating system, and `backend` is a value of `Engine::Backend`.
// Gives null if Filament did not start. The log then says why.
EXPORT State* mg_filament_open(void* window, int backend, LogFn log, void* log_context) {
    State* state = new State();
    state->log = log;
    state->log_context = log_context;
    state->window = window;
    state->thread = std::this_thread::get_id();
    route_log(&state->lines);
    utils::Panic::setPanicHandler(log_panic, state);
#if defined(_WIN32)
    // Windows can have a Vulkan driver that draws with Direct3D, beside the driver of the GPU. Filament takes it for a
    // GPU as good as the real one, and its picture is black.
    if (!getenv("VK_LOADER_DRIVERS_DISABLE")) _putenv_s("VK_LOADER_DRIVERS_DISABLE", "*dzn*");
#endif
    Engine::Backend wanted = (Engine::Backend)backend;
#if defined(__APPLE__)
    // The default is Metal, which each Mac has. Filament stops the app if this library is not there.
    if (wanted == Engine::Backend::VULKAN && !dlopen("libvulkan.1.dylib", RTLD_NOW)) {
        state->lines.add(true, "This Mac has no Vulkan. Install the Vulkan SDK, or draw with Metal.");
        close(state);
        return nullptr;
    }
#else
    bool can_use_vulkan = has_vulkan();
    if (wanted == Engine::Backend::DEFAULT) wanted = can_use_vulkan ? Engine::Backend::VULKAN : Engine::Backend::OPENGL;
    if (wanted == Engine::Backend::VULKAN && !can_use_vulkan) {
        state->lines.add(true, "Vulkan 1.1 has no GPU on this machine.");
        close(state);
        return nullptr;
    }
#endif
    state->engine = Engine::Builder().backend(wanted).build();
    if (!state->engine) {
        close(state);
        return nullptr;
    }

#if !defined(__APPLE__)
    if (state->engine->getBackend() == Engine::Backend::VULKAN) watch::start();
#endif

    void* target = window;
#if defined(__APPLE__)
    target = make_layer(window, state->engine->getBackend() == Engine::Backend::OPENGL);
#endif
    state->swap_chain = state->engine->createSwapChain(target);
    state->renderer = state->engine->createRenderer();
    state->renderer->setClearOptions({.clear = true}); // To black, for a frame with no camera.
    make_scene(state);
    return state;
}

EXPORT void mg_filament_close(State* state) { close(state); }

// Says if the GPU is gone, such as after a reset of its driver. Only a close is then of use.
EXPORT bool mg_filament_is_lost(State* state) {
#if defined(__APPLE__)
    return false;
#else
    return state->engine->getBackend() == Engine::Backend::VULKAN && watch::is_lost;
#endif
}

EXPORT const char* mg_filament_backend_name(State* state) {
    switch (state->engine->getBackend()) {
        case Engine::Backend::OPENGL: return "OpenGL";
        case Engine::Backend::VULKAN: return "Vulkan";
        case Engine::Backend::METAL: return "Metal";
        default: return "no backend";
    }
}

// Gives null if Filament cannot draw the mesh.
EXPORT Mesh* mg_filament_create_mesh(State* state, const Vertex* vertices, uint32_t vertex_count,
                                     const uint32_t* indices, uint32_t index_count) {
    for (uint32_t i = 0; i < vertex_count; i++) {
        const float3& place = vertices[i].position;
        if (!std::isfinite(place.x + place.y + place.z)) {
            state->lines.add(true, "A mesh has a vertex with no place, so it is not drawn.");
            return nullptr;
        }
    }
    Engine& engine = *state->engine;
    std::vector<short4> tangents = make_tangents(vertices, vertex_count, indices, index_count);

    GpuVertex* gpu_vertices = new GpuVertex[vertex_count];
    float3 low = to_filament(vertices[0].position);
    float3 high = low;
    for (uint32_t i = 0; i < vertex_count; i++) {
        float3 position = to_filament(vertices[i].position);
        gpu_vertices[i] = {position, tangents[i], vertices[i].uv};
        low = min(low, position);
        high = max(high, position);
    }
    uint32_t* gpu_indices = new uint32_t[index_count];
    for (uint32_t i = 0; i < index_count; i += 3) {
        gpu_indices[i] = indices[i];
        gpu_indices[i + 1] = indices[i + 2];
        gpu_indices[i + 2] = indices[i + 1];
    }

    Mesh* mesh = new Mesh();
    // A flat mesh has a box with no depth, which Filament refuses.
    mesh->box.center = (low + high) * 0.5f;
    mesh->box.halfExtent = max((high - low) * 0.5f, float3(0.001f));
    mesh->vertices = VertexBuffer::Builder()
                         .vertexCount(vertex_count)
                         .bufferCount(1)
                         .attribute(VertexAttribute::POSITION, 0, VertexBuffer::AttributeType::FLOAT3,
                                    offsetof(GpuVertex, position), sizeof(GpuVertex))
                         .attribute(VertexAttribute::TANGENTS, 0, VertexBuffer::AttributeType::SHORT4,
                                    offsetof(GpuVertex, tangents), sizeof(GpuVertex))
                         .normalized(VertexAttribute::TANGENTS)
                         .attribute(VertexAttribute::UV0, 0, VertexBuffer::AttributeType::FLOAT2,
                                    offsetof(GpuVertex, uv), sizeof(GpuVertex))
                         .build(engine);
    mesh->vertices->setBufferAt(
        engine, 0,
        VertexBuffer::BufferDescriptor(gpu_vertices, vertex_count * sizeof(GpuVertex), free_array<GpuVertex>));
    mesh->indices =
        IndexBuffer::Builder().indexCount(index_count).bufferType(IndexBuffer::IndexType::UINT).build(engine);
    mesh->indices->setBuffer(engine, IndexBuffer::BufferDescriptor(gpu_indices, index_count * sizeof(uint32_t),
                                                                   free_array<uint32_t>));
    return mesh;
}

// No drawable can use the mesh. The same is true for each destroy function below.
EXPORT void mg_filament_destroy_mesh(State* state, Mesh* mesh) {
    state->engine->destroy(mesh->vertices);
    state->engine->destroy(mesh->indices);
    delete mesh;
}

static bool can_have_texture(State* state, uint32_t width, uint32_t height) {
    size_t most = Texture::getMaxTextureSize(*state->engine, Texture::Sampler::SAMPLER_2D);
    if (width && height && width <= most && height <= most) return true;
    std::string size = std::to_string(width) + " x " + std::to_string(height);
    state->lines.add(true, ("The GPU cannot have a picture of " + size + ", so it is not drawn.").c_str());
    return false;
}

// Gives null if the GPU cannot have the picture.
EXPORT Texture* mg_filament_create_texture(State* state, const uint8_t* pixels, uint32_t width, uint32_t height,
                                           bool is_color) {
    if (!can_have_texture(state, width, height)) return nullptr;
    return make_texture(*state->engine, pixels, width, height, is_color);
}

// Makes a black texture that a camera can draw into. Gives null if the GPU cannot have it.
EXPORT Texture* mg_filament_create_target(State* state, uint32_t width, uint32_t height) {
    Engine& engine = *state->engine;
    if (!can_have_texture(state, width, height)) return nullptr;
    // It keeps linear colours, and 8 bits are too few for the dark ones.
    Texture* texture = Texture::Builder()
                           .width(width)
                           .height(height)
                           .levels(level_count(width, height))
                           .sampler(Texture::Sampler::SAMPLER_2D)
                           .format(Texture::InternalFormat::R11F_G11F_B10F)
                           .usage(Texture::Usage::DEFAULT | Texture::Usage::COLOR_ATTACHMENT |
                                  Texture::Usage::GEN_MIPMAPPABLE)
                           .build(engine);
    size_t count = (size_t)width * height;
    texture->setImage(engine, 0,
                      Texture::PixelBufferDescriptor(new uint32_t[count](), count * sizeof(uint32_t),
                                                     Texture::Format::RGB, Texture::Type::UINT_10F_11F_11F_REV,
                                                     free_array<uint32_t>));
    if (texture->getLevels() > 1) texture->generateMipmaps(engine);
    state->targets[texture] =
        RenderTarget::Builder().texture(RenderTarget::AttachmentPoint::COLOR, texture).build(engine);
    return texture;
}

EXPORT void mg_filament_destroy_texture(State* state, Texture* texture) {
    if (!texture) return;
    auto target = state->targets.find(texture);
    if (target != state->targets.end()) {
        state->engine->destroy(target->second);
        state->targets.erase(target);
    }
    state->engine->destroy(texture);
}

// `code` is what `matc` made from a `.glsl` file. Gives null if Filament cannot draw a model with it. The log then says
// why, with `name`.
EXPORT Material* mg_filament_create_shader(State* state, const char* name, const uint8_t* code, size_t size) {
    const char* fault = fault_of_shader(code, size);
    Material* shader = fault ? nullptr : Material::Builder().package(code, size).build(*state->engine);
    if (!fault && !shader) fault = "Filament does not accept it.";
    if (shader) {
        AttributeBitset missing = shader->getRequiredAttributes();
        for (VertexAttribute there : {VertexAttribute::POSITION, VertexAttribute::TANGENTS, VertexAttribute::UV0}) {
            missing.unset((size_t)there);
        }
        if (missing.any()) fault = "It requires more than `uv0` and `tangents`, and a model has no more.";
        for (const Material::ParameterInfo& parameter : parameters_of(shader)) {
            if (parameter.isSubpass || (parameter.isSampler && parameter.samplerType != backend::SamplerType::SAMPLER_2D))
                fault = "Each texture of a shader must have the type `sampler2d`.";
        }
    }
    if (!fault) return shader;
    if (shader) state->engine->destroy(shader);
    state->lines.add(true, (std::string("The shader ") + name + " is not used. " + fault).c_str());
    write_lines(state);
    return nullptr;
}

// Compiles a material definition for the graphics library of `state`, or for each one if it is null. Gives null if it does
// not compile, and `log` then gets why. `mg_filament_free_code` frees the code.
EXPORT uint8_t* mg_filament_compile_shader(State* state, const char* text, size_t size, size_t* code_size, LogFn log,
                                           void* log_context) {
#if defined(HAS_COMPILER)
    // The compiler writes each mistake to the log of Filament.
    Lines lines;
    route_log(&lines);
    Engine* engine = state ? state->engine : Engine::create(Engine::Backend::NOOP); // It needs the threads of one.
    std::string error;
    std::vector<uint8_t> code;
    if (engine) code = compile_material(*engine, text, size, error);
    if (engine && !state) Engine::destroy(&engine);
    route_log(state ? &state->lines : nullptr);

    if (!code.empty()) {
        uint8_t* copy = new uint8_t[code.size()];
        memcpy(copy, code.data(), code.size());
        *code_size = code.size();
        return copy;
    }
    if (!error.empty()) log(log_context, true, error.c_str());
    std::lock_guard<std::mutex> guard(lines.mutex);
    for (const Line& line : lines.lines) {
        if (line.is_error) log(log_context, true, line.text.c_str());
    }
#else
    log(log_context, true, "This build has no shader compiler. ./build.sh compiles the shaders of a sample.");
#endif
    return nullptr;
}

EXPORT void mg_filament_free_code(uint8_t* code) { delete[] code; }

// No material can use the shader.
EXPORT void mg_filament_destroy_shader(State* state, Material* shader) {
    if (shader) state->engine->destroy(shader);
}

// `shader` is null for the one of this file, and `color_map` can be null.
EXPORT MaterialInstance* mg_filament_create_material(State* state, Material* shader, const float* color, float metallic,
                                                     float roughness, Texture* color_map, bool is_placeholder) {
    if (is_placeholder) shader = state->placeholder;
    if (!shader) shader = color[3] < 1 ? state->transparent : state->opaque;
    MaterialInstance* instance = shader->createInstance();
    for (const Material::ParameterInfo& parameter : parameters_of(shader)) {
        if (!parameter.isSampler) continue;
        instance->setParameter(parameter.name, default_texture(state, parameter.name), smooth_sampler());
    }
    // A shader does not need to have these.
    if (color_map) set_texture(state, instance, "color_map", color_map);
    if (!set_value(instance, "color", color, 4)) set_value(instance, "color", color, 3);
    set_value(instance, "metallic", &metallic, 1);
    set_value(instance, "roughness", &roughness, 1);
    return instance;
}

// Gives false if the shader of the material has no parameter with this name and this count of numbers.
EXPORT bool mg_filament_set_value(MaterialInstance* material, const char* name, const float* numbers, uint32_t count) {
    return set_value(material, name, numbers, count);
}

// Gives false if the shader of the material has no texture with this name. A null texture is white, or
// flat for a normal map.
EXPORT bool mg_filament_set_texture(State* state, MaterialInstance* material, const char* name, Texture* texture) {
    return set_texture(state, material, name, texture ? texture : default_texture(state, name));
}

EXPORT void mg_filament_destroy_material(State* state, MaterialInstance* material) {
    state->screens.erase(material);
    state->engine->destroy(material);
}

// Says if there is something to draw on. A minimized window keeps its size in Magic, but Vulkan gets a size of 0, and
// Filament stops the app if it cannot make a swap chain.
EXPORT bool mg_filament_has_area(void* window) {
#if defined(_WIN32)
    return !IsIconic(window);
#else
    return true;
#endif
}

// Gives false if the window has no area, such as when it is minimized. The frame of Filament starts at its end, because
// Filament makes a material ready only for the frames that start after it.
EXPORT bool mg_filament_begin_frame(State* state, uint32_t width, uint32_t height) {
    write_lines(state);
#if defined(__APPLE__)
    fit_layer(state->window, &width, &height);
#endif
    if (!mg_filament_has_area(state->window)) return false;
    if (!width || !height) return false;
    state->width = width;
    state->height = height;
    state->seen = 0;
    return true;
}

// Gives the next eye, which sees nothing and draws over the whole window or texture.
static Eye& add_eye(State* state, Texture* target) {
    Engine& engine = *state->engine;
    if (state->seen == state->eyes.size()) {
        utils::Entity camera = utils::EntityManager::get().create();
        View* view = engine.createView();
        view->setScene(state->scene);
        view->setCamera(engine.createCamera(camera));
        state->eyes.push_back({view, camera, nullptr, 0});
    }
    Eye& eye = state->eyes[state->seen++];
    eye.target = target;
    eye.layers = 0;
    eye.view->setViewport({0, 0, state->width, state->height});
    eye.view->setFrontFaceWindingInverted(false);
    eye.view->setColorGrading(target ? state->target_colors : nullptr);
    // FXAA would make a step of 8 bits before the texture.
    eye.view->setAntiAliasing(target ? AntiAliasing::NONE : AntiAliasing::FXAA);
    eye.view->setMultiSampleAntiAliasingOptions({.enabled = target != nullptr});
    return eye;
}

// `area` is the x, the y, the width and the height of the part that the view fills, from the top left corner. The whole
// target is 1 wide and 1 high. The rotation has the order x, y, z, w. A null target is the window.
EXPORT void mg_filament_add_view(State* state, Texture* target, const float* area, uint8_t layers,
                                 const float* position, const float* rotation, float field_of_view,
                                 float near_distance, float far_distance) {
    uint32_t width = target ? (uint32_t)target->getWidth() : state->width;
    uint32_t height = target ? (uint32_t)target->getHeight() : state->height;
    // Two areas that touch have no gap, because both round the same edge.
    auto pixel = [](float place, uint32_t size) { return std::min((uint32_t)std::lround(place * size), size); };
    uint32_t left = pixel(area[0], width);
    uint32_t right = pixel(area[0] + area[2], width);
    uint32_t top = pixel(area[1], height);
    uint32_t bottom = pixel(area[1] + area[3], height);
    if (left == right || top == bottom) return;

    Eye& eye = add_eye(state, target);
    eye.layers = layers;
    // The first row of a texture is its top one, but OpenGL draws the lowest row first. So the picture goes upside down.
    bool is_flipped = target && state->engine->getBackend() == Engine::Backend::OPENGL;
    uint32_t low = is_flipped ? top : height - bottom;
    eye.view->setViewport({(int32_t)left, (int32_t)low, right - left, bottom - top});
    eye.view->setFrontFaceWindingInverted(is_flipped);
    Camera* camera = state->engine->getCameraComponent(eye.camera);
    double aspect = (double)(right - left) / (bottom - top);
    camera->setProjection(field_of_view, aspect, near_distance, far_distance, Camera::Fov::VERTICAL);
    camera->setScaling({1, is_flipped ? -1 : 1});
    quatf turn = to_filament(quatf(rotation[3], rotation[0], rotation[1], rotation[2]));
    float3 place = to_filament(float3(position[0], position[1], position[2]));
    camera->setModelMatrix(mat4f::translation(place) * mat4f(turn));
}

EXPORT void mg_filament_set_sun(State* state, const float* rotation, const float* color, float intensity) {
    LightManager& lights = state->engine->getLightManager();
    LightManager::Instance sun = lights.getInstance(state->sun);
    lights.setDirection(sun, forward_of(rotation));
    lights.setColor(sun, LinearColor(color[0], color[1], color[2]));
    lights.setIntensity(sun, intensity);
    state->sky_light->setIntensity(intensity * SKY_PART);
}

EXPORT void mg_filament_start_lamps(State* state) { state->lit = 0; }

// The angle of a spot is from one side of its cone to the other, in degrees.
EXPORT void mg_filament_add_lamp(State* state, bool is_spot, const float* position, const float* rotation,
                                 const float* color, float intensity, float range, float angle) {
    if (state->lit == state->lamps.size()) state->lamps.push_back({utils::EntityManager::get().create(), false});
    Lamp& lamp = state->lamps[state->lit++];
    LightManager& lights = state->engine->getLightManager();
    // Filament cannot change the kind of a light.
    if (!lights.hasComponent(lamp.entity) || lamp.is_spot != is_spot) {
        lamp.is_spot = is_spot;
        LightManager::Builder(is_spot ? LightManager::Type::SPOT : LightManager::Type::POINT)
            .build(*state->engine, lamp.entity);
        state->scene->addEntity(lamp.entity);
    }
    LightManager::Instance light = lights.getInstance(lamp.entity);
    lights.setPosition(light, to_filament(float3(position[0], position[1], position[2])));
    lights.setDirection(light, forward_of(rotation));
    lights.setColor(light, LinearColor(color[0], color[1], color[2]));
    lights.setIntensityCandela(light, intensity);
    lights.setFalloff(light, range);
    float half = angle * (float)filament::math::f::DEG_TO_RAD / 2;
    if (is_spot) lights.setSpotLightCone(light, half * 0.8f, half); // The edge is soft.
}

// Removes each lamp that `mg_filament_add_lamp` did not set since `mg_filament_start_lamps`.
EXPORT void mg_filament_end_lamps(State* state) {
    while (state->lamps.size() > state->lit) {
        remove_lamp(state, state->lamps.back());
        state->lamps.pop_back();
    }
}

EXPORT void mg_filament_start_draws(State* state) { state->drawn = 0; }

EXPORT void mg_filament_draw(State* state, const Mesh* mesh, const MaterialInstance* material, const float* position,
                             const float* rotation, const float* scale, uint8_t layer) {
    Engine& engine = *state->engine;
    uint8_t layers = layer < 8 ? (uint8_t)(1u << layer) : 0;
    if (state->drawn == state->drawables.size()) {
        state->drawables.push_back({utils::EntityManager::get().create(), nullptr, nullptr, 0});
        state->scene->addEntity(state->drawables.back().entity);
    }
    Drawable& drawable = state->drawables[state->drawn++];
    if (drawable.mesh != mesh || drawable.material != material) {
        drawable.mesh = mesh;
        drawable.material = material;
        engine.getRenderableManager().destroy(drawable.entity);
        RenderableManager::Builder(1)
            .geometry(0, RenderableManager::PrimitiveType::TRIANGLES, mesh->vertices, mesh->indices)
            .material(0, material)
            .boundingBox(mesh->box)
            .castShadows(true)
            .receiveShadows(true)
            .layerMask(0xFF, layers)
            .build(engine, drawable.entity);
        drawable.layers = layers;
    }
    if (drawable.layers != layers) {
        drawable.layers = layers;
        show(state, drawable, true);
    }

    TransformManager& transforms = engine.getTransformManager();
    if (!transforms.hasComponent(drawable.entity)) transforms.create(drawable.entity);
    quatf turn = to_filament(quatf(rotation[3], rotation[0], rotation[1], rotation[2]));
    mat4f place = mat4f::translation(to_filament(float3(position[0], position[1], position[2]))) * mat4f(turn) *
                  mat4f::scaling(float3(scale[0], scale[1], scale[2]));
    transforms.setTransform(transforms.getInstance(drawable.entity), place);
}

// Removes each drawable that got no draw since `mg_filament_start_draws`. The caller can then destroy what it used.
EXPORT void mg_filament_end_draws(State* state) {
    while (state->drawables.size() > state->drawn) {
        remove_drawable(state, state->drawables.back());
        state->drawables.pop_back();
    }
}

// The app must stay alive when the GPU is stuck. After one long wait the later ones are short, so that the app still
// reads its input.
constexpr std::chrono::milliseconds LONGEST_FRAME(1000);
constexpr std::chrono::milliseconds FRAME_WHEN_BEHIND(16);

// Waits until the GPU can take a frame, but not longer than the limits above.
static void wait_for_gpu(State* state) {
    using namespace std::chrono;
    bool is_opengl = state->engine->getBackend() == Engine::Backend::OPENGL;
    auto end = steady_clock::now() + (state->is_behind ? FRAME_WHEN_BEHIND : LONGEST_FRAME);
    while (!state->renderer->shouldRenderFrame() && !mg_filament_is_lost(state)) {
        nanoseconds left = end - steady_clock::now();
        if (left.count() <= 0) {
            if (!state->is_behind) {
                state->lines.add(true, "The GPU took no frame for a long time, such as at a slow first start.");
            }
            state->is_behind = true;
            return;
        }
        // OpenGL says that a frame is complete only after later commands, and there are none during a wait.
        if (is_opengl && state->engine->flushAndWait((uint64_t)left.count())) continue;
        std::this_thread::sleep_for(microseconds(500));
    }
    state->is_behind = false;
}

// Shows or hides each drawable whose material shows the texture.
static void show_screens(State* state, const Texture* texture, bool is_shown) {
    if (state->screens.empty()) return;
    for (const Drawable& drawable : state->drawables) {
        auto screen = state->screens.find(drawable.material);
        if (screen == state->screens.end()) continue;
        const std::vector<const Texture*>& textures = screen->second;
        if (std::find(textures.begin(), textures.end(), texture) != textures.end()) show(state, drawable, is_shown);
    }
}

static void render(State* state, const Eye& eye) {
    eye.view->setVisibleLayers(0xFF, eye.layers);
    if (!eye.target) {
        state->renderer->render(eye.view);
        return;
    }
    // The GPU cannot read a texture and draw into it at the same time.
    show_screens(state, eye.target, false);
    eye.view->setRenderTarget(state->targets.at(eye.target));
    state->renderer->render(eye.view);
    eye.view->setRenderTarget(nullptr);
    show_screens(state, eye.target, true);
    if (eye.target->getLevels() > 1) eye.target->generateMipmaps(*state->engine);
}

// Draws each view, shows the frame, and waits until the GPU can take the next one. With no view in the window, the
// window is black.
EXPORT void mg_filament_present(State* state) {
    bool has_window = false;
    for (size_t i = 0; i < state->seen; i++) has_window = has_window || !state->eyes[i].target;
    // With no layer the view has nothing, not even the sky. It still clears the old picture.
    if (!has_window) add_eye(state, nullptr);

    // False if the GPU is still behind after the longest wait, and then the next frame shows what changed.
    if (state->renderer->beginFrame(state->swap_chain)) {
        for (size_t i = 0; i < state->seen; i++) render(state, state->eyes[i]);
        state->renderer->endFrame();
    }
    wait_for_gpu(state);
    write_lines(state);
}
