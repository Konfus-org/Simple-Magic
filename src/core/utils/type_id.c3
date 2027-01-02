<* A number for each type, so that the code compares types and not their names. *>
module magic::utils;

// --- Constants and faults ---

<* The id of no type. *>
const TypeId NO_TYPE = 0;

// --- Types ---

<*
 Says which type a thing is of. It is the same in the engine and in each gem. The `typeid` of C3 is a different one in
 each library.
*>
typedef TypeId @constinit = ulong;

// --- Public API ---

<*
 Gives the id of a type that has its own name, such as a struct:

     if (event.type == utils::type_id(events::WindowResize)) ...

 It comes from the name of the type and its module, so a type that gets a new name gets a new id.
*>
macro TypeId type_id($Type) @const => (TypeId)hash_name($Type::cname);

// --- Private API ---

module magic::utils @private;

<* The same hash as `std::hash::fnv64a`, which cannot run in the compiler. *>
macro ulong hash_name(String $name) @const
{
    ulong $hash = 0xcbf29ce484222325;
    $foreach $letter : $name: $hash = ($hash ^ (ulong)$letter) * 0x100000001b3; $endforeach
    return $hash;
}
