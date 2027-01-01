<* What a program gives an app before it opens. *>
module magic::app;
import magic;

// --- Constants and faults ---

const app::Dirs DEFAULT_DIRS @private = { .root = ".", .gem_folder = "Gems", .asset_folder = "Assets" };

const app::Platform DEFAULT_PLATFORM @private = {
    .window = platform::WINDOW_DEFAULTS,
    .input = platform::INPUT_DEFAULTS,
    .clock = platform::CLOCK_DEFAULTS,
    .files = platform::FILE_SYSTEM_DEFAULTS,
    .libraries = platform::LIBRARIES_DEFAULTS,
    .threads = platform::THREADS_DEFAULTS,
    .shader_compiler = graphics::COMPILER_DEFAULTS,
    .simplifier = assets::SIMPLIFIER_DEFAULTS,
    .renderer = graphics::DEFAULTS,
    .entities = ecs::DEFAULTS,
};

// --- Types ---

<* What the app needs before `on_init`. An empty field gets its default, and the command line wins over each field. *>
struct Config
{
    // The app does not own what a field points at. It must stay in memory until the app closes.
    app::Hooks hooks; // The program that the app runs.
    String name;
    app::Dirs dirs; // The defaults apply only when `root` is empty.
    Allocator backing; // Gives all the memory of the ledger. The heap if it is empty.
    app::Platform* platform; // Replaces each default of the engine, such as with a fake for a test.
    bool headless; // With no window and no renderer.
}

<* The functions that an app has before a gem replaces them, and the data that they use. *>
struct Platform
{
    platform::WindowApi window;
    platform::InputApi input;
    platform::ClockApi clock;
    platform::FileSystemApi files;
    platform::LibrariesApi libraries;
    platform::ThreadsApi threads;
    graphics::ShaderCompilerApi shader_compiler;
    assets::SimplifierApi simplifier;
    graphics::Api renderer;
    ecs::EntitiesApi entities;
    void* backend; // Each part gets it as its `backend`.
}
