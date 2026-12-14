#ifndef ZED_V_UICHOICECARD_COUNTERS_H
#define ZED_V_UICHOICECARD_COUNTERS_H
static int zed_choice_capture_drops;
static void zed_choice_capture_reset(void) { zed_choice_capture_drops = 0; }
static void zed_choice_capture_release(unsigned long long id) { if (id == 77) ++zed_choice_capture_drops; }
static int zed_choice_capture_count(void) { return zed_choice_capture_drops; }
#endif
