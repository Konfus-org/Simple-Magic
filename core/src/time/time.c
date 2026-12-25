/**
 * @file time.c
 * @author Jeremy Hummel (konfusdev@gmail.com)
 * @brief Implementation of magic/time/: the clock, read through the platform
 * slots, and the frame stepped off it.
 * @version 1.0
 * @date 2026-09-08
 * @copyright MagicGameEngine is Copyright (c) Jeremy Hummel
 */

#include "magic/platform/slots.h"
#include "magic/time/datetime.h"
#include "magic/time/delta_time.h"
#include "magic/time/frame.h"
#include "magic/time/timestamp.h"

mg_datetime mg_get_datetime(void) {
    return gs_platform_get_datetime();
}

ts mg_get_timestamp_ms(void) {
    return gs_platform_get_timestamp();
}

ts mg_get_timestamp_ns(void) {
    return mg_get_timestamp_ms() * 1000;
}

ts mg_get_timestamp_s(void) {
    return mg_get_timestamp_ms() / 1000;
}

ts mg_calculate_dt(ts* last_poll) {
    const ts time = mg_get_timestamp_ms();
    const ts delta = time - *last_poll;
    *last_poll = time;
    return delta;
}

void mg_next_frame(mg_frame* frame) {
    frame->dt = mg_calculate_dt(&frame->last_poll);
    frame->accumulator += frame->dt;
}
