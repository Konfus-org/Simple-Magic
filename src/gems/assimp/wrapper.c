// The part of Assimp that the gem uses, as functions with no struct of Assimp in them. The structs are large, and a
// copy of them in C3 would go wrong with each new version.
#include <assimp/cfileio.h>
#include <assimp/cimport.h>
#include <assimp/config.h>
#include <assimp/postprocess.h>
#include <assimp/scene.h>
#include <math.h>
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
    struct OpenFile* next;
} OpenFile;

// The files of one import. Assimp leaves a file open if the file is shorter than the scene says.
typedef struct Files {
    Reader reader;
    OpenFile* first;
} Files;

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
    Files* files = (Files*)io->UserData;
    Reader* reader = &files->reader;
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
    open->next = files->first;
    files->first = open;
    return &open->file;
}

static void close_file(struct aiFileIO* io, struct aiFile* file) {
    Files* files = (Files*)io->UserData;
    OpenFile* open = (OpenFile*)file;
    if (!open) return;
    OpenFile** link = &files->first;
    while (*link != open) link = &(*link)->next;
    *link = open->next;
    files->reader.close(files->reader.context, open->data, open->size);
    free(open);
}

// Gives null if the file is not a model. `mg_assimp_error` then says why.
EXPORT const struct aiScene* mg_assimp_open_scene(const char* path, Reader reader) {
    Files files = {.reader = reader};
    struct aiFileIO io = {.OpenProc = open_file, .CloseProc = close_file, .UserData = (char*)&files};
    struct aiPropertyStore* options = aiCreatePropertyStore();
    if (!options) return NULL;
    aiSetImportPropertyInteger(options, AI_CONFIG_PP_SBP_REMOVE, aiPrimitiveType_POINT | aiPrimitiveType_LINE);
    // Some of these need the ones before them, but Assimp sets the order.
    unsigned int steps = aiProcess_Triangulate | aiProcess_SortByPType | aiProcess_GenSmoothNormals |
                         aiProcess_JoinIdenticalVertices | aiProcess_FlipUVs |
                         // FBX files have centimetres, and the scale to metres in the file.
                         aiProcess_GlobalScale;
    const struct aiScene* scene = aiImportFileExWithProperties(path, steps, &io, options);
    while (files.first) close_file(&io, &files.first->file);
    aiReleasePropertyStore(options);
    return scene;
}

EXPORT void mg_assimp_close_scene(const struct aiScene* scene) { aiReleaseImport(scene); }

EXPORT const char* mg_assimp_error(void) { return aiGetErrorString(); }

// What one material covers: each mesh of the scene that has it, at each node that shows the mesh.
typedef struct Part {
    unsigned int material;
    float* vertices; // Null to count only.
    unsigned int* indices;
    size_t vertex_count;
    size_t index_count;
} Part;

static struct aiVector3D normalize(struct aiVector3D v) {
    float length = sqrtf(v.x * v.x + v.y * v.y + v.z * v.z);
    if (length > 0) v.x /= length, v.y /= length, v.z /= length;
    return v;
}

