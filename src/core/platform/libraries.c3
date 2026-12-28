<* The dynamic libraries of an app, and the functions that a platform gem can replace. *>
module magic::platform;
import std::os, magic;

// --- Constants and faults ---

<* The file extension of a dynamic library on this OS. *>
const String LIBRARY_EXT = env::WIN32 ? ".dll" : env::DARWIN ? ".dylib" : ".so";

// The entries use the C3 standard library, so the engine can load gems with no platform gem.
const platform::LibrariesApi LIBRARIES_DEFAULTS = {
    .try_open = &std_try_open_library,
    .close = &std_close_library,
    .find_symbol = &std_find_symbol,
};

<* The file is not there, or it is not a library that this OS can open. *>
excuse LIBRARY_NOT_OPENED;

// --- Types ---

<* The functions of the dynamic libraries. *>
struct LibrariesApi
{
    platform::OpenLibraryFn try_open;
    platform::CloseLibraryFn close;
    platform::FindSymbolFn find_symbol;
}

<* The dynamic libraries that the app opens, such as its gems. *>
struct Libraries
{
    platform::LibrariesApi api;
    void* backend; // The data of the implementation.
}

<*
 @param [&inout] libraries
 @return? platform::LIBRARY_NOT_OPENED
*>
alias OpenLibraryFn = fn void*?(platform::Libraries* libraries, String path);

<*
 @param [&inout] libraries
 @param [&in] library
*>
alias CloseLibraryFn = fn void(platform::Libraries* libraries, void* library);

<*
 @param [&inout] libraries
 @param [&in] library
 @return "where `name` is in the library; null if the library exports no such name"
*>
alias FindSymbolFn = fn void*(platform::Libraries* libraries, void* library, ZString name);

// --- Public API ---

<*
 @param [&inout] self
 @return? platform::LIBRARY_NOT_OPENED
*>
fn void*? Libraries.try_open(&self, String path) => self.api.try_open(self, path);

<*
 @param [&inout] self
 @param [&in] library
*>
fn void Libraries.close(&self, void* library) => self.api.close(self, library);

<*
 @param [&inout] self
 @param [&in] library
 @return "where `name` is in the library; null if the library exports no such name"
*>
fn void* Libraries.find_symbol(&self, void* library, ZString name) => self.api.find_symbol(self, library, name);

// --- Private API ---

module magic::platform @private;
import std::os, magic;

<*
 @param [&in] libraries
 @return? platform::LIBRARY_NOT_OPENED
*>
fn void*? std_try_open_library(platform::Libraries* libraries, String path) => @pool()
{
    return (void*)os::dlopen_try(path.zstr_tcopy(), { .resolve_now = true }) ?? platform::LIBRARY_NOT_OPENED~;
}

<*
 @param [&in] libraries
 @param [&in] library
*>
fn void std_close_library(platform::Libraries* libraries, void* library) => ((DylibHandle)library).close();

<*
 @param [&in] libraries
 @param [&in] library
*>
fn void* std_find_symbol(
    platform::Libraries* libraries,
    void* library,
    ZString name
) => os::dlsym_try((DylibHandle)library, name) ?? null;
