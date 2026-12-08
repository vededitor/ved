// SPDX-License-Identifier: Apache-2.0
module gpuiview
import sync.arc

pub struct EntityData {pub: id u64 type_name string native Handle @[required] render_fn fn(&EntityData,mut Window,mut App) AnyElement @[required]}
pub struct AnyEntity implements Owned,IClone,Drop {owner arc.Arc[EntityData] @[required]}
pub fn (entity &AnyEntity) clone() AnyEntity{return AnyEntity{owner:entity.owner.clone()}}
@[markused]
pub fn (mut entity AnyEntity) drop(){entity.owner.drop()}
pub struct Entity[T] implements Owned,IClone,Drop {owner arc.Arc[EntityData] @[required]}
pub fn new_entity[T](id u64,native Handle,render fn(&EntityData,mut Window,mut App) AnyElement) Entity[T]{return Entity[T]{owner:arc.new(EntityData{id:id,type_name:T.name,native:native,render_fn:render})}}
pub fn (entity &Entity[T]) clone() Entity[T]{return Entity[T]{owner:entity.owner.clone()}}
@[markused]
pub fn (mut entity Entity[T]) drop(){entity.owner.drop()}
pub fn (entity &Entity[T]) entity_id() u64{return entity.owner.get().id}
pub fn (entity &Entity[T]) view_id() ?u64{return entity.owner.get().id}
pub fn (entity &Entity[T]) downgrade() WeakEntity[T]{return WeakEntity[T]{owner:entity.owner.downgrade(),id:entity.owner.get().id}}
pub struct WeakEntity[T] implements Owned,Drop {owner arc.Weak[EntityData] @[required] id u64}
@[markused]
pub fn (mut weak WeakEntity[T]) drop(){weak.owner.drop()}
pub fn (weak &WeakEntity[T]) upgrade() ?Entity[T]{owner:=weak.owner.upgrade() or{return none};return Entity[T]{owner:owner}}

pub struct AnyView implements Owned,IClone {entity AnyEntity @[required] render_fn fn(&AnyView,mut Window,mut App) AnyElement @[required] view_type_name string}
pub fn any_view_from[T](value Entity[T]) AnyView{return AnyView{entity:AnyEntity{owner:value.owner},render_fn:render_typed_any[T],view_type_name:T.name}}
pub fn (view &AnyView) clone() AnyView{return AnyView{entity:view.entity.clone(),render_fn:view.render_fn,view_type_name:view.view_type_name.clone()}}
pub fn (view AnyView) cached(style StyleRefinement) ViewElement[AnyView]{return view.into_element().cached(style)}
pub fn (view &AnyView) downgrade() AnyWeakView{return AnyWeakView{owner:view.entity.owner.downgrade(),id:view.entity_id(),render_fn:view.render_fn,view_type_name:view.view_type_name.clone()}}
pub struct Downcast[T] implements Owned {pub mut: typed []Entity[T] rejected []AnyView}
pub fn downcast_view[T](view AnyView) Downcast[T]{if view.entity_type()==T.name{return Downcast[T]{typed:[Entity[T]{owner:view.entity.owner}]}};return Downcast[T]{rejected:[view]}}
pub fn (view &AnyView) entity_type() string{return view.entity.owner.get().type_name.clone()}
pub fn (view &AnyView) entity_id() u64{return view.entity.owner.get().id}
pub fn (view &AnyView) equals(other &AnyView) bool{return view.entity_id()==other.entity_id()}
pub fn (view &AnyView) view_id() ?u64{return view.entity_id()}
pub fn (view AnyView) render(mut window Window,mut cx App) AnyElement{return render_any_owned(view,mut window,mut cx)}
fn render_any_owned(view AnyView,mut window Window,mut cx App) AnyElement{
 if window.hot_reload_enabled{
  // The stored function pointer was captured from the original binary, so it must be looked up
  // in the jump table to reach the patched render.
  patched:=window.resolve_any_render(view.render_fn);return patched(&view,mut window,mut cx)
 }
 return view.render_fn(&view,mut window,mut cx)
}
pub fn (entity Entity[T]) into_element() ViewElement[Entity[T]]{return view_element_with_type_name(entity,T.name)}
pub fn (entity Entity[T]) into_any_element() AnyElement{return box_element(entity.into_element())}
pub fn (view AnyView) into_element() ViewElement[AnyView]{name:=view.view_type_name.clone();return view_element_with_type_name(view,name)}
pub struct AnyWeakView implements Owned,IClone,Drop {owner arc.Weak[EntityData] @[required] id u64 render_fn fn(&AnyView,mut Window,mut App) AnyElement @[required] view_type_name string}
pub fn (view &AnyWeakView) clone() AnyWeakView{return AnyWeakView{owner:view.owner.clone(),id:view.id,render_fn:view.render_fn,view_type_name:view.view_type_name.clone()}}
@[markused]
pub fn (mut view AnyWeakView) drop(){view.owner.drop();drop_owned(view.view_type_name)}
pub fn (view &AnyWeakView) upgrade() ?AnyView{owner:=view.owner.upgrade() or{return none};return AnyView{entity:AnyEntity{owner:owner},render_fn:view.render_fn,view_type_name:view.view_type_name.clone()}}
pub fn any_weak_view_from[T](view WeakEntity[T]) AnyWeakView{return AnyWeakView{owner:view.owner,id:view.id,render_fn:render_typed_any[T],view_type_name:T.name}}
pub fn (view &AnyWeakView) equals(other &AnyWeakView) bool{return view.id==other.id}
pub fn (view &AnyWeakView) debug() string{return 'AnyWeakView { entity_id: ${view.id}, .. }'}
fn render_typed_any[T](view &AnyView,mut window Window,mut cx App) AnyElement{
 mut cast:=downcast_view[T](view.clone());assert cast.typed.len==1;entity:=cast.typed.pop()
 // Record the view's Render type name so the accessibility debug dump can
 // attribute nodes to the view that produced them.
 if window.debug_assertions{window.a11y_view_type_names[entity.entity_id()]=T.name}
 return entity.render(mut window,mut cx)
}

