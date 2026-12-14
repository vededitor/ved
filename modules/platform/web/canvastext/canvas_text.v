// SPDX-License-Identifier: Apache-2.0
module canvastext

import math

pub const max_raster_dimension=4096
pub const max_raster_pixels=4*1024*1024

pub struct CanvasTextMetrics {
pub:
 advance f32
 left f32
 right f32
 ascent f32
 descent f32
}
pub struct NativeMetrics {
pub:
 width f64
 actual_left f64
 actual_right f64
 ascent f64
 descent f64
}
pub struct Bounds {pub: x int; y int; width int; height int}
// Missing OffscreenCanvas 2D implementation. The owning browser-thread
// renderer installs one instance, with readback enabled, and drops it at
// thread exit. Native code may supply the same contract using V UI.
pub interface CanvasHost {
mut:
 create_canvas(int,int,bool) !
 resize(int,int) !
 set_font(&string) !
 set_alignment(&string,&string,&string,&string) !
 measure(&string) !NativeMetrics
 clear(int,int) !
 fill_text(&string,f64,f64) !
 read_rgba(int,int) ![]u8
}
pub struct TextCanvas {
mut:
 initialized bool
 busy bool
 width int=1
 height int=1
}
fn (mut canvas TextCanvas) initialize(mut host CanvasHost) ! {
 if canvas.initialized {return}
 // Every rasterized glyph is read back for atlas upload.
 host.create_canvas(1,1,true)!
 canvas.initialized=true
}
fn (canvas &TextCanvas) configure(css_font &string,mut host CanvasHost) ! {
 if css_font.trim_space()=='' {return error('Canvas text font is empty')}
 // An invalid CSS font assignment is ignored by Canvas. Reset first so it
 // cannot accidentally inherit the preceding request's font.
 host.set_font(&'10px sans-serif')!
 host.set_font(css_font)!
 // Offscreen Canvas direction requires an explicit native property assignment.
 host.set_alignment(&'left',&'alphabetic',&'white',&'ltr')!
}
fn finite(v f64) bool {return !math.is_nan(v) && !math.is_inf(v,0)}
pub fn (mut canvas TextCanvas) measure(text &string,font &string,mut host CanvasHost) !CanvasTextMetrics {
 if canvas.busy{return error('Canvas text renderer was called reentrantly')}
 canvas.busy=true
 defer{canvas.busy=false}
 canvas.initialize(mut host)!
 canvas.configure(font,mut host)!
 raw:=host.measure(text)!
 metrics:=CanvasTextMetrics{advance:f32(raw.width),left:f32(-raw.actual_left),right:f32(raw.actual_right),ascent:f32(raw.ascent),descent:f32(raw.descent)}
 for value in [metrics.advance,metrics.left,metrics.right,metrics.ascent,metrics.descent] {
  if !finite(f64(value)) {return error('Canvas returned non-finite text metrics')}
 }
 return metrics
}
pub fn raster_pixel_count(bounds Bounds) !int {
 if bounds.width<0 || bounds.height<0{return error('Canvas text raster dimensions must be nonnegative')}
 if bounds.width==0 || bounds.height==0{return 0}
 if bounds.width>max_raster_dimension || bounds.height>max_raster_dimension{return error('Canvas text raster exceeds maximum dimension')}
 count:=bounds.width*bounds.height
 if count>max_raster_pixels{return error('Canvas text raster exceeds maximum pixel count')}
 return count
}
pub fn (mut canvas TextCanvas) rasterize(text &string,font &string,bounds Bounds,subpixel_x f32,subpixel_y f32,color bool,mut host CanvasHost) ![]u8 {
 if !finite(f64(subpixel_x))||!finite(f64(subpixel_y)){return error('Canvas text subpixel offset must be finite')}
 count:=raster_pixel_count(bounds)!
 if count==0{return []u8{}}
 if canvas.busy{return error('Canvas text renderer was called reentrantly')}
 canvas.busy=true
 defer{canvas.busy=false}
 canvas.initialize(mut host)!
 // Shrink before growing so intermediate canvas sizes obey the pixel cap.
 if bounds.height<canvas.height {host.resize(canvas.width,bounds.height)!;canvas.height=bounds.height}
 if canvas.width!=bounds.width {host.resize(bounds.width,canvas.height)!;canvas.width=bounds.width}
 if canvas.height!=bounds.height {host.resize(canvas.width,bounds.height)!;canvas.height=bounds.height}
 canvas.configure(font,mut host)!
 host.clear(bounds.width,bounds.height)!
 host.fill_text(text,-f64(bounds.x)+f64(subpixel_x),-f64(bounds.y)+f64(subpixel_y))!
 mut pixels:=host.read_rgba(bounds.width,bounds.height)!
 if pixels.len!=count*4{return error('Canvas text raster returned ${pixels.len} bytes, expected ${count*4}')}
 if color {
  for i in 0 .. count {offset:=i*4;pixels[offset],pixels[offset+2]=pixels[offset+2],pixels[offset]}
  return pixels
 }
 mut alpha:=[]u8{cap:count}
 for i in 0 .. count {alpha << pixels[i*4+3]}
 return alpha
}
