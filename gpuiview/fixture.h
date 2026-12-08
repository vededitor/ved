#ifndef VED_GPU_VIEW_FIXTURE_H
#define VED_GPU_VIEW_FIXTURE_H
#include <stdint.h>
static int view_render_count,view_root_count,view_prepaint_count,view_paint_count,view_release_count,view_patch_count;
static void view_reset(void){view_render_count=view_root_count=view_prepaint_count=view_paint_count=view_release_count=view_patch_count=0;}
static void view_tick(int kind){if(kind==0)view_render_count++;if(kind==1)view_root_count++;if(kind==2)view_prepaint_count++;if(kind==3)view_paint_count++;if(kind==4)view_patch_count++;}
static int view_count(int kind){return kind==0?view_render_count:kind==1?view_root_count:kind==2?view_prepaint_count:kind==3?view_paint_count:kind==4?view_patch_count:view_release_count;}
static void view_release(uint64_t id){(void)id;view_release_count++;}
#endif
