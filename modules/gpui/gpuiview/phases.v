// SPDX-License-Identifier: Apache-2.0
module gpuiview
import math

pub struct LayoutResult implements Owned {pub: layout_id u64 pub mut: elements []AnyElement}
pub fn (mut element ViewElement[V]) request_layout(mut window Window,mut cx App) LayoutResult{return element_request_layout(mut element,mut window,mut cx)}
fn element_request_layout[V](mut element ViewElement[V],mut window Window,mut cx App) LayoutResult{
 if entity_id:=element.entity{
  // Stateful path: create a reactive boundary.
  start:=if window.profiler_enabled{window.now_fn()}else{i64(0)};layout:=request_layout_view(entity_id,mut element,mut window,mut cx)
  if window.profiler_enabled{window.profiles<<ProfileRecord{name:element.view_type_name.clone(),phase:.request_layout,start:start,end:window.now_fn()}}
  return layout
 }
 // Stateless path: isolate subtree via type name (no entity identity).
 return request_layout_component(V.name,mut element,mut window,mut cx)
}
pub fn (mut element ViewElement[V]) prepaint(global_id ?string,bounds Bounds,mut layout_elements []AnyElement,mut window Window,mut cx App) []AnyElement{return element_prepaint(mut element,global_id,bounds,mut layout_elements,mut window,mut cx)}
fn element_prepaint[V](mut element ViewElement[V],global_id ?string,bounds Bounds,mut layout_elements []AnyElement,mut window Window,mut cx App) []AnyElement{
 if entity_id:=element.entity{
  // Stateful path.
  start:=if window.profiler_enabled{window.now_fn()}else{i64(0)};painted:=prepaint_view(entity_id,global_id,bounds,mut layout_elements,mut element,mut window,mut cx)
  if window.profiler_enabled{window.profiles<<ProfileRecord{name:element.view_type_name.clone(),phase:.prepaint,start:start,end:window.now_fn()}}
  return painted
 }
 // Stateless path: just prepaint the element.
 return prepaint_component(V.name,mut layout_elements,mut window,mut cx)
}
pub fn (mut element ViewElement[V]) paint(global_id ?string,mut prepainted []AnyElement,mut window Window,mut cx App){element_paint(mut element,global_id,mut prepainted,mut window,mut cx)}
fn element_paint[V](mut element ViewElement[V],global_id ?string,mut prepainted []AnyElement,mut window Window,mut cx App){
 if entity_id:=element.entity{
  // Stateful path.
  start:=if window.profiler_enabled{window.now_fn()}else{i64(0)};paint_view(entity_id,element.cached_style!=none,global_id,mut prepainted,mut window,mut cx)
  if window.profiler_enabled{window.profiles<<ProfileRecord{name:element.view_type_name.clone(),phase:.paint,start:start,end:window.now_fn()}}
 }else{
  // Stateless path: just paint the element.
  paint_component(V.name,mut prepainted,mut window,mut cx)
 }
}
pub struct EmptyView {}
pub fn (view &EmptyView) view_id() ?u64{return none}
pub fn (view EmptyView) render(mut _ Window,mut _ App) AnyElement{return empty_element()}
pub fn empty_element() AnyElement{return AnyElement{owner:handle(0,no_release),request_layout_fn:empty_layout,layout_as_root_fn:empty_root,prepaint_fn:empty_phase,prepaint_at_fn:empty_at,paint_fn:empty_phase}}
fn empty_layout(_ &Handle,mut window Window,mut _ App) u64{return window.request_layout(Style{})}
fn empty_root(_ &Handle,_ Size,mut _ Window,mut _ App){}
fn empty_phase(_ &Handle,mut _ Window,mut _ App){}
fn empty_at(_ &Handle,_ Point,mut _ Window,mut _ App){}

