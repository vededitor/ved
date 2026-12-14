#ifndef OAUTHCALLBACK_HANDLE_PROBE_H
#define OAUTHCALLBACK_HANDLE_PROBE_H
#include <stdint.h>
static int oauth_handle_counts[16];
static void oauth_handle_reset(void) { for (int i = 0; i < 16; ++i) oauth_handle_counts[i] = 0; }
static void oauth_handle_close(uint64_t id) { if (id < 16) oauth_handle_counts[id]++; }
static int oauth_handle_count(uint64_t id) { return id < 16 ? oauth_handle_counts[id] : -1; }
#endif
