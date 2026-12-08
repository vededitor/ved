// SPDX-License-Identifier: Apache-2.0
// Translation of crates/gpui/src/view.rs.
module gpuiview
import sync.arc

pub struct Point {pub: x f32 y f32}
pub struct Size {pub: width f32 height f32}
pub struct Bounds {pub: origin Point size Size}
pub struct ContentMask {pub: bounds Bounds}
pub struct TextStyle implements IClone {pub: font_family string font_size f32 color u32 weight int italic bool line_height f32 extra string}
pub struct StyleRefinement implements IClone {pub: width ?f32 height ?f32 min_width ?f32 min_height ?f32 max_width ?f32 max_height ?f32 flex_grow ?f32 extra string}
pub struct Style implements IClone {pub mut: width ?f32 height ?f32 min_width ?f32 min_height ?f32 max_width ?f32 max_height ?f32 flex_grow f32 extra string}
pub fn (mut style Style) refine(value &StyleRefinement){style.width=value.width;style.height=value.height;style.min_width=value.min_width;style.min_height=value.min_height;style.max_width=value.max_width;style.max_height=value.max_height;if grow:=value.flex_grow{style.flex_grow=grow};style.extra=value.extra.clone()}
pub struct IndexRange {pub: start u64 end u64}
pub struct SourceLocation implements IClone {pub: file string line int column int}
pub struct ElementId implements IClone {pub: entity ?u64 name string}
pub enum ViewPhase {request_layout prepaint paint}
pub struct ProfileRecord implements IClone {pub: name string phase ViewPhase start i64 end i64}
pub struct EntitySet implements IClone {pub mut: ids []u64}
pub fn (mut set EntitySet) insert(id u64){if id !in set.ids{set.ids<<id}}
pub fn (mut set EntitySet) extend(values &EntitySet){for id in values.ids{set.insert(id)}}
pub struct App {pub mut: accessed EntitySet detectors []EntitySet}
pub fn (mut cx App) access(id u64){cx.accessed.insert(id);for mut detector in cx.detectors{detector.insert(id)}}
pub fn (mut cx App) extend_accessed(ids &EntitySet){for id in ids.ids{cx.access(id)}}
fn (mut cx App) begin_detection(){cx.detectors<<EntitySet{}}
fn (mut cx App) end_detection() EntitySet{return cx.detectors.pop()}

pub struct NativeLease implements Drop {pub: id u64 release fn(u64) @[required]}
@[markused]
pub fn (mut lease NativeLease) drop(){lease.release(lease.id)}
pub struct Handle implements Owned,IClone,Drop {owner arc.Arc[NativeLease] @[required]}
pub fn handle(id u64,release fn(u64)) Handle{return Handle{owner:arc.new(NativeLease{id:id,release:release})}}
pub fn (h &Handle) id() u64{return h.owner.get().id}
pub fn (h &Handle) clone() Handle{return Handle{owner:h.owner.clone()}}
@[markused]
pub fn (mut h Handle) drop(){h.owner.drop()}
fn no_release(_ u64){}

// These function slots import only AnyElement's implementation from the other
// GPUI modules. This module owns every view phase and cache decision below.
pub struct AnyElement implements Owned {pub: owner Handle @[required]
 request_layout_fn fn(&Handle,mut Window,mut App) u64 = missing_layout
 layout_as_root_fn fn(&Handle,Size,mut Window,mut App) = missing_root_layout
 prepaint_fn fn(&Handle,mut Window,mut App) = missing_prepaint
 prepaint_at_fn fn(&Handle,Point,mut Window,mut App) = missing_prepaint_at
 paint_fn fn(&Handle,mut Window,mut App) = missing_paint
}
fn missing_layout(_ &Handle,mut _ Window,mut _ App) u64{panic('missing AnyElement.request_layout adapter')}
fn missing_root_layout(_ &Handle,_ Size,mut _ Window,mut _ App){panic('missing AnyElement.layout_as_root adapter')}
fn missing_prepaint(_ &Handle,mut _ Window,mut _ App){panic('missing AnyElement.prepaint adapter')}
fn missing_prepaint_at(_ &Handle,_ Point,mut _ Window,mut _ App){panic('missing AnyElement.prepaint_at adapter')}
fn missing_paint(_ &Handle,mut _ Window,mut _ App){panic('missing AnyElement.paint adapter')}
pub fn (mut element AnyElement) request_layout(mut window Window,mut cx App) u64{return element.request_layout_fn(&element.owner,mut window,mut cx)}
pub fn (mut element AnyElement) layout_as_root(size Size,mut window Window,mut cx App){element.layout_as_root_fn(&element.owner,size,mut window,mut cx)}
pub fn (mut element AnyElement) prepaint(mut window Window,mut cx App){element.prepaint_fn(&element.owner,mut window,mut cx)}
pub fn (mut element AnyElement) prepaint_at(point Point,mut window Window,mut cx App){element.prepaint_at_fn(&element.owner,point,mut window,mut cx)}
pub fn (mut element AnyElement) paint(mut window Window,mut cx App){element.paint_fn(&element.owner,mut window,mut cx)}