pub fn request_layout_view[V](entity_id u64,mut view ViewElement[V],mut window Window,mut cx App) LayoutResult{
 window.rendered_views<<entity_id;defer{window.rendered_views.pop()}
 if style:=view.cached_style{if !window.inspector_picking{mut root_style:=Style{};root_style.refine(&style);return LayoutResult{layout_id:window.request_layout(root_style)}}}
 mut element:=render_stored(mut view,mut window,mut cx);id:=element.request_layout(mut window,mut cx);return LayoutResult{layout_id:id,elements:[element]}
}
pub fn request_layout_component[V](name string,mut view ViewElement[V],mut window Window,mut cx App) LayoutResult{
 window.element_ids<<ElementId{name:name};defer{drop_owned(window.element_ids.pop())}
 mut element:=render_stored(mut view,mut window,mut cx);id:=element.request_layout(mut window,mut cx);return LayoutResult{layout_id:id,elements:[element]}
}
pub fn prepaint_view[V](entity_id u64,global_id ?string,bounds Bounds,mut layout_elements []AnyElement,mut view ViewElement[V],mut window Window,mut cx App) []AnyElement{
 window.current_view=entity_id
 window.rendered_views<<entity_id;defer{window.rendered_views.pop()}
 if layout_elements.len>0{mut element:=layout_elements.pop();element.prepaint(mut window,mut cx);return [element]}
 key:=global_id or{panic('cached view requires a GlobalElementId')}
 mask:=window.content_mask;text_style:=window.text_style.clone();opacity:=window.opacity
 old_state:=take_state(mut window,&key)
 if old:=old_state{
  // Opacity is compared by bits so that a NaN opacity still matches itself
  // and the view keeps using its cache.
  if old.cache_key.bounds==bounds && old.cache_key.content_mask==mask && old.cache_key.text_style==text_style && math.f32_bits(old.cache_key.opacity)==math.f32_bits(opacity) && entity_id !in window.dirty_views && !window.refreshing{
   mut state:=old.clone();start:=window.prepaint_index;window.reuse_prepaint(state.prepaint_range);cx.extend_accessed(&state.accessed_entities);state.prepaint_range=IndexRange{start:start,end:window.prepaint_index};put_state(mut window,&key,state);return []AnyElement{}
  }
 }
 refreshing:=window.refreshing;window.refreshing=true
 start:=window.prepaint_index;cx.begin_detection()
 mut element:=render_stored(mut view,mut window,mut cx)
 element.layout_as_root(bounds.size,mut window,mut cx);element.prepaint_at(bounds.origin,mut window,mut cx)
 accessed:=cx.end_detection();end:=window.prepaint_index;window.refreshing=refreshing
 put_state(mut window,&key,ViewElementState{accessed_entities:accessed,prepaint_range:IndexRange{start:start,end:end},paint_range:IndexRange{},cache_key:ViewElementCacheKey{bounds:bounds,content_mask:mask,text_style:text_style,opacity:opacity}})
 return [element]
}
pub fn prepaint_component(name string,mut layout_elements []AnyElement,mut window Window,mut cx App) []AnyElement{
 window.element_ids<<ElementId{name:name};defer{drop_owned(window.element_ids.pop())}
 assert layout_elements.len==1;layout_elements[0].prepaint(mut window,mut cx);return [layout_elements.pop()]
}
pub fn paint_view(entity_id u64,cached bool,global_id ?string,mut elements []AnyElement,mut window Window,mut cx App){
 window.rendered_views<<entity_id;defer{window.rendered_views.pop()}
 if cached && !window.inspector_picking{
  key:=global_id or{panic('cached view requires a GlobalElementId')};mut state:=take_state(mut window,&key) or{panic('cached view was not prepainted')}
  start:=window.paint_index;opacity:=window.opacity
  // Prepaint can only predict the opacity paint applies: an ancestor's
  // hover or drag-over style depends on this frame's hit test, which
  // isn't known until prepaint finishes. The key records what was
  // actually painted, and output replayed under a different opacity is
  // redrawn on the next frame.
  if elements.len>0{
   refreshing:=window.refreshing;window.refreshing=true;cx.begin_detection();elements[0].paint(mut window,mut cx);accessed:=cx.end_detection();state.accessed_entities.extend(&accessed);window.refreshing=refreshing;state.cache_key.opacity=opacity
  }else{
   window.reuse_paint(state.paint_range);if math.f32_bits(state.cache_key.opacity)!=math.f32_bits(opacity){window.request_animation_frame()}
  }
  state.paint_range=IndexRange{start:start,end:window.paint_index};put_state(mut window,&key,state)
 }else{assert elements.len==1;elements[0].paint(mut window,mut cx)}
}
pub fn paint_component(name string,mut elements []AnyElement,mut window Window,mut cx App){window.element_ids<<ElementId{name:name};defer{drop_owned(window.element_ids.pop())};assert elements.len==1;elements[0].paint(mut window,mut cx)}
