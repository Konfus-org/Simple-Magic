<* A calendar date and time of day. *>
module magic::chrono;

<* A local calendar date and time of day, every field counted from what a calendar shows. *>
struct DateTime
{
    int year;
    char month;         // 1 to 12.
    char day;           // 1 to 31.
    char hour;          // 0 to 23.
    char minute;        // 0 to 59.
    char second;        // 0 to 60: 60 only for a leap second.
    ushort millisecond; // 0 to 999.
}
