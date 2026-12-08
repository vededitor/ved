#ifndef CONTEXT_MENU_PREVIEW_FIXTURE_H
#define CONTEXT_MENU_PREVIEW_FIXTURE_H
static int cmp_focus_attempt_count;
static int cmp_focus_release_count;
static void cmp_focus_reset(void) {
    cmp_focus_attempt_count = 0;
    cmp_focus_release_count = 0;
}
static int cmp_focus_next(void) { return ++cmp_focus_attempt_count; }
static void cmp_focus_release(void) { ++cmp_focus_release_count; }
static int cmp_focus_releases(void) { return cmp_focus_release_count; }
#endif
