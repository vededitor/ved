#ifndef ZED_V_INLINE_INPUT_FIXTURE_H
#define ZED_V_INLINE_INPUT_FIXTURE_H
#include <string.h>
static int b3_inline_counts[2048], b3_inline_mode, b3_inline_input, b3_inline_focused;
static char b3_inline_text[256][4096];
static int b3_inline_len[256];
static void b3_inline_reset(void) {
 memset(b3_inline_counts, 0, sizeof(b3_inline_counts));
 memset(b3_inline_text, 0, sizeof(b3_inline_text));
 memset(b3_inline_len, 0, sizeof(b3_inline_len));
 b3_inline_mode = 0; b3_inline_input = 100; b3_inline_focused = 0;
}
static void b3_inline_inc(int id) { ++b3_inline_counts[id]; }
static int b3_inline_count(int id) { return b3_inline_counts[id]; }
static int b3_inline_new(void) { b3_inline_inc(1); return ++b3_inline_input; }
static int b3_inline_current(void) { return b3_inline_input; }
static void b3_inline_set(int id, const char *s, int n) { memcpy(b3_inline_text[id], s, n); b3_inline_len[id] = n; }
static char *b3_inline_get(int id) { return b3_inline_text[id]; }
static int b3_inline_length(int id) { return b3_inline_len[id]; }
static void b3_inline_set_mode(int mode) { b3_inline_mode = mode; }
static int b3_inline_get_mode(void) { return b3_inline_mode; }
static void b3_inline_focus(int id) { b3_inline_focused = id; }
static int b3_inline_is_focused(int id) { return b3_inline_focused == id; }
#endif
