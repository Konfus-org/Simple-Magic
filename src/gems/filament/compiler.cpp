// Compiles a material definition, for the option `--bake` and for an app that runs. The library for a
// release does not have this file, because the compiler is larger than the rest of Filament.
#include <filamat/MaterialBuilder.h>
#include <filamat/Package.h>
#include <filament-matp/Config.h>
#include <filament-matp/MaterialParser.h>
#include <filament/Engine.h>

#include <cstdint>
#include <cstring>
#include <memory>
#include <string>
#include <vector>

using filamat::MaterialBuilder;

namespace {

// The same settings as `matc_args` in deps.sh, or a shader of an app does not look like the ones in the library.
struct Settings : matp::Config {
    explicit Settings(MaterialBuilder::TargetApi api) {
        using Bit = filament::UserVariantFilterBit;
        mPlatform = Platform::DESKTOP;
        mTargetApi = api;
        mVariantFilter = (filament::UserVariantFilterMask)Bit::SKINNING | (filament::UserVariantFilterMask)Bit::VSM |
                         (filament::UserVariantFilterMask)Bit::SSR | (filament::UserVariantFilterMask)Bit::STE;
        mMaterialParameters["flipUV"] = "false";
    }

    Output* getOutput() const noexcept override { return nullptr; }
    Input* getInput() const noexcept override { return nullptr; }
    std::string toString() const noexcept override { return ""; }
    std::string toPIISafeString() const noexcept override { return ""; }
};

// For each graphics library, and not only for the one of the app: the cache of the app gives the shader to the next app
// and to a release, which can draw with a different one.
#if defined(__APPLE__)
constexpr auto APIS = MaterialBuilder::TargetApi::OPENGL | MaterialBuilder::TargetApi::VULKAN |
                      MaterialBuilder::TargetApi::METAL;
#else
constexpr auto APIS = MaterialBuilder::TargetApi::OPENGL | MaterialBuilder::TargetApi::VULKAN;
#endif

} // namespace

// Gives the code, which is empty if the material does not compile. `error` or the log of Filament then says why.
std::vector<uint8_t> compile_material(filament::Engine& engine, const char* text, size_t size, std::string& error) {
    std::unique_ptr<char[]> copy(new char[size + 1]);
    memcpy(copy.get(), text, size);
    copy[size] = 0;
    std::unique_ptr<const char[]> buffer(std::move(copy));
    ssize_t length = (ssize_t)size;

    std::vector<uint8_t> code;
    MaterialBuilder::init();
    {
        MaterialBuilder builder;
        matp::MaterialParser parser;
        utils::Status status = parser.parse(builder, Settings(APIS), length, buffer);
        if (status.isOk()) {
            filamat::Package package = builder.build(engine.getJobSystem());
            if (package.isValid()) code.assign(package.getData(), package.getEnd());
        } else {
            error = std::string(status.getMessage());
        }
    }
    MaterialBuilder::shutdown();
    return code;
}
