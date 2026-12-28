# Builds flecs and the wrapper of the gem into one library. deps.sh runs this file.
cmake_minimum_required(VERSION 3.15)
project(flecs C)

# FLECS_DIR is the folder that has flecs.c and flecs.h.
add_library(flecs SHARED ${FLECS_DIR}/flecs.c wrapper.c)
target_include_directories(flecs PRIVATE ${FLECS_DIR})
# Only the entities and the queries: the gem uses no other part of flecs.
target_compile_definitions(flecs PRIVATE FLECS_CUSTOM_BUILD FLECS_OS_API_IMPL)
set_target_properties(flecs PROPERTIES
    C_STANDARD 99
    C_VISIBILITY_PRESET hidden
    # The C runtime goes into the library, so that the app needs no debug runtime of Visual Studio.
    MSVC_RUNTIME_LIBRARY MultiThreaded
)
if(WIN32)
    target_link_libraries(flecs PRIVATE ws2_32 dbghelp)
else()
    find_package(Threads REQUIRED)
    target_link_libraries(flecs PRIVATE Threads::Threads m)
endif()
