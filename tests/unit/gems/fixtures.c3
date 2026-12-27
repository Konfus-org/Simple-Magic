<* What the gems tests share: `TestApi`, a table of function pointers to register and implement. *>
module magic::tests::gems;
import magic;

alias GreetFn = fn int();
alias CountFn = fn int(int);

struct TestApi
{
	GreetFn greet;
	CountFn count;
}

const String GREET = "magic::tests::gems::TestApi.greet";
const String COUNT = "magic::tests::gems::TestApi.count";

fn int default_greet() => 1;
fn int default_count(int x) => x;
fn int gem_greet() => 2;

fn TestApi defaults() => { &default_greet, &default_count };

macro @with_apis(; @body(Apis* registry))
{
	Apis registry;
	registry.init();
	defer registry.free();
	@body(&registry);
}
