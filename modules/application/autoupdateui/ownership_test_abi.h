#ifndef ZEDV_AUTOUPDATEUI_OWNERSHIP_TEST_ABI_H
#define ZEDV_AUTOUPDATEUI_OWNERSHIP_TEST_ABI_H
#include <stdint.h>
#include <string.h>
static uint64_t zedv_aui_drops[4096];
static void zedv_aui_reset(void) { memset(zedv_aui_drops, 0, sizeof(zedv_aui_drops)); }
static void zedv_aui_release(uint64_t id) { if (id < 4096) zedv_aui_drops[id]++; }
static uint64_t zedv_aui_drop_count(uint64_t id) { return id < 4096 ? zedv_aui_drops[id] : 0; }
#endif
