#ifndef JSONLANGUAGE_COUNTERS_H
#define JSONLANGUAGE_COUNTERS_H
static int jsonlanguage_drops[128];
static void jsonlanguage_reset(void) { for(int i=0;i<128;i++) jsonlanguage_drops[i]=0; }
static void jsonlanguage_release(unsigned long long id) { jsonlanguage_drops[id]++; }
static int jsonlanguage_drop_count(int id) { return jsonlanguage_drops[id]; }
#endif
