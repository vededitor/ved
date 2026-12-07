#ifndef LSP_DOCUMENT_COLORS_LEASE_PROBE_H
#define LSP_DOCUMENT_COLORS_LEASE_PROBE_H
#include <stdint.h>
static unsigned colors_release_counts[1024];
static void colors_probe_reset(void) {for (unsigned i=0;i<1024;++i) colors_release_counts[i]=0;}
static void colors_probe_release(uint64_t id) {if (id<1024) ++colors_release_counts[id];}
static unsigned colors_probe_count(uint64_t id) {return id<1024?colors_release_counts[id]:0;}
#endif
