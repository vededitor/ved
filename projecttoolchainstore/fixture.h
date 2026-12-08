#ifndef VED_TOOLCHAIN_FIXTURE_H
#define VED_TOOLCHAIN_FIXTURE_H
#include <stdint.h>
static int toolchain_releases;
static void toolchain_reset(void){toolchain_releases=0;}
static void toolchain_release(uint64_t id){(void)id;toolchain_releases++;}
static int toolchain_release_count(void){return toolchain_releases;}
#endif
