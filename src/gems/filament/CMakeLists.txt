# Builds the wrapper of the gem, with Filament in it, into one library. deps.sh runs this file.
cmake_minimum_required(VERSION 3.22)
project(filament_c CXX)

# FILAMENT_DIR is the folder of the package, FILAMENT_LIBS are its libraries in that folder, and
# MATERIAL_DIR has the materials that deps.sh compiled. HAS_COMPILER puts the shader compiler in.
# Not `filament`: Windows then takes the library of the gem for this one, because the two have one name.
list(TRANSFORM FILAMENT_LIBS PREPEND ${FILAMENT_DIR}/)
add_library(filament_c SHARED wrapper.cpp)
target_include_directories(filament_c PRIVATE ${FILAMENT_DIR}/include ${MATERIAL_DIR})
set_target_properties(filament_c PROPERTIES
    CXX_STANDARD 20
    CXX_STANDARD_REQUIRED ON
    CXX_VISIBILITY_PRESET hidden
    # The C runtime goes into the library, so that the app needs no debug runtime of Visual Studio.
    MSVC_RUNTIME_LIBRARY MultiThreaded
)
if(HAS_COMPILER)
    target_sources(filament_c PRIVATE compiler.cpp)
    target_compile_definitions(filament_c PRIVATE HAS_COMPILER)
endif()
target_link_libraries(filament_c PRIVATE ${FILAMENT_LIBS})

if(WIN32)
    target_compile_options(filament_c PRIVATE /EHsc)
    target_link_libraries(filament_c PRIVATE opengl32 gdi32 user32 shlwapi dbghelp)
elseif(APPLE)
    enable_language(OBJCXX)
    target_sources(filament_c PRIVATE layer.mm)
    set_source_files_properties(layer.mm PROPERTIES COMPILE_OPTIONS -fobjc-arc)
    target_link_libraries(filament_c PRIVATE
        "-framework Cocoa" "-framework QuartzCore" "-framework Metal" "-framework CoreVideo" "-framework OpenGL"
        "-framework IOSurface"
    )
else()
    # Filament has the C++ library of LLVM in its symbols. It goes into the library, because few machines have it.
    find_package(Threads REQUIRED)
    target_compile_options(filament_c PRIVATE -stdlib=libc++)
    # The assembly code of Filament does not say that it needs no executable stack, so the linker asks for one.
    # From glibc 2.41, a library that asks for it does not load.
    target_link_options(filament_c PRIVATE
        -stdlib=libc++ -static-libstdc++ -Wl,--exclude-libs,ALL -Wl,--no-undefined -Wl,-z,noexecstack
    )
    target_link_libraries(filament_c PRIVATE Threads::Threads ${CMAKE_DL_LIBS} m)
endif()
