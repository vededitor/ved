#ifndef EDIT_PREDICTION_BUTTON_FIXTURE_H
#define EDIT_PREDICTION_BUTTON_FIXTURE_H
/* Test-only adapter counters. No production service is implemented here. */
static int epb_releases = 0, epb_operations = 0, epb_polls = 0, epb_selected = 0;
static void epb_reset(void) { epb_releases=epb_operations=epb_polls=epb_selected=0; }
static void epb_release(void) { epb_releases++; }
static int epb_release_count(void) { return epb_releases; }
static void epb_operation(void) { epb_operations++; }
static int epb_operation_count(void) { return epb_operations; }
static int epb_poll(void) { return epb_polls++; }
static void epb_select(void) { epb_selected++; }
static int epb_select_count(void) { return epb_selected; }
#endif
