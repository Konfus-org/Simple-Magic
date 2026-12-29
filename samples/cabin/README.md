# Cabin

A cabin in the mountains: 30 km of terrain, 56,359 trees, a day that goes by in 24 minutes, and a camera that flies.

Git LFS holds the models and the pictures (61 MB). Run `git lfs install` before you clone, or `git lfs pull` after it.

## Sources

The sample is a port of the mountain cabin of the C# version of Magic. All of the assets come from there:

| Files | From the C# sample |
| --- | --- |
| `Models`, `Textures`, `Trees/*.fbx`, `Trees/*.png` | The same files |
| `Terrain` | `Terrain.fbx`, in 256 sections of 2,048 m |
| `Trees/*.domain`, `cabin.domain` | The chunks and the prefabs |
| `Materials` | The materials. The light of the fire and the lamps is stronger, because the renderer has one brightness |

The C# engine turns a model file around another axis, so each model here has half a turn more.

## The trees

A tree has 77,000 to 129,000 triangles, and the renderer has no simpler model for one that is far away. So the trees
load only at 80 m from the camera. To see more of them, change `distance` in `start.domain`.
