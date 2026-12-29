<* The realm asset: a level, which says where its domains are and what is in all of it. *>
module magic::assets;
import std::math, magic;

// --- Constants and faults ---

<* The size of a domain is not more than 0, the stream distance is less than 0, or a domain is in two cells. *>
excuse BAD_REALM;

// --- Types ---

<*
 A level. It names its domains and loads none, so that the world can load the ones near the camera.
 A `.realm` file has its fields in JSON, with each global as an entity of a `Domain`:

     {
         "domain_size": 50,
         "stream_distance": 100,
         "domains": [{ "domain": 7, "cell": [0, 0, 0] }, { "domain": 8, "cell": [1, 0, 0] }],
         "globals": [{ "Transform": { "rotation": [50, 40, 0] }, "Light": { "kind": "SUN" }, "tags": ["day"] }]
     }
*>
struct Realm
{
    assets::DomainPlace[] domains; // Owned.
    assets::Json[] globals; // The entities that are there as long as the realm. Owned.
    float domain_size; // The length of each side of a domain, in metres.
    float stream_distance; // How near the camera comes to a domain before it loads, in metres. 0 loads each domain.
}

<* Where a domain is in its realm. *>
struct DomainPlace
{
    assets::Handle{assets::Domain} domain @Lazy;
    int[<3>] cell; // The corner of the domain is at `cell` times the size of a domain.
}

// --- Public API ---

<* Makes the loader of `.realm` files, which each app has. *>
fn assets::Loader realm_loader()
{
    return json_loader{Realm}();
}

<*
 Makes sure that a world can show the realm.

 @param [&in] self
 @return? BAD_REALM
*>
fn void? Realm.try_check(&self)
{
    if (self.domain_size <= 0 || self.stream_distance < 0) return BAD_REALM~;
    foreach (i, place : self.domains)
    {
        // The world loads and unloads a domain by its id, so it can be in one place only.
        foreach (other : self.domains[:i]) if (other.domain.id == place.domain.id) return BAD_REALM~;
    }
}

<*
 Gives the corner of a cell with the lowest numbers, in metres.

 @param [&in] self
*>
fn maths::Vector3 Realm.corner_of(&self, int[<3>] cell) => (maths::Vector3)cell * self.domain_size;

<*
 Gives the distance from `point` to the nearest place of a cell, or 0 for a point in the cell.

 @param [&in] self
*>
fn float Realm.distance_to(&self, int[<3>] cell, maths::Vector3 point)
{
    maths::Vector3 low = self.corner_of(cell);
    maths::Vector3 gap;
    foreach (i, side : low)
    {
        gap[i] = math::max(side - point[i], point[i] - side - self.domain_size, 0.0f);
    }
    return gap.length();
}
