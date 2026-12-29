# Builds Assimp and the wrapper of the gem into one library. deps.sh runs this file.
cmake_minimum_required(VERSION 3.22)
project(assimp_c C CXX)

# Only the formats that the gem registers: each other one makes the build longer and the library larger.
set(ASSIMP_BUILD_ALL_IMPORTERS_BY_DEFAULT OFF CACHE BOOL "" FORCE)
set(ASSIMP_BUILD_GLTF_IMPORTER ON CACHE BOOL "" FORCE)
set(ASSIMP_BUILD_FBX_IMPORTER ON CACHE BOOL "" FORCE)
set(ASSIMP_BUILD_OBJ_IMPORTER ON CACHE BOOL "" FORCE)
set(ASSIMP_NO_EXPORT ON CACHE BOOL "" FORCE)
set(ASSIMP_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(ASSIMP_INSTALL OFF CACHE BOOL "" FORCE)
set(ASSIMP_WARNINGS_AS_ERRORS OFF CACHE BOOL "" FORCE)
set(ASSIMP_IGNORE_GIT_HASH ON CACHE BOOL "" FORCE)
# The zlib in Assimp does not compile with the clang of Xcode 16.3 and later, and macOS has its own.
if(APPLE)
    set(ASSIMP_BUILD_ZLIB OFF CACHE BOOL "" FORCE)
else()
    set(ASSIMP_BUILD_ZLIB ON CACHE BOOL "" FORCE)
endif()
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
# The C runtime goes into the library, so that the app needs no debug runtime of Visual Studio.
set(USE_STATIC_CRT ON CACHE BOOL "" FORCE)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_C_VISIBILITY_PRESET hidden)
set(CMAKE_CXX_VISIBILITY_PRESET hidden)

# ASSIMP_DIR is the folder of the source of Assimp.
add_subdirectory(${ASSIMP_DIR} assimp EXCLUDE_FROM_ALL)

# Not `assimp`: Windows then takes the library of the gem for this one, because the two have one name.
add_library(assimp_c SHARED wrapper.c)
target_link_libraries(assimp_c PRIVATE assimp)
set_target_properties(assimp_c PROPERTIES
    C_STANDARD 99
    LINKER_LANGUAGE CXX
    MSVC_RUNTIME_LIBRARY MultiThreaded
)
