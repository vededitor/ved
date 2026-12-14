#ifndef VED_WASM060_FIXTURE_H
#define VED_WASM060_FIXTURE_H
#include <stdint.h>
static int wasm060_released;
static void wasm060_reset(void){wasm060_released=0;}
static void wasm060_release(uint64_t id){(void)id;wasm060_released++;}
static int wasm060_release_count(void){return wasm060_released;}
#endif
