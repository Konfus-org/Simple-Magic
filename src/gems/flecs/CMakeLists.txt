# Builds flecs and the wrapper of the gem into one library. deps.sh runs this file.
cmake_minimum_required(VERSION 3.15)
project(flecs_c C)

# Not `flecs`: Windows then takes the library of the gem for this one, because the two have one name.
# FLECS_DIR is the folder that has flecs.c and flecs.h.
add_library(flecs_c SHARED ${FLECS_DIR}/flecs.c wrapper.c)
target_include_directories(flecs_c PRIVATE ${FLECS_DIR})
# Only the entities and the queries: the gem uses no other part of flecs.
target_compile_definitions(flecs_c PRIVATE FLECS_CUSTOM_BUILD FLECS_OS_API_IMPL)
set_target_properties(flecs_c PROPERTIES
    C_STANDARD 99
    C_VISIBILITY_PRESET hidden
    # The C runtime goes into the library, so that the app needs no debug runtime of Visual Studio.
    MSVC_RUNTIME_LIBRARY MultiThreaded
)
if(WIN32)
    target_link_libraries(flecs_c PRIVATE ws2_32 dbghelp)
else()
    find_package(Threads REQUIRED)
    target_link_libraries(flecs_c PRIVATE Threads::Threads m)
endif()
