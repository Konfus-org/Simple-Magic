<* The realm asset: a level, which says where its domains are and how its sun shines. *>
module magic::assets;
import std::encoding::json, magic;

// --- Constants and faults ---

<* The value of each field of the sun that a `.realm` file leaves out: a bright day. *>
const assets::Sun DEFAULT_SUN = { .direction = { 0.4, -0.8, 0.45 }, .color = { 1, 1, 1 }, .intensity = 100000 };

<* The size of a domain is not more than 0, a domain is in two cells, or the sun has no direction. *>
excuse BAD_REALM;

// --- Types ---

<*
 A level. It names its domains and loads none, so that the game can load the ones near the player.
 A `.realm` file has its fields in JSON:

     {
         "domain_size": 50,
         "domains": [{ "domain": 7, "cell": [0, 0, 0] }, { "domain": 8, "cell": [1, 0, 0] }],
         "sun": { "direction": [0, -1, 0], "color": [1, 0.9, 0.8], "intensity": 80000 }
     }
*>
struct Realm
{
    assets::DomainPlace[] domains; // Owned.
    assets::Sun sun;
    float domain_size; // The length of each side of a domain, in metres.
}

<* Where a domain is in its realm. *>
struct DomainPlace
{
    assets::Handle{assets::Domain} domain;
    int[<3>] cell; // The corner of the domain is at `cell` times the size of a domain.
}

<* A light that comes from one direction in all the realm. *>
struct Sun
{
    maths::Vector3 direction; // Where the light goes, such as 0, -1, 0 at noon.
    maths::Vector3 color; // Red, green and blue, from 0 to 1, with linear light.
    float intensity; // In lux. 100000 is a bright day, and 0 is a realm with no sun.
}

// --- Public API ---

<* Makes the loader of `.realm` files, which each app has. *>
fn assets::Loader realm_loader()
{
    return loader{Realm}({ "realm" }, &try_load_realm, &free_realm);
}

// --- Private API ---

module magic::assets @private;
import std::encoding::json, magic;

<* What a `.realm` file has. A pointer is null for a part that the file leaves out. *>
struct RealmFile @private
{
    assets::PlaceFile[] domains; // Not owned.
    assets::SunFile* sun; // Not owned.
    float domain_size;
}

struct PlaceFile @private
{
    ulong domain;
    int[<3>] cell;
}

struct SunFile @private
{
    maths::Vector3* direction; // Not owned.
    maths::Vector3* color; // Not owned.
    float* intensity; // Not owned.
}

<*
 @param [&in] source
 @param [&inout] realm
*>
fn void? try_load_realm(assets::Source* source, assets::Realm* realm) => @pool()
{
    assets::RealmFile file = json::unmarshal(tmem, (String)source.data, assets::RealmFile)!;
    assets::Sun sun = DEFAULT_SUN;
    if (file.sun)
    {
        if (file.sun.direction) sun.direction = *file.sun.direction;
        if (file.sun.color) sun.color = *file.sun.color;
        if (file.sun.intensity) sun.intensity = *file.sun.intensity;
    }
    if (file.domain_size <= 0 || sun.direction == { 0, 0, 0 }) return BAD_REALM~;
    foreach (i, place : file.domains)
    {
        // The scene loads and unloads a domain by its id, so it can be in one place only.
        foreach (other : file.domains[:i]) if (other.domain == place.domain) return BAD_REALM~;
    }

    *realm = {
        .domains = alloc::new_array(source.registry.allocator, assets::DomainPlace, file.domains.len),
        .sun = sun,
        .domain_size = file.domain_size,
    };
    foreach (i, place : file.domains) realm.domains[i] = { .domain = { place.domain }, .cell = place.cell };
}

<*
 @param [&in] registry
 @param [&inout] realm
*>
fn void free_realm(assets::Registry* registry, assets::Realm* realm)
{
    alloc::free(registry.allocator, realm.domains);
}