pub struct ViewElementCacheKey implements IClone {pub: bounds Bounds content_mask ContentMask text_style TextStyle pub mut: opacity f32}
pub struct ViewElementState implements IClone {pub mut: prepaint_range IndexRange paint_range IndexRange cache_key ViewElementCacheKey
 /// The entities the view accessed while it was last drawn, in any phase,
 /// restored when its prepaint is reused so the window stays subscribed.
 accessed_entities EntitySet
}
struct CacheEntry implements IClone {key string state ViewElementState}
pub struct Window {pub mut:
 content_mask ContentMask text_style TextStyle opacity f32 = 1
 dirty_views map[u64]bool refreshing bool inspector_picking bool
 debug_assertions bool = true profiler_enabled bool hot_reload_enabled bool
 current_view ?u64 rendered_views []u64 element_ids []ElementId
 a11y_view_type_names map[u64]string
 prepaint_index u64 paint_index u64 layout_index u64
 prepaint_replays []IndexRange paint_replays []IndexRange animation_frames int
 layouts []Style profiles []ProfileRecord
 // Native frame storage and timing are dependency adapters. Replay ranges are
 // always translated and reindexed here; the hook copies the native commands.
 reuse_prepaint_fn fn(IndexRange) = no_replay
 reuse_paint_fn fn(IndexRange) = no_replay
 request_layout_fn fn(&Style) u64 = sequential_layout
 request_animation_frame_fn fn() = no_animation
 now_fn fn() i64 = zero_time
 resolve_any_render fn(fn(&AnyView,mut Window,mut App) AnyElement) fn(&AnyView,mut Window,mut App) AnyElement = missing_any_patch
 resolve_render fn(&string,fn(View,mut Window,mut App) AnyElement) fn(View,mut Window,mut App) AnyElement = missing_patch
mut: states []CacheEntry
}
fn no_replay(_ IndexRange){}
fn no_animation(){}
fn zero_time() i64{return 0}
fn sequential_layout(_ &Style) u64{return 0}
fn missing_any_patch(_ fn(&AnyView,mut Window,mut App) AnyElement) fn(&AnyView,mut Window,mut App) AnyElement{panic('missing subsecond HotFn jump-table adapter')}
fn missing_patch(_ &string,_ fn(View,mut Window,mut App) AnyElement) fn(View,mut Window,mut App) AnyElement{panic('missing subsecond render boundary adapter')}
pub fn (mut window Window) record_prepaint(count u64){window.prepaint_index+=count}
pub fn (mut window Window) record_paint(count u64){window.paint_index+=count}
fn (mut window Window) reuse_prepaint(range IndexRange){assert range.end>=range.start;window.reuse_prepaint_fn(range);window.prepaint_replays<<range;window.prepaint_index+=range.end-range.start}
fn (mut window Window) reuse_paint(range IndexRange){assert range.end>=range.start;window.reuse_paint_fn(range);window.paint_replays<<range;window.paint_index+=range.end-range.start}
fn (mut window Window) request_layout(style Style) u64{native_id:=window.request_layout_fn(&style);window.layout_index++;window.layouts<<style;return if native_id==0{window.layout_index}else{native_id}}
fn (mut window Window) request_animation_frame(){window.animation_frames++;window.request_animation_frame_fn()}
fn take_state(mut window Window,key &string) ?ViewElementState{for i,entry in window.states{if entry.key==*key{state:=entry.state.clone();window.states.delete(i);return state}};return none}
fn put_state(mut window Window,key &string,state ViewElementState){for i,entry in window.states{if entry.key==*key{window.states.delete(i);break}};window.states<<CacheEntry{key:key.clone(),state:state}}
pub fn (window &'a Window) cached_state['a](key &string) ?&'a ViewElementState {for i in 0..window.states.len{if window.states[i].key==*key{return &window.states[i].state}};return none}
