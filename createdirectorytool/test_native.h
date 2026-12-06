#ifndef CREATEDIRECTORYTOOL_TEST_NATIVE_H
#define CREATEDIRECTORYTOOL_TEST_NATIVE_H
#include <stdint.h>
static int createdir_releases[8];
static void createdir_reset(void) { for (int i=0;i<8;i++) createdir_releases[i]=0; }
static void createdir_release(uint64_t id) { if (id<8) createdir_releases[id]++; }
static int createdir_release_count(int id) { return createdir_releases[id]; }
#endif
