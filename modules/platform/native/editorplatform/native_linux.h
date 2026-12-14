// SPDX-License-Identifier: GPL-3.0-or-later
// Shared Linux and Windows raster. V UI owns the interactive window on Windows.
// Xlib is used only by the standalone Linux window.
#ifndef ZP_NATIVE_LINUX_H
#define ZP_NATIVE_LINUX_H
#ifndef _WIN32
#ifndef _POSIX_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif
#include <dlfcn.h>
#else
#include <windows.h>
#endif
#include <stdlib.h>
#include <stdio.h>
#include <stdint.h>
#include <string.h>
#include <math.h>
#include <locale.h>
#ifndef _WIN32
#include <poll.h>
#include <errno.h>
#include <time.h>
#include <unistd.h>
#endif
#include "pango_abi.h"
#include "native_event.h"
#include "native_text.h"
#ifndef _WIN32
#include "x11_abi.h"

#define ZP_CHUNK 32768u
#define ZP_NODELETE 0x1000

typedef int (*zp_x_error_handler)(Display*,XErrorEvent*);

static int zp_error_handler_users;
static zp_x_error_handler zp_previous_error_handler;
// A selection requestor may close while an asynchronous transfer is pending.
// BadWindow is then an ordinary cancellation, not a reason to terminate the editor.
static int zp_x_error(Display *display,XErrorEvent *event) {
 if(event->error_code==3)return 0;
 if(zp_previous_error_handler)return zp_previous_error_handler(display,event);
 return 0;
}
static uint64_t zp_now_ms(void) {
 struct timespec now;
 if(clock_gettime(CLOCK_MONOTONIC,&now)!=0)return 0;
 return (uint64_t)now.tv_sec*1000+(uint64_t)now.tv_nsec/1000000;
}

typedef struct zp_transfer {
 Window requestor; Atom property; Atom target;
 unsigned char *bytes; size_t len,offset; uint64_t deadline;
 struct zp_transfer *next;
} zp_transfer;

#endif
typedef struct zp_host {
 void *lc,*lpc,*lp,*lg,*lx;
#ifndef _WIN32
 Display *display; Window window; void *im,*ic;
#else
 void *glib;
#endif
 void *surface,*cr,*layout,*font;
 double tab_font_size;
 int width,height,headless,clip_depth;
 // A UI2-hosted raster has no X11 window. Its image surface follows the host's scale.
 double scale;
 int click_count,click_x,click_y;
 uint32_t click_time;
 char error[512];
#ifndef _WIN32
 Atom wm_delete,wm_protocols,clipboard,utf8,targets,incr,property,net_name;
 char *clipboard_text; size_t clipboard_len;
 char *pending_text; size_t pending_len;
 unsigned char *incoming; size_t incoming_len;
 int receiving,requesting,fallback_string,error_handler_installed;
 uint64_t clipboard_deadline;
 zp_transfer *outgoing;
#endif
 void *(*cairo_image_surface_create)(int,int,int);
#ifndef _WIN32
 void *(*cairo_xlib_surface_create)(Display*,Drawable,void*,int,int);
 void (*cairo_xlib_surface_set_size)(void*,int,int);
#endif
 void *(*cairo_create)(void*);
 void (*cairo_destroy)(void*);
 void (*cairo_surface_destroy)(void*);
 int (*cairo_status)(void*);
 int (*cairo_surface_status)(void*);
 const char *(*cairo_status_to_string)(int);
 void (*cairo_set_source_rgba)(void*,double,double,double,double);
 void (*cairo_paint)(void*);
 void (*cairo_rectangle)(void*,double,double,double,double);
 void (*cairo_fill)(void*);
 void (*cairo_move_to)(void*,double,double);
 void (*cairo_save)(void*);
 void (*cairo_restore)(void*);
 void (*cairo_clip)(void*);
 void (*cairo_reset_clip)(void*);
 void (*cairo_surface_flush)(void*);
 int (*cairo_surface_write_to_png)(void*,const char*);
 unsigned char *(*cairo_image_surface_get_data)(void*);
 int (*cairo_image_surface_get_stride)(void*);
 void (*cairo_surface_set_device_scale)(void*,double,double);
 void (*cairo_translate)(void*,double,double);
 void *(*pango_cairo_create_layout)(void*);
 void (*pango_cairo_show_layout)(void*,void*);
 void (*pango_cairo_update_layout)(void*,void*);
 void *(*pango_font_description_from_string)(const char*);
 void (*pango_font_description_set_absolute_size)(void*,double);
 void (*pango_font_description_free)(void*);
 void (*pango_layout_set_font_description)(void*,const void*);
 void (*pango_layout_set_text)(void*,const char*,int);
 void (*pango_layout_set_attributes)(void*,void*);
 void (*pango_layout_set_tabs)(void*,void*);
 void *(*pango_tab_array_new)(int,int);
 void (*pango_tab_array_set_tab)(void*,int,int,int);
 void (*pango_tab_array_free)(void*);
 void *(*pango_attr_list_new)(void);
 void (*pango_attr_list_insert)(void*,PangoAttribute*);
 void (*pango_attr_list_unref)(void*);
 PangoAttribute *(*pango_attr_foreground_new)(uint16_t,uint16_t,uint16_t);
 PangoAttribute *(*pango_attr_weight_new)(int);
 PangoAttribute *(*pango_attr_style_new)(int);
 void (*pango_layout_set_single_paragraph_mode)(void*,int);
 void (*pango_layout_set_width)(void*,int);
 void (*pango_layout_set_wrap)(void*,int);
 const ZpList *(*pango_layout_get_lines_readonly)(void*);
 void (*pango_layout_get_pixel_size)(void*,int*,int*);
 void (*pango_layout_get_size)(void*,int*,int*);
 int (*pango_layout_get_baseline)(void*);
 int (*pango_layout_xy_to_index)(void*,int,int,int*,int*);
 void (*pango_layout_get_cursor_pos)(void*,int,PangoRectangle*,PangoRectangle*);
 const PangoLogAttr *(*pango_layout_get_log_attrs_readonly)(void*,int*);
 int (*g_utf8_validate)(const char*,ptrdiff_t,const char**);
 void (*g_object_unref)(void*);
#ifndef _WIN32
 Display *(*XOpenDisplay)(const char*);
 int (*XCloseDisplay)(Display*);
 int (*XDefaultScreen)(Display*);
 Window (*XRootWindow)(Display*,int);
 void *(*XDefaultVisual)(Display*,int);
 Window (*XCreateSimpleWindow)(Display*,Window,int,int,unsigned int,unsigned int,unsigned int,unsigned long,unsigned long);
 int (*XDestroyWindow)(Display*,Window);
 int (*XMapWindow)(Display*,Window);
 int (*XSelectInput)(Display*,Window,long);
 int (*XStoreName)(Display*,Window,const char*);
 Atom (*XInternAtom)(Display*,const char*,Bool);
 int (*XSetWMProtocols)(Display*,Window,Atom*,int);
 int (*XPending)(Display*);
 int (*XNextEvent)(Display*,XEvent*);
 int (*XConnectionNumber)(Display*);
 int (*XFlush)(Display*);
 Bool (*XFilterEvent)(XEvent*,Window);
 int (*XLookupString)(XKeyEvent*,char*,int,KeySym*,void*);
 KeySym (*XLookupKeysym)(XKeyEvent*,int);
 char *(*XSetLocaleModifiers)(const char*);
 void *(*XOpenIM)(Display*,void*,char*,char*);
 int (*XCloseIM)(void*);
 void *(*XCreateIC)(void*,...);
 void (*XDestroyIC)(void*);
 void (*XSetICFocus)(void*);
 void (*XUnsetICFocus)(void*);
 int (*Xutf8LookupString)(void*,XKeyEvent*,char*,int,KeySym*,int*);
 int (*XSetSelectionOwner)(Display*,Atom,Window,Time);
 Window (*XGetSelectionOwner)(Display*,Atom);
 int (*XConvertSelection)(Display*,Atom,Atom,Atom,Window,Time);
 int (*XChangeProperty)(Display*,Window,Atom,Atom,int,int,const unsigned char*,int);
 int (*XDeleteProperty)(Display*,Window,Atom);
 int (*XGetWindowProperty)(Display*,Window,Atom,long,long,Bool,Atom,Atom*,int*,unsigned long*,unsigned long*,unsigned char**);
 int (*XSendEvent)(Display*,Window,Bool,long,XEvent*);
 int (*XFree)(void*);
 zp_x_error_handler (*XSetErrorHandler)(zp_x_error_handler);
#endif
} zp_host;

