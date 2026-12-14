module gpuiview
import math
#include "@VMODROOT/modules/gpui/gpuiview/fixture.h"
fn C.view_reset()
fn C.view_tick(int)
fn C.view_count(int) int
fn C.view_release(u64)
fn release_test(id u64){C.view_release(id)}
struct ExampleView {}
struct OtherView {}
fn fixture_request(_ &Handle,mut window Window,mut cx App) u64{cx.access(102);return window.request_layout(Style{})}
fn fixture_root(_ &Handle,size Size,mut window Window,mut cx App){assert size.width>0;assert window.refreshing;C.view_tick(1);cx.access(102)}
fn fixture_prepaint(_ &Handle,mut window Window,mut cx App){C.view_tick(2);cx.access(103);window.record_prepaint(3)}
fn fixture_at(owner &Handle,_ Point,mut window Window,mut cx App){fixture_prepaint(owner,mut window,mut cx)}
fn fixture_paint(_ &Handle,mut window Window,mut cx App){C.view_tick(3);cx.access(104);window.record_paint(5)}
fn fixture_render(_ &EntityData,mut _ Window,mut cx App) AnyElement{C.view_tick(0);cx.access(101);return AnyElement{owner:handle(77,release_test),request_layout_fn:fixture_request,layout_as_root_fn:fixture_root,prepaint_fn:fixture_prepaint,prepaint_at_fn:fixture_at,paint_fn:fixture_paint}}
fn make_entity() Entity[ExampleView]{return new_entity[ExampleView](7,handle(7,release_test),fixture_render)}
const fixture_key = 'view-fixture_key'
const fixture_bounds = Bounds{origin:Point{x:1,y:2},size:Size{width:100,height:40}}
fn draw_cached(entity &Entity[ExampleView],mut window Window,mut cx App,frame_bounds Bounds,paint_opacity ?f32){
 mut element:=entity.clone().cached(StyleRefinement{width:frame_bounds.size.width,height:frame_bounds.size.height})
 mut layout:=element.request_layout(mut window,mut cx)
 assert layout.elements.len==0
 mut prepainted:=element.prepaint(fixture_key,frame_bounds,mut layout.elements,mut window,mut cx)
 if opacity:=paint_opacity{window.opacity=opacity}
 element.paint(fixture_key,mut prepainted,mut window,mut cx)
}
fn handle_scope() AnyWeakView{
 strong:=make_entity();view:=any_view_from(strong);weak:=view.downgrade()
 mut rejected:=downcast_view[OtherView](view);assert rejected.typed.len==0 && rejected.rejected.len==1
 original:=rejected.rejected.pop();assert original.entity_id()==7;mut accepted:=downcast_view[ExampleView](original);assert accepted.rejected.len==0 && accepted.typed.len==1
 typed:=accepted.typed.pop();assert typed.entity_id()==7
 return weak
}
fn test_downcast_preserves_failed_owner_and_weak_expires(){C.view_reset();weak:=handle_scope();assert C.view_count(5)==1;assert weak.upgrade()==none;assert weak.debug().contains('7')}
fn test_cache_replays_ranges_and_restores_every_phase_dependency(){
 C.view_reset();entity:=make_entity();mut window:=Window{};mut cx:=App{}
 draw_cached(&entity,mut window,mut cx,fixture_bounds,none)
 assert C.view_count(0)==1 && C.view_count(1)==1 && C.view_count(2)==1 && C.view_count(3)==1
 state:=window.cached_state(&fixture_key) or{panic('state')};assert state.prepaint_range==IndexRange{start:0,end:3};assert state.paint_range==IndexRange{start:0,end:5};assert state.accessed_entities.ids==[u64(7),101,102,103,104]
 window.prepaint_index=10;window.paint_index=20;cx.accessed=EntitySet{}
 draw_cached(&entity,mut window,mut cx,fixture_bounds,none)
 assert C.view_count(0)==1 && C.view_count(3)==1
 assert window.prepaint_replays==[IndexRange{start:0,end:3}] && window.paint_replays==[IndexRange{start:0,end:5}]
 second:=window.cached_state(&fixture_key) or{panic('second')};assert second.prepaint_range==IndexRange{start:10,end:13} && second.paint_range==IndexRange{start:20,end:25};assert cx.accessed.ids==[u64(7),101,102,103,104]
 assert window.rendered_views.len==0 && !window.refreshing
}
fn test_dirty_refresh_bounds_mask_and_text_style_invalidate(){
 C.view_reset();entity:=make_entity();mut window:=Window{};mut cx:=App{}
 draw_cached(&entity,mut window,mut cx,fixture_bounds,none)
 window.dirty_views[7]=true;draw_cached(&entity,mut window,mut cx,fixture_bounds,none);assert C.view_count(0)==2;window.dirty_views.clear()
 window.refreshing=true;draw_cached(&entity,mut window,mut cx,fixture_bounds,none);assert C.view_count(0)==3 && window.refreshing;window.refreshing=false
 different:=Bounds{origin:Point{x:2,y:2},size:fixture_bounds.size};draw_cached(&entity,mut window,mut cx,different,none);assert C.view_count(0)==4
 window.content_mask=ContentMask{bounds:different};draw_cached(&entity,mut window,mut cx,different,none);assert C.view_count(0)==5
 window.text_style=TextStyle{font_family:'Mono',font_size:12};draw_cached(&entity,mut window,mut cx,different,none);assert C.view_count(0)==6
}
fn test_nan_opacity_bits_and_late_paint_change_schedule_redraw(){
 C.view_reset();entity:=make_entity();mut window:=Window{opacity:math.f32_from_bits(0x7fc00001)};mut cx:=App{}
 draw_cached(&entity,mut window,mut cx,fixture_bounds,none);draw_cached(&entity,mut window,mut cx,fixture_bounds,none);assert C.view_count(0)==1
 window.opacity=math.f32_from_bits(0x7fc00002);draw_cached(&entity,mut window,mut cx,fixture_bounds,none);assert C.view_count(0)==2
 window.opacity=1;draw_cached(&entity,mut window,mut cx,fixture_bounds,f32(0.5));state:=window.cached_state(&fixture_key) or{panic('state')};assert state.cache_key.opacity==0.5
 draw_cached(&entity,mut window,mut cx,fixture_bounds,f32(0.25));assert window.animation_frames==1 && C.view_count(0)==3
 draw_cached(&entity,mut window,mut cx,fixture_bounds,none);assert C.view_count(0)==4
}
fn test_inspector_uncached_and_stateless_paths_preserve_scopes(){
 C.view_reset();entity:=make_entity();mut window:=Window{inspector_picking:true,profiler_enabled:true};mut cx:=App{}
 mut element:=entity.clone().cached(StyleRefinement{width:100,height:40});mut layout:=element.request_layout(mut window,mut cx);assert layout.elements.len==1
 mut painted:=element.prepaint(none,fixture_bounds,mut layout.elements,mut window,mut cx);element.paint(none,mut painted,mut window,mut cx);assert window.cached_state(&fixture_key)==none;assert window.profiles.len==3
 mut empty:=new_view_element(EmptyView{});assert empty.id()==none;mut empty_layout:=empty.request_layout(mut window,mut cx);mut empty_paint:=empty.prepaint(none,fixture_bounds,mut empty_layout.elements,mut window,mut cx);empty.paint(none,mut empty_paint,mut window,mut cx)
 assert window.element_ids.len==0 && window.rendered_views.len==0;assert element.source_location(false)==none;assert element.source_location(true)!=none
}
fn patch_any(original fn(&AnyView,mut Window,mut App) AnyElement) fn(&AnyView,mut Window,mut App) AnyElement{C.view_tick(4);return original}
fn patch_boundary(_ &string,original fn(View,mut Window,mut App) AnyElement) fn(View,mut Window,mut App) AnyElement{C.view_tick(4);return original}
fn test_erased_render_hot_reload_a11y_and_native_boxing(){
 C.view_reset();entity:=make_entity();mut window:=Window{hot_reload_enabled:true,resolve_any_render:patch_any,resolve_render:patch_boundary};mut cx:=App{}
 mut view:=any_view_from(entity.clone()).into_element();mut layout:=view.request_layout(mut window,mut cx);mut paint:=view.prepaint(none,fixture_bounds,mut layout.elements,mut window,mut cx);view.paint(none,mut paint,mut window,mut cx)
 assert C.view_count(4)==2;assert window.a11y_view_type_names[7]==typeof(ExampleView{}).name
 window.hot_reload_enabled=false
 mut boxed:=entity.clone().into_any_element();_=boxed.request_layout(mut window,mut cx);boxed.prepaint(mut window,mut cx);boxed.paint(mut window,mut cx);assert C.view_count(0)==2
}
fn boxed_scope(){entity:=make_entity();mut boxed:=entity.into_any_element();mut window:=Window{};mut cx:=App{};_=boxed.request_layout(mut window,mut cx);boxed.prepaint(mut window,mut cx);boxed.paint(mut window,mut cx)}
fn test_boxed_element_releases_view_and_rendered_element(){C.view_reset();boxed_scope();assert C.view_count(5)==2}