pub interface View {view_id() ?u64 render(mut Window,mut App) AnyElement}
// The one-shot component is the typed import for a sibling RenderOnce value.
// Its owner moves through rendering and is released on every exit.
pub struct RenderOnceView implements Owned {pub: owner Handle @[required] render_fn fn(&Handle,mut Window,mut App) AnyElement @[required] type_name string}
pub fn (view &RenderOnceView) view_id() ?u64{return none}
pub fn (view RenderOnceView) render(mut window Window,mut cx App) AnyElement{return render_once_owned(view,mut window,mut cx)}
fn render_once_owned(view RenderOnceView,mut window Window,mut cx App) AnyElement{return view.render_fn(&view.owner,mut window,mut cx)}
pub fn (entity Entity[T]) render(mut window Window,mut cx App) AnyElement{return render_entity_owned(entity,mut window,mut cx)}
fn render_entity_owned[T](source Entity[T],mut window Window,mut cx App) AnyElement{mut entity:=source;defer{entity.drop()};state:=entity.owner.get();cx.access(state.id);return state.render_fn(state,mut window,mut cx)}
pub fn (entity Entity[T]) cached(style StyleRefinement) ViewElement[Entity[T]]{return view_element_with_type_name(entity,T.name).cached(style)}

pub struct ViewElement[V] implements Owned {mut: view []V entity ?u64 cached_style ?StyleRefinement pub: view_type_name string source SourceLocation}
pub fn new_view_element[V](view V) ViewElement[V]{return view_element_with_type_name(view,V.name)}
pub fn view_element_with_type_name[V](view V,name string) ViewElement[V]{id:=view.view_id();return ViewElement[V]{view:[view],entity:id,view_type_name:name,source:SourceLocation{file:@FILE,line:@LINE.int()}}}
// Rust's caller Location is supplied by the integration boundary in release and
// debug integrations that need its exact file, line and column.
pub fn view_element_at[V](view V,name string,source SourceLocation) ViewElement[V]{id:=view.view_id();return ViewElement[V]{view:[view],entity:id,view_type_name:name,source:source}}
fn (element ViewElement[V]) cached(style StyleRefinement) ViewElement[V]{mut result:=element;assert result.entity!=none;result.cached_style=style;return result}
pub fn render_view(view View,mut window Window,mut cx App) AnyElement{
 if window.hot_reload_enabled{kind:=view.type_name();patched:=window.resolve_render(&kind,render_view_impl);return patched(view,mut window,mut cx)}
 return render_view_impl(view,mut window,mut cx)
}
fn render_view_impl(view View,mut window Window,mut cx App) AnyElement{return view.render(mut window,mut cx)}
fn render_stored[V](mut element ViewElement[V],mut window Window,mut cx App) AnyElement{assert element.view.len==1;view:=element.view.pop();return render_view(view,mut window,mut cx)}
pub fn (element &ViewElement[V]) id() ?ElementId{if id:=element.entity{return ElementId{entity:id}};return none}
pub fn (element &ViewElement[V]) source_location(debug_assertions bool) ?SourceLocation{if debug_assertions{return element.source.clone()};return none}

