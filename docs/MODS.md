# Mods

This is an idea for later. Nothing of it is built, and each part needs its own plan.

**Goal:** a player can change a game that uses Magic, and share the change, with no source code of the game.

## What helps today

- **Assets are files.** A domain and a material are JSON in a release too, so a text editor can change them.
- **An asset has an id.** Other assets use the id and not the path, so a different file can take its place.
- **A gem is a plugin.** It can add components, serializers and commands, and replace an `Api` of the engine.

## What is missing

| Part | Idea | Why |
| --- | --- | --- |
| A folder `Mods` | One folder for each mod. An asset with the id of an asset of the game replaces it, and a new id adds one. | The files of the game stay as they are, so a mod is easy to remove and an update of the game does not delete it. |
| An order of the mods | The player sets which mod wins when two replace the same asset. The log names both. | Two mods that do not know each other must still work, or say why not. |
| Ids for mods | A range or a name for each mod. | Two mods can pick the same new id. |
| A mod kit | The game in the optimized configuration, with the gems that bake. | A release cannot bake, so it cannot use a new `.fbx` or `.glsl`. |
| A stable gem ABI | A promise of how long an `ABI_VERSION` lives. | After a change of the ABI, each gem of a mod must be built again. |
| Scripts in a sandbox | A small language that reaches only what the engine gives it. | A gem is native code with full access to the computer of the player. |

Start with the folder `Mods`. It is useful without the other parts.

## JSON or bytes in a release

A baked file is bytes, and JSON is what a person writes. For mods, the difference is this:

- **JSON** still loads after an update of the game adds a field. The new field gets its default.
- **Bytes** have the number of the layout of the struct. After each change of a field, the file must bake again, which a
  release cannot do. Old bytes of a mod thus stop to load after such an update.

So a mod must be able to ship JSON, also if the game ships bytes. The serializers of the engine read both.

Times of the cabin sample in January 2027, on one Windows PC with the files in the cache of the disk:

| Files | Time |
| --- | --- |
| 152 models | 2.7 s as JSON, 18 ms as bytes |
| 394 domains, 10.5 MB of JSON | About 2 ms for each, 10 ms for the slowest |
| 39 materials | Less than 1 ms for all |
| 1,384 `.meta` files | About 0.3 s at each start, almost all of it to open them |

Models are bytes already. The domains, the materials and the `.meta` files stay JSON until one of these is a real problem:

- A domain that loads makes a frame late.
- The start of a game takes too long. One `.index` file in place of the `.meta` files corrects that.
