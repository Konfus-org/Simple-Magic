<* What the standard library does not do with an enum. *>
module magic::utils;

<*
 Gives the value of the enum `$Type` that has the name `name`, in upper case or lower case.

 @return? NOT_FOUND : "no value has that name"
*>
macro @named($Type, String name)
{
    foreach (i, value_name : $Type::names)
    {
        if (!name.compare_to_ignore_case(value_name)) return $Type::from_ordinal(i);
    }
    return NOT_FOUND~;
}
