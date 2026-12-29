<* The vectors of a game. They are the vectors of C3, so `+`, `*`, `.x` and `.length()` work on them. *>
module magic::maths;

// --- Types ---

<* A place or a size on a plane, such as the mouse in a window. *>
alias Vector2 = float[<2>];

<* A place, a direction or a size in the world: +X right, +Y up, +Z forward. *>
alias Vector3 = float[<3>];

<* Four numbers, such as a colour with its alpha. *>
alias Vector4 = float[<4>];
