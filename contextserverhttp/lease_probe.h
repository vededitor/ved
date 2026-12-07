#ifndef ZED_CONTEXT_HTTP_LEASE_PROBE
#define ZED_CONTEXT_HTTP_LEASE_PROBE
#include <stdint.h>
static unsigned int context_http_releases[1024];
static void context_http_probe_reset(void) { for (unsigned int i=0; i<1024; ++i) context_http_releases[i]=0; }
static void context_http_probe_release(uint64_t id) { if (id<1024) ++context_http_releases[id]; }
static unsigned int context_http_probe_count(uint64_t id) { return id<1024 ? context_http_releases[id] : 0; }
#endif
