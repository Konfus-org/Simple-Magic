<* The dynamic libraries of an app, and the functions that a platform gem can replace. *>
module magic::platform;
import std::os, magic;

<* The file extension of a dynamic library on this OS. *>
const String LIBRARY_EXT = env::WIN32 ? ".dll" : env::DARWIN ? ".dylib" : ".so";

// The entries use the C3 standard library, so the engine can load gems with no platform gem.
const platform::LibrariesApi LIBRARIES_DEFAULTS = {
    .open = &std_open_library,
    .close = &std_close_library,
    .find_symbol = &std_find_symbol,
};

<*
 @param [&inout] libraries
 @return "the opened library; null if it did not open"
*>
alias OpenLibraryFn = fn void* (platform::Libraries* libraries, String path);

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
alias FindSymbolFn = fn void* (platform::Libraries* libraries, void* library, ZString name);

<* The functions of the dynamic libraries. *>
struct LibrariesApi
{
    platform::OpenLibraryFn open;
    platform::CloseLibraryFn close;
    platform::FindSymbolFn find_symbol;
}

<* The dynamic libraries that the app opens, such as its gems. *>
struct Libraries
{
    platform::LibrariesApi api;
    debug::Log* log; // The implementation logs here. Not owned.
    void* backend; // The data of the implementation.
}

<*
 @param [&inout] self
 @return "the opened library; null if it did not open"
*>
fn void* Libraries.open(&self, String path) => self.api.open(self, path);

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

module magic::platform @private;
import std::os, magic;

<* @param [&in] libraries *>
fn void* std_open_library(platform::Libraries* libraries, String path) => @pool()
{
    DylibHandle? library = os::dlopen_try(path.zstr_tcopy(), { .resolve_now = true });
    if (catch err = library)
    {
        if (libraries.log) libraries.log.error("'%s' did not open: %s", path, err);
        return null;
    }
    return (void*)library;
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
