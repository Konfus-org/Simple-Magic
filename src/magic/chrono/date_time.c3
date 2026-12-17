<* A calendar date and time of day. *>
module magic::chrono;

struct DateTime
{
	Millis milliseconds;
	Millis seconds;
	Millis day;
	Millis month;
	Millis year;
}
