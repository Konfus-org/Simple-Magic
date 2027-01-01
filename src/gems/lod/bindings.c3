<* The functions of meshoptimizer that the gem calls. *>
module meshopt_c;

const uint PRUNE = 1 << 3; // Takes away a loose piece that is too small to see.
const uint PERMISSIVE = 1 << 5; // Also joins two vertices at one place that have a different normal or uv.

<* Gives the number of the indices that it wrote to `result`. *>
extern fn usz simplify(
    uint* result,
    uint* indices,
    usz index_count,
    float* positions,
    usz vertex_count,
    usz position_stride,
    float* attributes,
    usz attribute_stride,
    float* weights,
    usz attribute_count,
    char* stays,
    usz target_count,
    float target_error,
    uint options,
    float* error
) @cname("meshopt_simplifyWithAttributes");
