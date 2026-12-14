#ifndef VED_CONTEXT_FIXTURE_H
#define VED_CONTEXT_FIXTURE_H
#include <stdint.h>
static int context_queries,context_releases,context_include_types;
static void context_reset(void){context_queries=context_releases=0;context_include_types=1;}
static void context_query(int include){context_queries++;context_include_types=include;}
static int context_query_count(void){return context_queries;}
static int context_types(void){return context_include_types;}
static void context_release(uint64_t id){(void)id;context_releases++;}
static int context_release_count(void){return context_releases;}
#endif
