/* SPDX-License-Identifier: GPL-3.0-or-later */
#ifndef FOLDMAP_TEST_COUNTERS_H
#define FOLDMAP_TEST_COUNTERS_H
#include <stdint.h>
#include <stdlib.h>
#include <assert.h>
static int foldmap_opened_slots[64], foldmap_closed_slots[64], foldmap_called_slots[64];
static void foldmap_opened(int slot) { foldmap_opened_slots[slot]++; }
static void foldmap_closed(int slot) { foldmap_closed_slots[slot]++; }
static int foldmap_open_count(int slot) { return foldmap_opened_slots[slot]; }
static int foldmap_close_count(int slot) { return foldmap_closed_slots[slot]; }
static int foldmap_call_count(int slot) { return foldmap_called_slots[slot]; }
typedef struct { int slot; uint64_t magic; } FoldmapNative;
static uint64_t foldmap_native_new(int slot) { FoldmapNative *p = calloc(1,sizeof(*p)); assert(p); p->slot=slot;p->magic=0xF01DCA11;foldmap_opened(slot);return (uint64_t)(uintptr_t)p; }
static void foldmap_native_release(uint64_t id) { FoldmapNative *p=(FoldmapNative *)(uintptr_t)id;assert(p&&p->magic==0xF01DCA11);p->magic=0;foldmap_closed(p->slot);free(p); }
static void foldmap_native_call(uint64_t id) { FoldmapNative *p=(FoldmapNative *)(uintptr_t)id;assert(p&&p->magic==0xF01DCA11);foldmap_called_slots[p->slot]++; }
#endif
