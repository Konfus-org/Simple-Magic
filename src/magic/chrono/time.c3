<* The units of time. *>
module magic::chrono;

<* Milliseconds: the unit of engine time. *>
alias Millis = double;

<* Nanoseconds: the unit of a file stamp. *>
alias Nanos = long;

<* The fixed step, which gives 60 fixed updates each second. *>
const Millis FIXED_DT = 1000.0 / 60.0;
