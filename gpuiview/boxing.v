// SPDX-License-Identifier: Apache-2.0
module gpuiview
// Type erasure owns the complete ViewElement and its two phase states. The
// pointer is private to this lease and released exactly once by the final Arc.
struct BoxedElement[V] implements Drop {mut: element ViewElement[V] @[required] layout_elements []AnyElement prepainted []AnyElement bounds Bounds key string}
@[markused]
fn (mut boxed BoxedElement[V]) drop(){drop_owned(boxed.element);drop_owned(boxed.layout_elements);drop_owned(boxed.prepainted);drop_owned(boxed.key)}
pub fn box_element[V](element ViewElement[V]) AnyElement{
 boxed:=&BoxedElement[V]{element:element};return AnyElement{owner:handle(u64(boxed),release_boxed[V]),request_layout_fn:boxed_request[V],layout_as_root_fn:boxed_root[V],prepaint_fn:boxed_prepaint[V],prepaint_at_fn:boxed_prepaint_at[V],paint_fn:boxed_paint[V]}
}
fn release_boxed[V](id u64){mut boxed:=unsafe{&BoxedElement[V](voidptr(id))};boxed.drop();unsafe{free(boxed)}}
fn element_key[V](element &ViewElement[V],window &Window) string{
 mut parts:=[]string{};for id in window.element_ids{parts<<if entity:=id.entity{'entity:${entity}'}else{'name:${id.name}'}};for id in window.rendered_views{parts<<'view:${id}'};parts<<if entity:=element.entity{'view:${entity}'}else{element.view_type_name.clone()};return parts.join('/')
}
fn boxed_request[V](owner &Handle,mut window Window,mut cx App) u64{
 mut boxed:=unsafe{&BoxedElement[V](voidptr(owner.id()))};boxed.key=element_key(&boxed.element,&window);layout:=boxed.element.request_layout(mut window,mut cx);id:=layout.layout_id;boxed.layout_elements=layout.elements;return id
}
fn boxed_root[V](owner &Handle,size Size,mut window Window,mut cx App){mut boxed:=unsafe{&BoxedElement[V](voidptr(owner.id()))};boxed.bounds=Bounds{origin:boxed.bounds.origin,size:size};_=boxed_request[V](owner,mut window,mut cx)}
fn boxed_prepaint[V](owner &Handle,mut window Window,mut cx App){mut boxed:=unsafe{&BoxedElement[V](voidptr(owner.id()))};boxed.prepainted=boxed.element.prepaint(boxed.key.clone(),boxed.bounds,mut boxed.layout_elements,mut window,mut cx)}
fn boxed_prepaint_at[V](owner &Handle,point Point,mut window Window,mut cx App){mut boxed:=unsafe{&BoxedElement[V](voidptr(owner.id()))};boxed.bounds=Bounds{origin:point,size:boxed.bounds.size};boxed_prepaint[V](owner,mut window,mut cx)}
fn boxed_paint[V](owner &Handle,mut window Window,mut cx App){mut boxed:=unsafe{&BoxedElement[V](voidptr(owner.id()))};boxed.element.paint(boxed.key.clone(),mut boxed.prepainted,mut window,mut cx)}
