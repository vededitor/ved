#ifndef ZED_V_TOOLPICKER_COUNTERS_H
#define ZED_V_TOOLPICKER_COUNTERS_H
#include <stdint.h>
#include <string.h>
static int toolpicker_releases[1024], toolpicker_writes, toolpicker_dismisses, toolpicker_uniform, toolpicker_enabled;
static void toolpicker_reset(void) {memset(toolpicker_releases,0,sizeof(toolpicker_releases));toolpicker_writes=toolpicker_dismisses=toolpicker_uniform=toolpicker_enabled=0;}
static void toolpicker_release(uint64_t token) {if(token<1024)++toolpicker_releases[token];}
static int toolpicker_released(uint64_t token) {return token<1024?toolpicker_releases[token]:0;}
static void toolpicker_write(int enabled) {++toolpicker_writes;toolpicker_enabled=enabled;}
static void toolpicker_dismiss(uint64_t token) {(void)token;++toolpicker_dismisses;}
static void toolpicker_create(int uniform) {toolpicker_uniform=uniform;}
static int toolpicker_count(int kind) {return kind==0?toolpicker_writes:kind==1?toolpicker_dismisses:kind==2?toolpicker_uniform:toolpicker_enabled;}
#endif
