#ifndef GPUIIMAGE_FIXTURE_H
#define GPUIIMAGE_FIXTURE_H
static int ig_values[80];
static void ig_reset(void) { for (int i=0;i<80;i++) ig_values[i]=0; }
static int ig_get(int index) { return ig_values[index]; }
static void ig_set(int index, int value) { ig_values[index]=value; }
static void ig_inc(int index) { ig_values[index]++; }
#endif
