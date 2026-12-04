#ifndef ZED_V_CODE_ACTION_FIXTURE_H
#define ZED_V_CODE_ACTION_FIXTURE_H
#include <stdint.h>
static int cam_drops[32],cam_flip,cam_truncate,cam_reply,cam_order,cam_notifies;
static uint64_t cam_scroll;
static void cam_reset(void){for(int i=0;i<32;i++)cam_drops[i]=0;cam_flip=cam_truncate=cam_reply=cam_order=cam_notifies=0;cam_scroll=0;}
static void cam_release(uint64_t id){if(id<32)cam_drops[id]++;}
static int cam_count(int id){return cam_drops[id];}
static void cam_flipped(int x){cam_flip=x;}
static int cam_is_flipped(void){return cam_flip;}
static void cam_truncated(int x){cam_truncate=x;}
static int cam_is_truncated(void){return cam_truncate;}
static void cam_set_reply(int x){cam_reply=x;}
static int cam_get_reply(void){return cam_reply;}
static void cam_event(int x){cam_order=cam_order*10+x;}
static int cam_events(void){return cam_order;}
static void cam_set_scroll(uint64_t x){cam_scroll=x;}
static uint64_t cam_get_scroll(void){return cam_scroll;}
static void cam_notify(void){cam_notifies++;}
static int cam_notifications(void){return cam_notifies;}
#endif