// Copies the mesh to the place that `m` gives it. Not with aiProcess_PreTransformVertices, which leaves the triangles
// of a mirrored node inside out.
static void copy_mesh(const struct aiMesh* mesh, const struct aiMatrix4x4* m, Part* part) {
    // The cofactors of the matrix turn a normal as the matrix turns a surface, also with a scale that is not even.
    float c[3][3] = {
        {m->b2 * m->c3 - m->b3 * m->c2, m->b3 * m->c1 - m->b1 * m->c3, m->b1 * m->c2 - m->b2 * m->c1},
        {m->a3 * m->c2 - m->a2 * m->c3, m->a1 * m->c3 - m->a3 * m->c1, m->a2 * m->c1 - m->a1 * m->c2},
        {m->a2 * m->b3 - m->a3 * m->b2, m->a3 * m->b1 - m->a1 * m->b3, m->a1 * m->b2 - m->a2 * m->b1},
    };
    int is_mirrored = m->a1 * c[0][0] + m->a2 * c[0][1] + m->a3 * c[0][2] < 0;
    float side = is_mirrored ? -1.0f : 1.0f;

    float* to = part->vertices + part->vertex_count * 8;
    for (unsigned int i = 0; i < mesh->mNumVertices; i++, to += 8) {
        struct aiVector3D none = {0, 0, 0};
        struct aiVector3D p = mesh->mVertices[i];
        struct aiVector3D n = mesh->mNormals ? mesh->mNormals[i] : none;
        struct aiVector3D uv = mesh->mTextureCoords[0] ? mesh->mTextureCoords[0][i] : none;
        struct aiVector3D normal = {
            side * (c[0][0] * n.x + c[0][1] * n.y + c[0][2] * n.z),
            side * (c[1][0] * n.x + c[1][1] * n.y + c[1][2] * n.z),
            side * (c[2][0] * n.x + c[2][1] * n.y + c[2][2] * n.z),
        };
        normal = normalize(normal);
        float all[8] = {
            m->a1 * p.x + m->a2 * p.y + m->a3 * p.z + m->a4,
            m->b1 * p.x + m->b2 * p.y + m->b3 * p.z + m->b4,
            m->c1 * p.x + m->c2 * p.y + m->c3 * p.z + m->c4,
            normal.x,
            normal.y,
            normal.z,
            uv.x,
            uv.y,
        };
        memcpy(to, all, sizeof(all));
    }

    unsigned int first = (unsigned int)part->vertex_count;
    unsigned int* index = part->indices + part->index_count;
    for (unsigned int i = 0; i < mesh->mNumFaces; i++) {
        if (mesh->mFaces[i].mNumIndices != 3) continue;
        const unsigned int* corners = mesh->mFaces[i].mIndices;
        *index++ = first + corners[0];
        *index++ = first + corners[is_mirrored ? 2 : 1];
        *index++ = first + corners[is_mirrored ? 1 : 2];
    }
}

static void add_node(const struct aiScene* scene, const struct aiNode* node, struct aiMatrix4x4 at, Part* part) {
    aiMultiplyMatrix4(&at, &node->mTransformation);
    for (unsigned int i = 0; i < node->mNumMeshes; i++) {
        const struct aiMesh* mesh = scene->mMeshes[node->mMeshes[i]];
        if (mesh->mMaterialIndex != part->material) continue;
        if (part->vertices) copy_mesh(mesh, &at, part);
        part->vertex_count += mesh->mNumVertices;
        for (unsigned int face = 0; face < mesh->mNumFaces; face++) {
            if (mesh->mFaces[face].mNumIndices == 3) part->index_count += 3;
        }
    }
    for (unsigned int i = 0; i < node->mNumChildren; i++) add_node(scene, node->mChildren[i], at, part);
}

static void add_scene(const struct aiScene* scene, Part* part) {
    struct aiMatrix4x4 at;
    aiIdentityMatrix4(&at);
    add_node(scene, scene->mRootNode, at, part);
}

EXPORT unsigned int mg_assimp_count_materials(const struct aiScene* scene) { return scene->mNumMaterials; }

// Gives the size of what one material covers. Each size is 0 for a material that the scene does not use.
EXPORT void mg_assimp_measure(const struct aiScene* scene, unsigned int material, size_t* vertices, size_t* indices) {
    Part part = {.material = material};
    add_scene(scene, &part);
    *vertices = part.vertex_count;
    *indices = part.index_count;
}

// Fills in 8 numbers for each vertex: position, normal and uv. The sizes are those of `mg_assimp_measure`.
EXPORT void mg_assimp_copy(const struct aiScene* scene, unsigned int material, float* vertices,
                           unsigned int* indices) {
    Part part = {.material = material, .vertices = vertices, .indices = indices};
    add_scene(scene, &part);
}
