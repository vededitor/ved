#ifndef GPUI_APP_CONTEXT_FIXTURE_H
#define GPUI_APP_CONTEXT_FIXTURE_H
#include <stdlib.h>
static int gac_drops[2048];
static void gac_reset(void) { for (int i=0;i<2048;i++) gac_drops[i]=0; }
static void *gac_new(int id) { int *p=(int *)malloc(sizeof(int)); *p=id; return p; }
static void gac_drop(void *p) { if (p) { gac_drops[*(int *)p]++; free(p); } }
static int gac_id(void *p) { return *(int *)p; }
static int gac_count(int id) { return gac_drops[id]; }
static void gac_tick(int id) { gac_drops[id]++; }
#endif