static char zp_open_error[512];
static int zp_fail(zp_host *h,const char *message) {
 if (h) snprintf(h->error,sizeof(h->error),"%s",message);
 else snprintf(zp_open_error,sizeof(zp_open_error),"%s",message);
 return 0;
}
static const char *zp_error(void *ptr) {
 zp_host *h=(zp_host*)ptr;
 return h ? h->error : zp_open_error;
}
static void zp_event_clear(zp_event *event) {
 if(event) { free(event->text); memset(event,0,sizeof(*event)); }
}
static void zp_close(void *ptr) {
 zp_host *h=(zp_host*)ptr;
 if(!h)return;
 if(h->layout && h->g_object_unref)h->g_object_unref(h->layout);
 if(h->font && h->pango_font_description_free)h->pango_font_description_free(h->font);
 if(h->cr && h->cairo_destroy)h->cairo_destroy(h->cr);
 if(h->surface && h->cairo_surface_destroy)h->cairo_surface_destroy(h->surface);
#ifndef _WIN32
 if(h->ic && h->XDestroyIC)h->XDestroyIC(h->ic);
 if(h->im && h->XCloseIM)h->XCloseIM(h->im);
 if(h->window && h->XDestroyWindow)h->XDestroyWindow(h->display,h->window);
 if(h->display && h->XCloseDisplay)h->XCloseDisplay(h->display);
 if(h->error_handler_installed && --zp_error_handler_users==0)h->XSetErrorHandler(zp_previous_error_handler);
 free(h->clipboard_text);free(h->pending_text);free(h->incoming);
 while(h->outgoing){zp_transfer*t=h->outgoing;h->outgoing=t->next;free(t->bytes);free(t);}
 // Libraries register process-wide GObject types. NODELETE preserves those code
 // addresses; each dlopen reference is still balanced and window data is freed.
 if(h->lpc)dlclose(h->lpc);
 if(h->lp)dlclose(h->lp);
 if(h->lg)dlclose(h->lg);
 if(h->lc)dlclose(h->lc);
 if(h->lx)dlclose(h->lx);
#else
 if(h->lpc)FreeLibrary(h->lpc);
 if(h->lp)FreeLibrary(h->lp);
 if(h->lg)FreeLibrary(h->lg);
 if(h->lc)FreeLibrary(h->lc);
 if(h->glib)FreeLibrary(h->glib);
#endif
 free(h);
}
#ifndef _WIN32
static int zp_load(zp_host *h,void **lib,const char *name) {
 *lib=dlopen(name,RTLD_NOW|RTLD_LOCAL|ZP_NODELETE);
 if(!*lib){snprintf(h->error,sizeof(h->error),"Cannot load %s: %s",name,dlerror());return 0;}
 return 1;
}
#define ZP_BIND(lib,name) do { *(void**)(&h->name)=dlsym(h->lib,#name); if(!h->name){snprintf(h->error,sizeof(h->error),"Missing native symbol %s",#name);goto fail;} } while(0)
#else
static int zp_load(zp_host *h,void **lib,const char *name) {
 // Only load the packaged runtime and system dependencies.
 *lib=LoadLibraryExA(name,NULL,LOAD_LIBRARY_SEARCH_APPLICATION_DIR|LOAD_LIBRARY_SEARCH_SYSTEM32);
 if(!*lib){snprintf(h->error,sizeof(h->error),"Cannot load %s (error %lu)",name,GetLastError());return 0;}
 return 1;
}
#define ZP_BIND(lib,name) do { *(FARPROC*)(&h->name)=GetProcAddress(h->lib,#name); if(!h->name){snprintf(h->error,sizeof(h->error),"Missing native symbol %s",#name);goto fail;} } while(0)
#endif
static int zp_ok(zp_host*h) {
 if(!h)return zp_fail(NULL,"native window has been released");
 int status=h->cr?h->cairo_status(h->cr):1;
 if(!status)status=h->cairo_surface_status(h->surface);
 if(status)return zp_fail(h,h->cairo_status_to_string(status));
 return 1;
}
static int zp_dimensions(int width,int height) {
 return width>0 && height>0 && width<=16384 && height<=16384 && (uint64_t)width*(uint64_t)height<=67108864;
}
static int zp_title(void *ptr,const char *title);
static void *zp_open(const char*title,int width,int height,int headless) {
 zp_host *h=(zp_host*)calloc(1,sizeof(*h));
 if(!h){zp_fail(NULL,"Cannot allocate native window owner");return NULL;}
 if(!zp_dimensions(width,height)){zp_fail(h,"Window dimensions exceed native surface limits");goto fail;}
 h->width=width;h->height=height;h->headless=headless!=0;h->scale=1;
#ifndef _WIN32
 if(!zp_load(h,&h->lc,"libcairo.so.2") || !zp_load(h,&h->lpc,"libpangocairo-1.0.so.0") || !zp_load(h,&h->lp,"libpango-1.0.so.0") || !zp_load(h,&h->lg,"libgobject-2.0.so.0"))goto fail;
#else
 if(!zp_load(h,&h->lc,"libcairo-2.dll") || !zp_load(h,&h->lpc,"libpangocairo-1.0-0.dll") ||
    !zp_load(h,&h->lp,"libpango-1.0-0.dll") || !zp_load(h,&h->lg,"libgobject-2.0-0.dll") ||
    !zp_load(h,&h->glib,"libglib-2.0-0.dll"))goto fail;
#endif
 ZP_BIND(lc,cairo_image_surface_create);ZP_BIND(lc,cairo_create);ZP_BIND(lc,cairo_destroy);
 ZP_BIND(lc,cairo_surface_destroy);ZP_BIND(lc,cairo_status);ZP_BIND(lc,cairo_surface_status);ZP_BIND(lc,cairo_status_to_string);
 ZP_BIND(lc,cairo_set_source_rgba);ZP_BIND(lc,cairo_paint);ZP_BIND(lc,cairo_rectangle);ZP_BIND(lc,cairo_fill);ZP_BIND(lc,cairo_move_to);
 ZP_BIND(lc,cairo_save);ZP_BIND(lc,cairo_restore);ZP_BIND(lc,cairo_clip);ZP_BIND(lc,cairo_reset_clip);ZP_BIND(lc,cairo_surface_flush);
 ZP_BIND(lc,cairo_surface_write_to_png);ZP_BIND(lc,cairo_image_surface_get_data);ZP_BIND(lc,cairo_image_surface_get_stride);
 ZP_BIND(lc,cairo_surface_set_device_scale);ZP_BIND(lc,cairo_translate);
 ZP_BIND(lpc,pango_cairo_create_layout);ZP_BIND(lpc,pango_cairo_show_layout);ZP_BIND(lpc,pango_cairo_update_layout);
 ZP_BIND(lp,pango_font_description_from_string);ZP_BIND(lp,pango_font_description_set_absolute_size);ZP_BIND(lp,pango_font_description_free);
 ZP_BIND(lp,pango_layout_set_font_description);ZP_BIND(lp,pango_layout_set_text);ZP_BIND(lp,pango_layout_set_single_paragraph_mode);
 ZP_BIND(lp,pango_layout_set_tabs);ZP_BIND(lp,pango_tab_array_new);ZP_BIND(lp,pango_tab_array_set_tab);ZP_BIND(lp,pango_tab_array_free);
 ZP_BIND(lp,pango_layout_set_width);ZP_BIND(lp,pango_layout_set_wrap);ZP_BIND(lp,pango_layout_get_lines_readonly);
 ZP_BIND(lp,pango_layout_set_attributes);ZP_BIND(lp,pango_attr_list_new);ZP_BIND(lp,pango_attr_list_insert);
 ZP_BIND(lp,pango_attr_list_unref);ZP_BIND(lp,pango_attr_foreground_new);
 ZP_BIND(lp,pango_attr_weight_new);ZP_BIND(lp,pango_attr_style_new);
 ZP_BIND(lp,pango_layout_get_pixel_size);ZP_BIND(lp,pango_layout_get_baseline);ZP_BIND(lp,pango_layout_xy_to_index);ZP_BIND(lp,pango_layout_get_cursor_pos);
 ZP_BIND(lp,pango_layout_get_size);
 ZP_BIND(lp,pango_layout_get_log_attrs_readonly);ZP_BIND(lg,g_object_unref);
#ifdef _WIN32
 ZP_BIND(glib,g_utf8_validate);
#else
 ZP_BIND(lp,g_utf8_validate);
#endif
 if(headless){h->surface=h->cairo_image_surface_create(0,width,height);}else{
#ifndef _WIN32
  if(!zp_load(h,&h->lx,"libX11.so.6"))goto fail;
  ZP_BIND(lc,cairo_xlib_surface_create);ZP_BIND(lc,cairo_xlib_surface_set_size);
  ZP_BIND(lx,XOpenDisplay);ZP_BIND(lx,XCloseDisplay);ZP_BIND(lx,XDefaultScreen);ZP_BIND(lx,XRootWindow);ZP_BIND(lx,XDefaultVisual);
  ZP_BIND(lx,XCreateSimpleWindow);ZP_BIND(lx,XDestroyWindow);ZP_BIND(lx,XMapWindow);ZP_BIND(lx,XSelectInput);ZP_BIND(lx,XStoreName);
  ZP_BIND(lx,XInternAtom);ZP_BIND(lx,XSetWMProtocols);ZP_BIND(lx,XPending);ZP_BIND(lx,XNextEvent);ZP_BIND(lx,XConnectionNumber);ZP_BIND(lx,XFlush);
  ZP_BIND(lx,XFilterEvent);ZP_BIND(lx,XLookupString);ZP_BIND(lx,XLookupKeysym);ZP_BIND(lx,XSetLocaleModifiers);
  ZP_BIND(lx,XOpenIM);ZP_BIND(lx,XCloseIM);ZP_BIND(lx,XCreateIC);ZP_BIND(lx,XDestroyIC);ZP_BIND(lx,XSetICFocus);ZP_BIND(lx,XUnsetICFocus);ZP_BIND(lx,Xutf8LookupString);
  ZP_BIND(lx,XSetErrorHandler);
  if(zp_error_handler_users++==0)zp_previous_error_handler=h->XSetErrorHandler(zp_x_error);
  h->error_handler_installed=1;
  ZP_BIND(lx,XSetSelectionOwner);ZP_BIND(lx,XGetSelectionOwner);ZP_BIND(lx,XConvertSelection);ZP_BIND(lx,XChangeProperty);ZP_BIND(lx,XDeleteProperty);ZP_BIND(lx,XGetWindowProperty);ZP_BIND(lx,XSendEvent);ZP_BIND(lx,XFree);
  setlocale(LC_CTYPE,"");h->XSetLocaleModifiers("");
  h->display=h->XOpenDisplay(NULL);
  if(!h->display){zp_fail(h,"Cannot open X11 DISPLAY. Start an X11/XWayland session or use --render output.png.");goto fail;}
  int screen=h->XDefaultScreen(h->display);
  h->window=h->XCreateSimpleWindow(h->display,h->XRootWindow(h->display,screen),0,0,(unsigned)width,(unsigned)height,0,0,0);
  if(!h->window){zp_fail(h,"XCreateSimpleWindow returned no native window");goto fail;}
  h->wm_delete=h->XInternAtom(h->display,"WM_DELETE_WINDOW",0);h->wm_protocols=h->XInternAtom(h->display,"WM_PROTOCOLS",0);
  h->clipboard=h->XInternAtom(h->display,"CLIPBOARD",0);h->utf8=h->XInternAtom(h->display,"UTF8_STRING",0);
  h->targets=h->XInternAtom(h->display,"TARGETS",0);h->incr=h->XInternAtom(h->display,"INCR",0);
  h->property=h->XInternAtom(h->display,"ZED_V_CLIPBOARD",0);h->net_name=h->XInternAtom(h->display,"_NET_WM_NAME",0);
  // Window discovery and desktop process tools use the EWMH process identity.
  // Xlib represents format-32 property elements as native unsigned longs.
  Atom net_pid=h->XInternAtom(h->display,"_NET_WM_PID",0);
  unsigned long process_id=(unsigned long)getpid();
  h->XChangeProperty(h->display,h->window,net_pid,6,32,0,(unsigned char*)&process_id,1);
  h->XSetWMProtocols(h->display,h->window,&h->wm_delete,1);
  h->XSelectInput(h->display,h->window,(1L<<0)|(1L<<2)|(1L<<3)|(1L<<5)|(1L<<6)|(1L<<15)|(1L<<17)|(1L<<21)|(1L<<22));
  if(!zp_title(h,title))goto fail;
  h->im=h->XOpenIM(h->display,NULL,NULL,NULL);
  if(h->im)h->ic=h->XCreateIC(h->im,"inputStyle",0x408L,"clientWindow",h->window,"focusWindow",h->window,NULL);
  h->surface=h->cairo_xlib_surface_create(h->display,h->window,h->XDefaultVisual(h->display,screen),width,height);
  h->XMapWindow(h->display,h->window);h->XFlush(h->display);
#else
  zp_fail(h,"Windows requires a V UI hosted window");goto fail;
#endif
 }
 if(!h->surface || h->cairo_surface_status(h->surface)){zp_fail(h,"Cannot create Cairo drawing surface");goto fail;}
 h->cr=h->cairo_create(h->surface);
 if(!h->cr || !zp_ok(h))goto fail;
 h->layout=h->pango_cairo_create_layout(h->cr);h->font=h->pango_font_description_from_string("Monospace");
 if(!h->layout || !h->font){zp_fail(h,"Cannot create Pango font/layout resources");goto fail;}
 h->pango_layout_set_single_paragraph_mode(h->layout,1);
 return h;
fail:
 snprintf(zp_open_error,sizeof(zp_open_error),"%s",h->error[0]?h->error:"Native initialization failed");zp_close(h);return NULL;
}
#undef ZP_BIND

