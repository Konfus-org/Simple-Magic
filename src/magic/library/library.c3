<*
 Which loaded library (a gem, or the executable itself) an address lies in.

 The gem loader uses this before it unmaps a gem: any callback still
 registered with the engine whose code lies in that gem's library would be a
 call into unmapped memory, so it is dropped first.
*>
module magic::library;
import std::os;

<* The base address of the library holding `address`, or null if no library holds it. *>
fn void* base_of(void* address)
{
	if (!address) return null;
	$switch:
		$case env::LINUX:
			Linux_Dl_info info;
			if (!linux::dladdr(address, &info)) return null;
			return info.dli_fbase;
		$case env::DARWIN:
			Darwin_Dl_info info;
			if (!darwin::dladdr(address, &info)) return null;
			return info.dli_fbase;
		$case env::WIN32:
			const Win32_DWORD FROM_ADDRESS = 0x4;
			const Win32_DWORD UNCHANGED_REFCOUNT = 0x2;
			Win32_HMODULE handle;
			if (!win32::getModuleHandleExW(FROM_ADDRESS | UNCHANGED_REFCOUNT, (Win32_LPCWSTR)address, &handle)) return null;
			return (void*)handle;
		$default:
			return null;
	$endswitch
}

<* True if `address` lies in the library based at `base`. A null base holds nothing. *>
fn bool holds(void* base, void* address) => base && base_of(address) == base;

<* For `List.remove_using_test`: whether the library based at the context (a `void**`) holds `code`. *>
fn bool holds_code(void* code, any context) => holds(*(void**)context.ptr, code);
