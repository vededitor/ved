#ifndef VED_LANGUAGE_MODEL_FIXTURE_H
#define VED_LANGUAGE_MODEL_FIXTURE_H
#include <stdint.h>
static int model_steps[16];
static int model_releases[16];
static int model_stream_step(uint64_t id) { return model_steps[id]++; }
static void model_reset(uint64_t id) { model_steps[id] = model_releases[id] = 0; }
static void model_release(uint64_t id) { model_releases[id]++; }
static int model_released(uint64_t id) { return model_releases[id]; }
#endif