static int zp_title(void *ptr,const char *title) {
 zp_host*h=(zp_host*)ptr;
 if(!h)return zp_fail(NULL,"native window has been released");
 if(h->headless)return zp_fail(h,"headless surfaces have no OS window title");
#ifndef _WIN32
 h->XStoreName(h->display,h->window,title);
 h->XChangeProperty(h->display,h->window,h->net_name,h->utf8,8,0,(const unsigned char*)title,(int)strlen(title));
 return 1;
#else
 return zp_fail(h,"Windows titles require the V UI host");
#endif
}
static int zp_resize(void *ptr,int width,int height) {
 zp_host*h=(zp_host*)ptr;
 if(!h)return zp_fail(NULL,"native window has been released");
 if(!zp_dimensions(width,height))return zp_fail(h,"Window dimensions exceed native surface limits");
 if(width==h->width && height==h->height)return 1;
 if(h->headless){
  int pixel_width=(int)ceil(width*h->scale),pixel_height=(int)ceil(height*h->scale);
  if(!zp_dimensions(pixel_width,pixel_height))return zp_fail(h,"Window dimensions exceed native surface limits");
  void *surface=h->cairo_image_surface_create(0,pixel_width,pixel_height);
  if(!surface || h->cairo_surface_status(surface)){if(surface)h->cairo_surface_destroy(surface);return zp_fail(h,"Cannot resize Cairo image surface");}
  h->cairo_surface_set_device_scale(surface,h->scale,h->scale);
  void *cr=h->cairo_create(surface);
  if(!cr || h->cairo_status(cr)){if(cr)h->cairo_destroy(cr);h->cairo_surface_destroy(surface);return zp_fail(h,"Cannot resize Cairo drawing context");}
  void *layout=h->pango_cairo_create_layout(cr);
  if(!layout){h->cairo_destroy(cr);h->cairo_surface_destroy(surface);return zp_fail(h,"Cannot resize Pango layout");}
  h->g_object_unref(h->layout);h->cairo_destroy(h->cr);h->cairo_surface_destroy(h->surface);
  h->surface=surface;h->cr=cr;h->layout=layout;h->clip_depth=0;
  h->pango_layout_set_single_paragraph_mode(h->layout,1);
 }
#ifndef _WIN32
 else h->cairo_xlib_surface_set_size(h->surface,width,height);
#endif
 h->tab_font_size=0;
 h->width=width;h->height=height;return zp_ok(h);
}
#ifndef _WIN32
// UI2's X11 window aborts when no display can be opened. Probe it first.
static int zp_x11_display_available(void) {
 void *lib=dlopen("libX11.so.6",RTLD_NOW|RTLD_LOCAL);
 if(!lib)return 0;
 void *(*open_display)(const char*)=(void*(*)(const char*))dlsym(lib,"XOpenDisplay");
 int (*close_display)(void*)=(int(*)(void*))dlsym(lib,"XCloseDisplay");
 void *display=open_display && close_display ? open_display(NULL) : NULL;
 if(display)close_display(display);
 dlclose(lib);
 return display!=NULL;
}
#endif
static int zp_resize_scaled(void *ptr,int width,int height,double scale) {
 zp_host*h=(zp_host*)ptr;
 if(!h)return zp_fail(NULL,"native window has been released");
 if(!h->headless)return zp_fail(h,"Only an image surface follows its host's scale");
 if(!(scale>=1 && scale<=4))return zp_fail(h,"Window scale must be between 1 and 4");
 if(scale==h->scale)return zp_resize(ptr,width,height);
 double previous=h->scale;int previous_width=h->width;
 h->scale=scale;h->width=0;
 if(zp_resize(ptr,width,height))return 1;
 h->scale=previous;h->width=previous_width;return 0;
}
static int zp_pixel_size(void *ptr,int *width,int *height) {
 zp_host*h=(zp_host*)ptr;
 if(!h)return zp_fail(NULL,"native window has been released");
 if(!h->headless)return zp_fail(h,"Pixel copies require an image surface");
 *width=(int)ceil(h->width*h->scale);*height=(int)ceil(h->height*h->scale);return 1;
}
// Cairo stores premultiplied ARGB32 in native byte order. Copy RGBA rows without padding.
static int zp_copy_rgba(void *ptr,uint8_t *pixels,size_t len) {
 zp_host*h=(zp_host*)ptr;int width=0,height=0;
 if(!zp_pixel_size(ptr,&width,&height))return 0;
 if(!pixels || len<(size_t)width*height*4)return zp_fail(h,"Pixel buffer is smaller than the raster");
 h->cairo_surface_flush(h->surface);const unsigned char*bytes=h->cairo_image_surface_get_data(h->surface);
 if(!bytes)return zp_fail(h,"Cairo image data unavailable");
 int stride=h->cairo_image_surface_get_stride(h->surface);
 for(int y=0;y<height;y++){const uint32_t*row=(const uint32_t*)(bytes+(size_t)y*stride);uint8_t*out=pixels+(size_t)y*width*4;
  for(int x=0;x<width;x++){uint32_t p=row[x];out[x*4]=(uint8_t)(p>>16);out[x*4+1]=(uint8_t)(p>>8);out[x*4+2]=(uint8_t)p;out[x*4+3]=(uint8_t)(p>>24);}}
 return 1;
}
static int zp_begin_frame(void *ptr,double r,double g,double b,double a) {
 zp_host*h=(zp_host*)ptr;
 if(!h)return zp_fail(NULL,"native window has been released");
 while(h->clip_depth>0){h->cairo_restore(h->cr);h->clip_depth--;}
 h->cairo_reset_clip(h->cr);h->cairo_set_source_rgba(h->cr,r,g,b,a);h->cairo_paint(h->cr);return zp_ok(h);
}
static int zp_fill_rect(void *ptr,double x,double y,double w,double ht,double r,double g,double b,double a) {
 zp_host*h=(zp_host*)ptr;
 if(!h)return zp_fail(NULL,"native window has been released");
 if(w<0 || ht<0)return zp_fail(h,"rectangle dimensions must be nonnegative");
 h->cairo_set_source_rgba(h->cr,r,g,b,a);h->cairo_rectangle(h->cr,x,y,w,ht);h->cairo_fill(h->cr);return zp_ok(h);
}
static int zp_layout(zp_host*h,const char*text,int len,double size) {
 if(!h)return zp_fail(NULL,"native window has been released");
 if(len<0 || len>(int)ZP_CLIP_LIMIT || !isfinite(size) || size<=0 || size>512)return zp_fail(h,"Invalid text length or font size");
 if(!h->g_utf8_validate(text,len,NULL))return zp_fail(h,"Text contains invalid UTF-8 or an embedded NUL");
 if(h->tab_font_size!=size){
  h->pango_font_description_set_absolute_size(h->font,size*1024.0);
  h->pango_layout_set_font_description(h->layout,h->font);
  h->pango_cairo_update_layout(h->cr,h->layout);
  h->pango_layout_set_text(h->layout," ",1);
  int space_width=0;
  h->pango_layout_get_size(h->layout,&space_width,NULL);
  if(space_width<1)space_width=1;
  void *tabs=h->pango_tab_array_new(1,0);
  if(!tabs)return zp_fail(h,"Cannot allocate Pango tab stops");
  h->pango_tab_array_set_tab(tabs,0,ZP_PANGO_TAB_LEFT,ZP_TAB_COLUMNS*space_width);
  h->pango_layout_set_tabs(h->layout,tabs);
  h->pango_tab_array_free(tabs);
  h->tab_font_size=size;
 }
 h->pango_layout_set_text(h->layout,text,len);
 h->pango_cairo_update_layout(h->cr,h->layout);return zp_ok(h);
}
static int zp_draw_colored_text(void *ptr,const char*text,int len,double x,double y,double size,double r,double g,double b,double a,
                                const zp_text_color *colors,int count) {
 zp_host*h=(zp_host*)ptr;
 if(!zp_layout(h,text,len,size))return 0;
 if(count>0){
  void *attributes=h->pango_attr_list_new();
  if(!attributes)return zp_fail(h,"Cannot allocate Pango text attributes");
  for(int i=0;i<count;i++){
   uint32_t rgb=colors[i].rgb;
   PangoAttribute *attribute=h->pango_attr_foreground_new(
       ((rgb>>16)&255)*257,((rgb>>8)&255)*257,(rgb&255)*257);
   if(!attribute){h->pango_attr_list_unref(attributes);return zp_fail(h,"Cannot allocate Pango text color");}
   attribute->start_index=colors[i].start;
   attribute->end_index=colors[i].end;
   h->pango_attr_list_insert(attributes,attribute);
   /* PANGO_WEIGHT_BOLD and PANGO_STYLE_ITALIC. */
   PangoAttribute *styles[2]={
    (colors[i].style&ZP_TEXT_BOLD)?h->pango_attr_weight_new(700):NULL,
    (colors[i].style&ZP_TEXT_ITALIC)?h->pango_attr_style_new(2):NULL};
   for(int s=0;s<2;s++){
    if(!styles[s])continue;
    styles[s]->start_index=colors[i].start;
    styles[s]->end_index=colors[i].end;
    h->pango_attr_list_insert(attributes,styles[s]);
   }
  }
  h->pango_layout_set_attributes(h->layout,attributes);
  h->pango_attr_list_unref(attributes);
 }
 h->cairo_set_source_rgba(h->cr,r,g,b,a);
 h->cairo_move_to(h->cr,x,y);
 h->pango_cairo_show_layout(h->cr,h->layout);
 if(count>0)h->pango_layout_set_attributes(h->layout,NULL);
 return zp_ok(h);
}
static int zp_draw_text(void *ptr,const char*text,int len,double x,double y,double size,double r,double g,double b,double a) {
 return zp_draw_colored_text(ptr,text,len,x,y,size,r,g,b,a,NULL,0);
}
static int zp_measure(void *ptr,const char*text,int len,double size,double*w,double*ht,double*ascent) {
 zp_host*h=(zp_host*)ptr;
 if(!zp_layout(h,text,len,size))return 0;
 int width=0,height=0;h->pango_layout_get_pixel_size(h->layout,&width,&height);
 *w=width;*ht=height;*ascent=h->pango_layout_get_baseline(h->layout)/1024.0;return 1;
}
static int zp_utf8_next(const char*text,int len,int index) {
 if(index>=len)return len;
 index++;while(index<len && (((unsigned char)text[index]&0xc0)==0x80))index++;return index;
}
static int zp_utf8_previous(const char*text,int index) {
 if(index<=0)return 0;
 index--;while(index>0 && (((unsigned char)text[index]&0xc0)==0x80))index--;return index;
}
static int zp_hit_test(void *ptr,const char*text,int len,double size,double x) {
 zp_host*h=(zp_host*)ptr;
 if(!zp_layout(h,text,len,size))return -1;
 int index=0,trailing=0;double scaled=x*1024.0;
 if(!isfinite(scaled)){zp_fail(h,"Non-finite text hit-test coordinate");return -1;}
 if(scaled>2147483000.0)scaled=2147483000.0;
 if(scaled< -2147483000.0)scaled= -2147483000.0;
 h->pango_layout_xy_to_index(h->layout,(int)scaled,0,&index,&trailing);
 if(index<0)index=0;
 if(index>len)index=len;
 // Pango trailing is a Unicode character count within the shaped cluster, not
 // a byte offset. Convert each trailing character before returning UTF-8 bytes.
 while(trailing-->0 && index<len)index=zp_utf8_next(text,len,index);
 return index;
}
static double zp_caret_x(void *ptr,const char*text,int len,double size,int offset) {
 zp_host*h=(zp_host*)ptr;
 if(!zp_layout(h,text,len,size))return -1.0e200;
 if(offset<0 || offset>len){zp_fail(h,"Caret offset outside text");return -1.0e200;}
 PangoRectangle strong={0},weak={0};h->pango_layout_get_cursor_pos(h->layout,offset,&strong,&weak);return strong.x/1024.0;
}
static int zp_cluster_boundary(void *ptr,const char*text,int len,int offset,int direction) {
 zp_host*h=(zp_host*)ptr;
 if(!zp_layout(h,text,len,16.0))return -1;
 if(offset<0 || offset>len || direction==0){zp_fail(h,"Invalid grapheme movement request");return -1;}
 int count=0;const PangoLogAttr*attrs=h->pango_layout_get_log_attrs_readonly(h->layout,&count);
 if(!attrs || count<1){zp_fail(h,"Pango supplied no logical cursor attributes");return -1;}
 int index=0,byte=0;
 while(byte<offset){byte=zp_utf8_next(text,len,byte);index++;}
 if(byte!=offset){zp_fail(h,"Grapheme offset splits UTF-8");return -1;}
 if(direction>0){while(byte<len){byte=zp_utf8_next(text,len,byte);index++;
 if(index<count && attrs[index].is_cursor_position)return byte;}return len;}
 while(byte>0){byte=zp_utf8_previous(text,byte);index--;
 if(index>=0 && index<count && attrs[index].is_cursor_position)return byte;}return 0;
}
static int zp_grapheme_boundaries(void *ptr, const char *text, int len, int32_t *offsets) {
 zp_host *h = (zp_host *)ptr;
 if (!zp_layout(h,text,len,16.0)) return -1;
 int count = 0;
 const PangoLogAttr *attrs = h->pango_layout_get_log_attrs_readonly(h->layout,&count);
 if (!attrs || count < 1) {
  zp_fail(h,"Pango supplied no logical cursor attributes");
  return -1;
 }
 int written = 0;
 offsets[written++] = 0;
 for (int index = 1, byte = zp_utf8_next(text,len,0); byte < len;
      index++, byte = zp_utf8_next(text,len,byte)) {
  if (index < count && attrs[index].is_cursor_position) offsets[written++] = byte;
 }
 if (len > 0) offsets[written++] = len;
 return written;
}
static int zp_wrap_starts(void *ptr, const char *text, int len, double size, double width,
                          int32_t *offsets, int capacity, int ui_font) {
 (void)ui_font;
 zp_host *h = (zp_host *)ptr;
 if (!isfinite(width) || width <= 0 || width > 2097151.0) {
  zp_fail(h,"Invalid line wrap width");
  return -1;
 }
 if (!zp_layout(h,text,len,size)) return -1;
 h->pango_layout_set_wrap(h->layout,ZP_PANGO_WRAP_WORD_CHAR);
 h->pango_layout_set_width(h->layout,(int)fmax(1.0,width*1024.0));
 int count = 1, previous = 0;
 if (capacity > 0) offsets[0] = 0;
 for (const ZpList *entry = h->pango_layout_get_lines_readonly(h->layout); entry; entry = entry->next) {
  int start = ((const ZpPangoLayoutLine *)entry->data)->start_index;
  if (start <= previous || start >= len) continue;
  if (count < capacity) offsets[count] = start;
  count++;
  previous = start;
 }
 // Drawing and hit testing still shape one display line at a time.
 h->pango_layout_set_width(h->layout,-1);
 return count;
}
static int zp_clip(void*ptr,double x,double y,double width,double height) {
 zp_host*h=(zp_host*)ptr;
 if(!h)return zp_fail(NULL,"native window has been released");
 if(h->clip_depth>=32)return zp_fail(h,"Native clip stack limit exceeded");
 if(width<0 || height<0)return zp_fail(h,"Clip dimensions must be nonnegative");
 h->cairo_save(h->cr);h->clip_depth++;h->cairo_rectangle(h->cr,x,y,width,height);h->cairo_clip(h->cr);return zp_ok(h);
}
// Move the drawing origin. The translation is popped like a clip.
static int zp_push_origin(void*ptr,double x,double y) {
 zp_host*h=(zp_host*)ptr;
 if(!h)return zp_fail(NULL,"native window has been released");
 if(h->clip_depth>=32)return zp_fail(h,"Native clip stack limit exceeded");
 h->cairo_save(h->cr);h->clip_depth++;h->cairo_translate(h->cr,x,y);return zp_ok(h);
}
static int zp_unclip(void*ptr) {
 zp_host*h=(zp_host*)ptr;
 if(!h)return zp_fail(NULL,"native window has been released");
 if(h->clip_depth==0)return zp_fail(h,"Native clip stack is empty");
 h->cairo_restore(h->cr);h->clip_depth--;return zp_ok(h);
}
static int zp_present(void *ptr) {
 zp_host*h=(zp_host*)ptr;
 if(!h)return zp_fail(NULL,"native window has been released");
 h->cairo_surface_flush(h->surface);
#ifndef _WIN32
 if(h->display)h->XFlush(h->display);
#endif
 return zp_ok(h);
}
static int zp_write_png(void*ptr,const char*path) {
 zp_host*h=(zp_host*)ptr;
 if(!h)return zp_fail(NULL,"native window has been released");
 int result=h->cairo_surface_write_to_png(h->surface,path);
 return result?zp_fail(h,h->cairo_status_to_string(result)):1;
}
static uint64_t zp_ink_pixels(void*ptr) {
 zp_host*h=(zp_host*)ptr;
 if(!h || !h->headless){zp_fail(h,"Pixel inspection requires an image surface");return UINT64_MAX;}
 h->cairo_surface_flush(h->surface);unsigned char*bytes=h->cairo_image_surface_get_data(h->surface);
 if(!bytes){zp_fail(h,"Cairo image data unavailable");return UINT64_MAX;}
 int stride=h->cairo_image_surface_get_stride(h->surface);uint64_t count=0;
 for(int y=0;y<h->height;y++)for(int x=0;x<h->width;x++)if(memcmp(bytes+(size_t)y*stride+x*4,bytes,4))count++;
 return count;
}
static uint64_t zp_pixel_checksum(void*ptr) {
 zp_host*h=(zp_host*)ptr;
 if(!h || !h->headless){zp_fail(h,"Pixel inspection requires an image surface");return UINT64_MAX;}
 h->cairo_surface_flush(h->surface);unsigned char*bytes=h->cairo_image_surface_get_data(h->surface);
 if(!bytes){zp_fail(h,"Cairo image data unavailable");return UINT64_MAX;}
 int stride=h->cairo_image_surface_get_stride(h->surface);uint64_t hash=1469598103934665603ULL;
 for(int y=0;y<h->height;y++)for(int x=0;x<h->width*4;x++){hash^=bytes[(size_t)y*stride+x];hash*=1099511628211ULL;}
 return hash;
}

