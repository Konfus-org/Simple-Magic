// The part of Assimp that the gem uses, as functions with no struct of Assimp in them. The structs are large, and a
// copy of them in C3 would go wrong with each new version.
#include <assimp/cfileio.h>
#include <assimp/cimport.h>
#include <assimp/config.h>
#include <assimp/postprocess.h>
#include <assimp/scene.h>
#include <stdlib.h>
#include <string.h>

#if defined(_WIN32)
#define EXPORT __declspec(dllexport)
#else
#define EXPORT __attribute__((visibility("default")))
#endif

// The functions that read the files of a scene. A scene can have more than one, such as a `.gltf` and its `.bin`.
typedef struct Reader {
    void* context;
    // Gives null if there is no such file.
    char* (*open)(void* context, const char* path, size_t* size);
    void (*close)(void* context, char* data, size_t size);
} Reader;

typedef struct OpenFile {
    struct aiFile file; // The first field, so that a pointer to it is a pointer to the OpenFile.
    char* data;
    size_t size;
    size_t at;
} OpenFile;

static size_t read_file(struct aiFile* file, char* to, size_t size, size_t count) {
    OpenFile* open = (OpenFile*)file;
    if (!size) return 0;
    size_t left = (open->size - open->at) / size;
    if (count > left) count = left;
    memcpy(to, open->data + open->at, size * count);
    open->at += size * count;
    return count;
}

static size_t write_file(struct aiFile* file, const char* from, size_t size, size_t count) {
    (void)file, (void)from, (void)size, (void)count;
    return 0;
}

static size_t tell_file(struct aiFile* file) { return ((OpenFile*)file)->at; }

static size_t size_file(struct aiFile* file) { return ((OpenFile*)file)->size; }

static void flush_file(struct aiFile* file) { (void)file; }

static aiReturn seek_file(struct aiFile* file, size_t offset, enum aiOrigin origin) {
    OpenFile* open = (OpenFile*)file;
    // An offset below zero comes as a very large number, and the sum then wraps to the correct place.
    size_t base = origin == aiOrigin_SET ? 0 : origin == aiOrigin_CUR ? open->at : open->size;
    size_t at = base + offset;
    if (at > open->size) return aiReturn_FAILURE;
    open->at = at;
    return aiReturn_SUCCESS;
}

static struct aiFile* open_file(struct aiFileIO* io, const char* path, const char* mode) {
    Reader* reader = (Reader*)io->UserData;
    if (strpbrk(mode, "wa+")) return NULL;
    size_t size = 0;
    char* data = reader->open(reader->context, path, &size);
    if (!data) return NULL;
    OpenFile* open = calloc(1, sizeof(OpenFile));
    if (!open) {
        reader->close(reader->context, data, size);
        return NULL;
    }
    open->file.ReadProc = read_file;
    open->file.WriteProc = write_file;
    open->file.TellProc = tell_file;
    open->file.FileSizeProc = size_file;
    open->file.SeekProc = seek_file;
    open->file.FlushProc = flush_file;
    open->data = data;
    open->size = size;
    return &open->file;
}

static void close_file(struct aiFileIO* io, struct aiFile* file) {
    Reader* reader = (Reader*)io->UserData;
    OpenFile* open = (OpenFile*)file;
    if (!open) return;
    reader->close(reader->context, open->data, open->size);
    free(open);
}

// Gives null if the file is not a model. `mg_assimp_error` then says why.
EXPORT const struct aiScene* mg_assimp_open_scene(const char* path, Reader reader) {
    struct aiFileIO io = {.OpenProc = open_file, .CloseProc = close_file, .UserData = (char*)&reader};
    struct aiPropertyStore* options = aiCreatePropertyStore();
    if (!options) return NULL;
    aiSetImportPropertyInteger(options, AI_CONFIG_PP_SBP_REMOVE, aiPrimitiveType_POINT | aiPrimitiveType_LINE);
    // Some of these need the ones before them, but Assimp sets the order.
    unsigned int steps = aiProcess_Triangulate | aiProcess_SortByPType | aiProcess_GenSmoothNormals |
                         aiProcess_JoinIdenticalVertices | aiProcess_PreTransformVertices | aiProcess_FlipUVs |
                         // FBX files have centimetres, and the scale to metres in the file.
                         aiProcess_GlobalScale;
    const struct aiScene* scene = aiImportFileExWithProperties(path, steps, &io, options);
    aiReleasePropertyStore(options);
    return scene;
}

EXPORT void mg_assimp_close_scene(const struct aiScene* scene) { aiReleaseImport(scene); }

EXPORT const char* mg_assimp_error(void) { return aiGetErrorString(); }

EXPORT unsigned int mg_assimp_count_meshes(const struct aiScene* scene) { return scene->mNumMeshes; }

EXPORT void mg_assimp_measure_mesh(const struct aiScene* scene, unsigned int index, unsigned int* vertices,
                                   unsigned int* triangles, unsigned int* material) {
    const struct aiMesh* mesh = scene->mMeshes[index];
    *vertices = mesh->mNumVertices;
    *triangles = 0;
    for (unsigned int i = 0; i < mesh->mNumFaces; i++) *triangles += mesh->mFaces[i].mNumIndices == 3;
    *material = mesh->mMaterialIndex;
}

// Fills in 8 numbers for each vertex (position, normal, uv) and 3 for each triangle, which are the sizes that
// `mg_assimp_measure_mesh` gives.
EXPORT void mg_assimp_copy_mesh(const struct aiScene* scene, unsigned int index, float* vertices,
                                unsigned int* indices) {
    const struct aiMesh* mesh = scene->mMeshes[index];
    for (unsigned int i = 0; i < mesh->mNumVertices; i++, vertices += 8) {
        struct aiVector3D none = {0, 0, 0};
        struct aiVector3D position = mesh->mVertices[i];
        struct aiVector3D normal = mesh->mNormals ? mesh->mNormals[i] : none;
        struct aiVector3D uv = mesh->mTextureCoords[0] ? mesh->mTextureCoords[0][i] : none;
        float all[8] = {position.x, position.y, position.z, normal.x, normal.y, normal.z, uv.x, uv.y};
        memcpy(vertices, all, sizeof(all));
    }
    for (unsigned int i = 0; i < mesh->mNumFaces; i++) {
        if (mesh->mFaces[i].mNumIndices != 3) continue;
        memcpy(indices, mesh->mFaces[i].mIndices, 3 * sizeof(unsigned int));
        indices += 3;
    }
}
