#ifndef WEBPLATFORM_BATCH18_FIXTURE
#define WEBPLATFORM_BATCH18_FIXTURE
static int wp_prepares, wp_removes, wp_gpu, wp_gl, wp_listeners, wp_cursor_calls, wp_blob_calls, wp_releases, wp_launches;
static void wp_reset(void){wp_prepares=wp_removes=wp_gpu=wp_gl=wp_listeners=wp_cursor_calls=wp_blob_calls=wp_releases=wp_launches=0;}
static int wp_tick(int which){switch(which){case 0:return ++wp_prepares;case 1:return ++wp_removes;case 2:return ++wp_gpu;case 3:return ++wp_gl;case 4:return ++wp_listeners;case 5:return ++wp_cursor_calls;case 6:return ++wp_blob_calls;case 7:return ++wp_releases;default:return ++wp_launches;}}
static int wp_count(int which){switch(which){case 0:return wp_prepares;case 1:return wp_removes;case 2:return wp_gpu;case 3:return wp_gl;case 4:return wp_listeners;case 5:return wp_cursor_calls;case 6:return wp_blob_calls;case 7:return wp_releases;default:return wp_launches;}}
#endif
