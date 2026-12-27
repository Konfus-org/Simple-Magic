<* Time: its unit, calendar dates, and frames with their deltas. *>
module magic::chrono;

<* Engine time: milliseconds, as a double. *>
alias Millis = double;

<* The fixed step, in milliseconds: physics runs at exactly 60 Hz. *>
const Millis FIXED_DT = 1000.0 / 60.0;
