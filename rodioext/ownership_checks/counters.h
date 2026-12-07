#ifndef RODIOEXT_COUNTERS_H
#define RODIOEXT_COUNTERS_H
static int rodioext_drops[32];
static int rodioext_calls[32];
static void rodioext_reset(void) { for(int i=0;i<32;i++){rodioext_drops[i]=0;rodioext_calls[i]=0;} }
static void rodioext_release(int id) { rodioext_drops[id]++; }
static void rodioext_called(int id) { rodioext_calls[id]++; }
static int rodioext_drop_count(int id) { return rodioext_drops[id]; }
static int rodioext_call_count(int id) { return rodioext_calls[id]; }
#endif
