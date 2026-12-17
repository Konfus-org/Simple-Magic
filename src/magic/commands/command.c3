<*
 Commands: things to do, from the command line or anywhere else.

 A command's name on the command line is its code's name in lower case, so
 adding a code to Code is all it takes for the parser to recognise
 `--that-name` (and its first letter, `-t`).
*>
module magic::commands;

enum Code : uint
{
	NONE,
	HELP,
	NAME,
	DIRS,
	WINDOW,
}

struct Cmd
{
	Code code;
	String[] args;
}

<*
 Answer true to mark the command handled, which stops it travelling further.

 @param [&in] cmd
*>
alias Handler = fn bool(void* listener, Cmd* cmd);
