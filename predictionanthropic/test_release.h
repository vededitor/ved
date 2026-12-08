#ifndef ZED_PREDICTION_ANTHROPIC_TEST_RELEASE_H
#define ZED_PREDICTION_ANTHROPIC_TEST_RELEASE_H
static unsigned long long prediction_anthropic_releases[16];
static void prediction_anthropic_reset(void) { for (int i = 0; i < 16; ++i) prediction_anthropic_releases[i] = 0; }
static void prediction_anthropic_release(unsigned long long id) { if (id < 16) ++prediction_anthropic_releases[id]; }
static unsigned long long prediction_anthropic_count(unsigned long long id) { return id < 16 ? prediction_anthropic_releases[id] : 0; }
#endif
