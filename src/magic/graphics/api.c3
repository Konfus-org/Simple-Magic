<* What a render backend can do: a table of function pointers a graphics gem implements. *>
module magic::graphics;
import magic;

enum Backend : char
{
	NONE,
	OPENGL,
	VULKAN,
	D3D11,
	D3D12,
	METAL,
}

<* @param [&in] platform *>
alias InitFn = fn bool(Backend backend, platform::State* platform);

alias ShutdownFn = fn void();

<* @param [&in] platform *>
alias BeginFrameFn = fn bool(platform::State* platform);

alias DrawFrameFn = fn void(Millis dt);

alias EndFrameFn = fn void();

struct Api
{
	InitFn init;
	ShutdownFn shutdown;
	BeginFrameFn begin_frame;
	DrawFrameFn draw_frame;
	EndFrameFn end_frame;
}

const Api DEFAULTS = {
	.init = fn (backend, platform) => false,
	.shutdown = fn () {},
	.begin_frame = fn (platform) => false,
	.draw_frame = fn (dt) {},
	.end_frame = fn () {},
};