#ifndef _WIN32
static char *zp_copy(const char*bytes,size_t len) {
 char*result=(char*)malloc(len+1);
 if(result){if(len)memcpy(result,bytes,len);result[len]=0;}return result;
}
static int zp_clipboard_set(void*ptr,const char*text,int len) {
 zp_host*h=(zp_host*)ptr;
 if(!h)return zp_fail(NULL,"native window has been released");
 if(h->headless)return zp_fail(h,"OS clipboard requires an X11 window");
 if(len<0 || len>(int)ZP_CLIP_LIMIT || !h->g_utf8_validate(text,len,NULL))return zp_fail(h,"Clipboard text must be valid UTF-8 and at most 16 MiB");
 char*copy=zp_copy(text,(size_t)len);
 if(!copy)return zp_fail(h,"Cannot retain clipboard text");
 // Keep the complete owned value even if native ownership acquisition fails,
 // matching the X11 client's cached-clipboard lifetime contract.
 free(h->clipboard_text);h->clipboard_text=copy;h->clipboard_len=(size_t)len;
 h->XSetSelectionOwner(h->display,h->clipboard,h->window,0);h->XFlush(h->display);
 if(h->XGetSelectionOwner(h->display,h->clipboard)!=h->window)return zp_fail(h,"Could not acquire the X11 clipboard selection");
 return 1;
}
static int zp_clipboard_request(void*ptr) {
 zp_host*h=(zp_host*)ptr;
 if(!h)return zp_fail(NULL,"native window has been released");
 if(h->headless)return zp_fail(h,"OS clipboard requires an X11 window");
 if(h->requesting || h->pending_text)return zp_fail(h,"A clipboard read is already pending");
 Window owner=h->XGetSelectionOwner(h->display,h->clipboard);
 if(!owner)return zp_fail(h,"The OS clipboard has no text owner");
 if(owner==h->window){
  char*copy=zp_copy(h->clipboard_text?h->clipboard_text:"",h->clipboard_len);
 if(!copy)return zp_fail(h,"Cannot copy clipboard text");
  free(h->pending_text);h->pending_text=copy;h->pending_len=h->clipboard_len;return 1;
 }
 h->requesting=1;h->fallback_string=0;h->receiving=0;h->clipboard_deadline=zp_now_ms()+5000;
 free(h->incoming);h->incoming=NULL;h->incoming_len=0;
 h->XConvertSelection(h->display,h->clipboard,h->utf8,h->property,h->window,0);h->XFlush(h->display);return 1;
}
static void zp_selection_request(zp_host*h,XSelectionRequestEvent*request) {
 XEvent response;memset(&response,0,sizeof(response));response.xselection.type=31;
 response.xselection.display=request->display;response.xselection.requestor=request->requestor;
 response.xselection.selection=request->selection;response.xselection.target=request->target;
 response.xselection.time=request->time;response.xselection.property=0;
 Atom property=request->property?request->property:request->target;
 if(request->selection==h->clipboard && h->clipboard_text){
  if(request->target==h->targets){
   Atom targets[2]={h->targets,h->utf8};
   h->XChangeProperty(h->display,request->requestor,property,4,32,0,(unsigned char*)targets,2);response.xselection.property=property;
  }else if(request->target==h->utf8){
   if(h->clipboard_len<=ZP_CHUNK){
    h->XChangeProperty(h->display,request->requestor,property,h->utf8,8,0,(unsigned char*)h->clipboard_text,(int)h->clipboard_len);response.xselection.property=property;
   }else{
    int count=0;for(zp_transfer*t=h->outgoing;t;t=t->next)count++;
    zp_transfer*t=count<8?(zp_transfer*)calloc(1,sizeof(*t)):NULL;
    if(t){t->bytes=(unsigned char*)zp_copy(h->clipboard_text,h->clipboard_len);
 if(!t->bytes){free(t);t=NULL;}}
    if(t){
     t->requestor=request->requestor;t->property=property;t->target=h->utf8;t->len=h->clipboard_len;t->deadline=zp_now_ms()+10000;t->next=h->outgoing;h->outgoing=t;
     unsigned long bytes=(unsigned long)t->len;
     h->XSelectInput(h->display,t->requestor,1L<<22);
     h->XChangeProperty(h->display,t->requestor,property,h->incr,32,0,(unsigned char*)&bytes,1);response.xselection.property=property;
    }
   }
  }
 }
 h->XSendEvent(h->display,request->requestor,0,0,&response);h->XFlush(h->display);
}
static void zp_selection_send_chunk(zp_host*h,XPropertyEvent*event) {
 zp_transfer**link=&h->outgoing;
 while(*link){zp_transfer*t=*link;
  if(t->requestor==event->window && t->property==event->atom){
   size_t count=t->len-t->offset;
 if(count>ZP_CHUNK)count=ZP_CHUNK;
   h->XChangeProperty(h->display,t->requestor,t->property,t->target,8,0,t->bytes+t->offset,(int)count);h->XFlush(h->display);
   if(count==0){*link=t->next;free(t->bytes);free(t);}else t->offset+=count;
   return;
  }link=&t->next;
 }
}
static int zp_selection_read(zp_host*h,int initial) {
 Atom type=0;int format=0;unsigned long count=0,remaining=0;unsigned char*bytes=NULL;
 int status=h->XGetWindowProperty(h->display,h->window,h->property,0,(long)(ZP_CLIP_LIMIT/4+1),1,0,&type,&format,&count,&remaining,&bytes);
 if(status!=0){if(bytes)h->XFree(bytes);h->requesting=0;h->receiving=0;return zp_fail(h,"Could not read clipboard property");}
 if(initial && type==h->incr){
  int accepted=format==32 && count>=1 && ((unsigned long*)bytes)[0]<=ZP_CLIP_LIMIT;
  if(bytes)h->XFree(bytes);
  if(!accepted){h->requesting=0;return zp_fail(h,"Invalid or oversized incremental clipboard transfer");}
  h->receiving=1;h->XDeleteProperty(h->display,h->window,h->property);h->XFlush(h->display);return 1;
 }
 if(format!=8 || remaining || count>ZP_CLIP_LIMIT || h->incoming_len+count>ZP_CLIP_LIMIT){
  if(bytes)h->XFree(bytes);
  h->receiving=0;h->requesting=0;free(h->incoming);h->incoming=NULL;h->incoming_len=0;
  return zp_fail(h,"Clipboard text has unsupported format or exceeds 16 MiB");
 }
 size_t extra=h->fallback_string?count*2:count;
 if(h->incoming_len+extra>ZP_CLIP_LIMIT){if(bytes)h->XFree(bytes);
  h->receiving=0;h->requesting=0;return zp_fail(h,"Converted clipboard text exceeds 16 MiB");}
 unsigned char*joined=(unsigned char*)realloc(h->incoming,h->incoming_len+extra+1);
 if(!joined){if(bytes)h->XFree(bytes);
  h->receiving=0;h->requesting=0;return zp_fail(h,"Cannot allocate clipboard transfer");}
 h->incoming=joined;
 if(h->fallback_string){for(unsigned long i=0;i<count;i++){unsigned int cp=bytes[i];
 if(cp<128)h->incoming[h->incoming_len++]=(unsigned char)cp;else{h->incoming[h->incoming_len++]=(unsigned char)(0xc0|(cp>>6));h->incoming[h->incoming_len++]=(unsigned char)(0x80|(cp&63));}}}
 else{if(count)memcpy(h->incoming+h->incoming_len,bytes,count);h->incoming_len+=count;}
 h->incoming[h->incoming_len]=0;
 if(bytes)h->XFree(bytes);
 if(!h->receiving || count==0){
  if(!h->g_utf8_validate((char*)h->incoming,(long)h->incoming_len,NULL)){free(h->incoming);h->incoming=NULL;h->incoming_len=0;h->receiving=0;h->requesting=0;return zp_fail(h,"Clipboard owner returned invalid UTF-8");}
  free(h->pending_text);h->pending_text=(char*)h->incoming;h->pending_len=h->incoming_len;h->incoming=NULL;h->incoming_len=0;h->receiving=0;h->requesting=0;
 }
 h->XFlush(h->display);return 1;
}
static int zp_take_pending(zp_host*h,zp_event*out) {
 if(!h->pending_text)return 0;
 out->kind=9;out->clipboard_reply=1;out->text=h->pending_text;out->text_len=h->pending_len;h->pending_text=NULL;h->pending_len=0;return 1;
}
static void zp_clipboard_cancel(zp_host*h) {
 h->requesting=0;h->receiving=0;h->fallback_string=0;h->clipboard_deadline=0;
 free(h->incoming);h->incoming=NULL;h->incoming_len=0;
 if(h->display && h->window){h->XDeleteProperty(h->display,h->window,h->property);h->XFlush(h->display);}
}
// Invalid external input must not terminate the event loop and lose an unsaved
// document. The error event owns its message exactly like a committed text event.
// Only inability to allocate that message, or a broken native connection, remains
// a failed poll; a later clipboard request can proceed after cancelled input.
static int zp_input_error(zp_host*h,zp_event*out,int clipboard_reply) {
 zp_event_clear(out);
 out->text_len=strlen(h->error);out->text=zp_copy(h->error,out->text_len);
 if(!out->text){out->text_len=0;zp_fail(h,"Cannot allocate native input error event");return -1;}
 out->kind=11;out->clipboard_reply=clipboard_reply;return 1;
}
static int zp_key_event(zp_host*h,XKeyEvent*key,zp_event*out) {
 char local[128];char*buffer=local;int capacity=sizeof(local),length=0,status=0;KeySym symbol=0;
 if(h->ic){
  length=h->Xutf8LookupString(h->ic,key,buffer,capacity-1,&symbol,&status);
  if(status==-1){
   if(length<0 || length>1048576){zp_fail(h,"IME commit exceeds 1 MiB");return -1;}
   capacity=length+1;buffer=(char*)malloc((size_t)capacity);
   if(!buffer){zp_fail(h,"Cannot allocate IME commit");return -1;}
   length=h->Xutf8LookupString(h->ic,key,buffer,capacity-1,&symbol,&status);
  }
 }else length=h->XLookupString(key,buffer,capacity-1,&symbol,NULL);
 if(length<0 || length>=capacity){if(buffer!=local)free(buffer);zp_fail(h,"Invalid native text input length");return -1;}
 if(length==1 && buffer[0]==0)length=0;
 // XLookupBoth ties the text to a keysym. XLookupChars can be an IME commit.
 out->direct_text=length==1 && symbol==(unsigned char)buffer[0] && (!h->ic || status==4);
 if(!symbol)symbol=h->XLookupKeysym(key,0);
 if(symbol==0xff8d)symbol=0xff0d;
 if(symbol==0xfe20)symbol=0xff09;
 out->kind=4;out->key=symbol;out->modifiers=key->state;out->x=key->x;out->y=key->y;
 if(length>0){
  if(h->g_utf8_validate(buffer,length,NULL)){out->text=zp_copy(buffer,(size_t)length);out->text_len=(size_t)length;}
  else if(!h->ic){
   out->text=(char*)malloc((size_t)length*2+1);out->text_len=0;
   if(out->text)for(int i=0;i<length;i++){unsigned int c=(unsigned char)buffer[i];
 if(c<128)out->text[out->text_len++]=(char)c;else{out->text[out->text_len++]=(char)(0xc0|(c>>6));out->text[out->text_len++]=(char)(0x80|(c&63));}}
   if(out->text)out->text[out->text_len]=0;
  }else{if(buffer!=local)free(buffer);zp_fail(h,"IME returned invalid UTF-8");return -1;}
  if(!out->text){if(buffer!=local)free(buffer);zp_fail(h,"Cannot copy native text event");return -1;}
 }
 if(buffer!=local)free(buffer);
 return 1;
}
static int zp_near_click(const zp_host *h, int x, int y) {
 return abs(x - h->click_x) <= 5 && abs(y - h->click_y) <= 5;
}

