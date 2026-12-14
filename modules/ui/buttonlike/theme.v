// SPDX-License-Identifier: GPL-3.0-or-later
// Small pinned GPUI/theme dependencies used by both component ports.
module buttonlike

import math

pub struct Hsla implements Copy {
pub:
 h f32
 s f32
 l f32
 a f32
}
pub fn hsla(h f32,s f32,l f32,a f32) Hsla {return Hsla{h:h,s:s,l:l,a:a}}
fn clamp(value f32) f32 {return if value<0 {f32(0)}else if value>1 {f32(1)}else{value}}
pub fn (color Hsla) opacity(factor f32) Hsla {return Hsla{...color,a:color.a*clamp(factor)}}
pub fn (color Hsla) alpha(alpha f32) Hsla {return Hsla{...color,a:alpha}}
pub fn (color Hsla) fade_out(factor f32) Hsla {return Hsla{...color,a:color.a*(1-clamp(factor))}}
struct Rgba implements Copy {r f32 g f32 b f32 a f32}
fn (color Hsla) rgba() Rgba {
 c:=(1-f32(math.abs(2*color.l-1)))*color.s
 x:=c*(1-f32(math.abs(f32(math.fmod(color.h*6,2))-1)))
 m:=color.l-c/2
 cm:=c+m;xm:=x+m
 rgb:=match int(math.floor(color.h*6)) {
  0,6 {Rgba{r:cm,g:xm,b:m,a:color.a}}
  1 {Rgba{r:xm,g:cm,b:m,a:color.a}}
  2 {Rgba{r:m,g:cm,b:xm,a:color.a}}
  3 {Rgba{r:m,g:xm,b:cm,a:color.a}}
  4 {Rgba{r:xm,g:m,b:cm,a:color.a}}
  else {Rgba{r:cm,g:m,b:xm,a:color.a}}
 }
 return Rgba{r:clamp(rgb.r),g:clamp(rgb.g),b:clamp(rgb.b),a:color.a}
}
fn (color Rgba) hsla() Hsla {
 maximum:=f32(math.max(color.r,math.max(color.g,color.b)))
 minimum:=f32(math.min(color.r,math.min(color.g,color.b)))
 delta:=maximum-minimum
 l:=(maximum+minimum)/2
 s:=if l==0 || l==1 {f32(0)}else if l<0.5 {delta/(2*l)}else{delta/(2-2*l)}
 mut h:=f32(0)
 if delta!=0 {
  if maximum==color.r { v:=(color.g-color.b)/delta;h=(f32(math.fmod(v,6))+if v<0 {f32(6)}else{f32(0)})/6 }
  else if maximum==color.g {h=((color.b-color.r)/delta+2)/6}
  else {h=((color.r-color.g)/delta+4)/6}
 }
 return hsla(h,s,l,color.a)
}
pub fn (color Hsla) blend(other Hsla) Hsla {
 if other.a>=1 {return other}
 if other.a<=0 {return color}
 a:=color.rgba();b:=other.rgba()
 return Rgba{r:a.r*(1-b.a)+b.r*b.a,g:a.g*(1-b.a)+b.g*b.a,b:a.b*(1-b.a)+b.b*b.a,a:a.a}.hsla()
}
pub enum Color { default_ muted accent error warning success disabled selected }
pub enum ElevationIndex { background surface editor_surface elevated_surface modal_surface }
pub enum Density { compact default_ comfortable }
pub struct Theme implements Copy {
pub:
 light bool
 density Density = .default_
 ui_font_size f32=16
 text Hsla
 text_muted Hsla
 text_accent Hsla
 text_disabled Hsla
 text_selected Hsla
 background Hsla
 surface_background Hsla
 elevated_surface_background Hsla
 editor_background Hsla
 element_background Hsla
 element_active Hsla
 element_disabled Hsla
 ghost_element_background Hsla
 ghost_element_hover Hsla
 ghost_element_active Hsla
 ghost_element_disabled Hsla
 border Hsla
 border_variant Hsla
 border_focused Hsla
 border_disabled Hsla
 border_transparent Hsla
 info Hsla
 info_background Hsla
 info_border Hsla
 error Hsla
 error_background Hsla
 error_border Hsla
 warning Hsla
 warning_background Hsla
 warning_border Hsla
 success Hsla
 success_background Hsla
 success_border Hsla
}
pub fn (color Color) resolve(theme &Theme) Hsla {
 return match color {
  .default_ {theme.text} .muted {theme.text_muted} .accent {theme.text_accent}
  .error {theme.error} .warning {theme.warning} .success {theme.success}
  .disabled {theme.text_disabled} .selected {theme.text_selected}
 }
}
pub fn (elevation ElevationIndex) darker_background(theme &Theme) Hsla {
 return match elevation {.background,.editor_surface {theme.surface_background} else {theme.editor_background}}
}
pub fn (theme &Theme) darken(color Hsla,light f32,dark f32) Hsla {
 return Hsla{...color,l:f32(math.max(0,color.l-if theme.light {light}else{dark}))}
}
fn (theme &Theme) spacing_base(base int) f32 {
 values:=match base {
  2 {[f32(1),2,4]!} 4 {[f32(2),4,6]!} 6 {[f32(3),6,8]!}
  8 {[f32(4),8,10]!} 12 {[f32(10),12,14]!} 20 {[f32(18),20,22]!}
  32 {[f32(28),32,36]!} else {[f32(base),f32(base),f32(base)]!}
 }
 return values[int(theme.density)]
}
pub fn (theme &Theme) spacing_px(base int) f32 {return theme.ui_font_size*(theme.spacing_base(base)/16)}
pub fn (theme &Theme) spacing_rem(base int) Length {return rem(theme.spacing_base(base)/16)}
