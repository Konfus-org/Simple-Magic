<* The realm asset: a level, which says where its domains are and how its sun shines. *>
module magic::assets;
import magic;

// --- Constants and faults ---

<* The value of each field of the sun that a `.realm` file leaves out: a bright day. *>
const assets::Sun DEFAULT_SUN = { .direction = { 0.4, -0.8, 0.45 }, .color = { 1, 1, 1 }, .intensity = 100000 };

<* The value of each field that a `.realm` file leaves out. *>
const assets::Realm DEFAULT_REALM = { .sun = DEFAULT_SUN };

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
    assets::Handle{assets::Domain} domain @Lazy;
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
    return json_loader{Realm}(&DEFAULT_REALM);
}

<*
 Makes sure that a world can show the realm.

 @param [&in] self
 @return? BAD_REALM
*>
fn void? Realm.try_check(&self)
{
    if (self.domain_size <= 0 || self.sun.direction == { 0, 0, 0 }) return BAD_REALM~;
    foreach (i, place : self.domains)
    {
        // The scene loads and unloads a domain by its id, so it can be in one place only.
        foreach (other : self.domains[:i]) if (other.domain.id == place.domain.id) return BAD_REALM~;
    }
}
