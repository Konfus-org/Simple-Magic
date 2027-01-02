<* What the standard library does not do with a type. *>
module magic;

// --- Public API ---

<*
 Gives the value of `$Type`, an enum or a constdef, that has the name `name` in upper case or lower case.

 @return? NOT_FOUND : "no value has that name"
*>
macro @named($Type, String name) @builtin
{
    foreach (i, value_name : $Type::names)
    {
        if (!name.compare_to_ignore_case(value_name)) return $Type::values[i];
    }
    return NOT_FOUND~;
}