static int zp_click_count(zp_host *h, const XButtonEvent *event) {
 if (event->button != 1) {
  h->click_count = 0;
  return 1;
 }
 // X11 delivers individual presses with a wrapping millisecond timestamp.
 uint32_t time = (uint32_t)event->time;
 if (h->click_count > 0 && time - h->click_time <= 400 && zp_near_click(h,event->x,event->y)) {
  if (h->click_count < 3) h->click_count++;
 } else {
  h->click_count = 1;
 }
 h->click_x = event->x;
 h->click_y = event->y;
 h->click_time = time;
 return h->click_count;
}

static int zp_poll(void*ptr,int wait_ms,zp_event*out) {
 zp_host*h=(zp_host*)ptr;memset(out,0,sizeof(*out));
 if(!h){zp_fail(NULL,"native window has been released");return -1;}
 if(zp_take_pending(h,out))return 1;
 if(h->headless)return 0;
 uint64_t now=zp_now_ms();
 if(h->requesting && now>h->clipboard_deadline){zp_clipboard_cancel(h);zp_fail(h,"Clipboard owner did not complete the transfer within five seconds");return zp_input_error(h,out,1);}
 zp_transfer**expired=&h->outgoing;
 while(*expired){zp_transfer*t=*expired;
 if(now>t->deadline){*expired=t->next;free(t->bytes);free(t);}else expired=&t->next;}
 if(!h->window){out->kind=1;return 1;}
 if(wait_ms<0)wait_ms=0;
 if(wait_ms>1000)wait_ms=1000;
 if(h->XPending(h->display)==0 && wait_ms){
  struct pollfd fd={h->XConnectionNumber(h->display),POLLIN,0};h->XFlush(h->display);
  int result=poll(&fd,1,wait_ms);
  if(result<0 && errno!=EINTR){zp_fail(h,"X11 event connection poll failed");return -1;}
  if(result>0 && (fd.revents&(POLLERR|POLLHUP|POLLNVAL))){zp_fail(h,"X11 event connection closed");return -1;}
 }
 for(int handled=0;handled<64 && h->XPending(h->display)>0;handled++){
  XEvent event;h->XNextEvent(h->display,&event);
  if(h->XFilterEvent(&event,0))continue;
  switch(event.type){
   case 2:if(zp_key_event(h,&event.xkey,out)<0)return zp_input_error(h,out,0);return 1;
   case 4:
    out->x=event.xbutton.x;out->y=event.xbutton.y;out->modifiers=event.xbutton.state;out->button=(int)event.xbutton.button;
    out->click_count=zp_click_count(h,&event.xbutton);
    if(out->button>=4 && out->button<=7){out->kind=8;out->dy=out->button==4?-1:out->button==5?1:0;out->dx=out->button==6?-1:out->button==7?1:0;}else out->kind=5;return 1;
   case 5:if(event.xbutton.button>=4 && event.xbutton.button<=7)continue;out->kind=6;out->x=event.xbutton.x;out->y=event.xbutton.y;out->modifiers=event.xbutton.state;out->button=(int)event.xbutton.button;return 1;
   case 6:
    if(h->click_count && !zp_near_click(h,event.xmotion.x,event.xmotion.y))h->click_count=0;
    out->kind=7;out->x=event.xmotion.x;out->y=event.xmotion.y;out->modifiers=event.xmotion.state;
    out->button=(event.xmotion.state & (1U<<8)) ? 1 : (event.xmotion.state & (1U<<9)) ? 2 : (event.xmotion.state & (1U<<10)) ? 3 : 0;
    return 1;
   case 8:out->kind=ZP_MOUSE_LEAVE;return 1;
   case 9:if(h->ic)h->XSetICFocus(h->ic);out->kind=3;out->focused=1;return 1;
   case 10:if(h->ic)h->XUnsetICFocus(h->ic);h->click_count=0;out->kind=3;out->focused=0;return 1;
   case 12:if(event.xexpose.count==0){out->kind=10;return 1;}continue;
   case 17:if(event.xdestroywindow.window==h->window){h->window=0;out->kind=1;return 1;}continue;
   case 22:if(event.xconfigure.window==h->window && (event.xconfigure.width!=h->width || event.xconfigure.height!=h->height)){out->kind=2;out->width=event.xconfigure.width;out->height=event.xconfigure.height;return 1;}continue;
   case 28:
    if(event.xproperty.state==1)zp_selection_send_chunk(h,&event.xproperty);
    else if(h->receiving && event.xproperty.window==h->window && event.xproperty.atom==h->property){if(!zp_selection_read(h,0)){zp_clipboard_cancel(h);return zp_input_error(h,out,1);}
 if(zp_take_pending(h,out))return 1;}
    continue;
   case 29:continue;
   case 30:zp_selection_request(h,&event.xselectionrequest);continue;
   case 31:
    if(!h->requesting || event.xselection.requestor!=h->window || event.xselection.selection!=h->clipboard)continue;
    if(!event.xselection.property){
     if(!h->fallback_string){h->fallback_string=1;h->XConvertSelection(h->display,h->clipboard,31,h->property,h->window,0);h->XFlush(h->display);continue;}
     zp_clipboard_cancel(h);zp_fail(h,"Clipboard owner cannot provide text");return zp_input_error(h,out,1);
    }
    if(!zp_selection_read(h,1)){zp_clipboard_cancel(h);return zp_input_error(h,out,1);}
 if(zp_take_pending(h,out))return 1;
    continue;
   case 33:if(event.xclient.message_type==h->wm_protocols && event.xclient.format==32 && (Atom)event.xclient.data.l[0]==h->wm_delete){out->kind=1;return 1;}continue;
  }
 }
 return 0;
}
#else
// Only the hosted path can receive events or access the clipboard on Windows.
static int zp_poll(void *ptr,int wait_ms,zp_event *out) {
 zp_fail(ptr,"Polling requires the V UI host");return -1;
}
static int zp_clipboard_set(void *ptr,const char *text,int len) {
 return zp_fail(ptr,"Clipboard requires the V UI host");
}
static int zp_clipboard_request(void *ptr) {
 return zp_fail(ptr,"Clipboard requires the V UI host");
}
#endif
#endif
