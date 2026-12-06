#ifndef ZED_EXTENSIONSUGGESTIONS_TEST_NATIVE_H
#define ZED_EXTENSIONSUGGESTIONS_TEST_NATIVE_H
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
typedef struct { int counts[24]; int flags[8]; char *key; char *value; } zed_es_state;
static uint64_t zed_es_new(void) { return (uint64_t)(uintptr_t)calloc(1,sizeof(zed_es_state)); }
static void zed_es_delete(uint64_t id) { zed_es_state *s=(zed_es_state*)(uintptr_t)id; free(s->key); free(s->value); free(s); }
static void zed_es_bump(uint64_t id,int slot) { ((zed_es_state*)(uintptr_t)id)->counts[slot]++; }
static int zed_es_count(uint64_t id,int slot) { return ((zed_es_state*)(uintptr_t)id)->counts[slot]; }
static void zed_es_set_flag(uint64_t id,int slot,int value) { ((zed_es_state*)(uintptr_t)id)->flags[slot]=value; }
static int zed_es_flag(uint64_t id,int slot) { return ((zed_es_state*)(uintptr_t)id)->flags[slot]; }
static void zed_es_text(uint64_t id,const char *key,const char *value) { zed_es_state *s=(zed_es_state*)(uintptr_t)id; free(s->key); free(s->value); s->key=strdup(key); s->value=strdup(value); }
static const char *zed_es_key(uint64_t id) { return ((zed_es_state*)(uintptr_t)id)->key; }
static const char *zed_es_value(uint64_t id) { return ((zed_es_state*)(uintptr_t)id)->value; }
#endif
