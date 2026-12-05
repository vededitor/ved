// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/inspector_ui/src/div_inspector.rs.
module divinspector

import sync.arc

// GPUI/Project entities retain a native owner. The bridge supplies its actual
// release function; clones retain the same allocation, while observers are weak.
pub struct NativeResource implements Drop {
pub:
 id u64
 release fn (u64) @[required]
 releases arc.Atomic[int] @[required]
}

fn (mut resource NativeResource) drop() {
 resource.release(resource.id)
 resource.releases.add(1)
 resource.releases.drop()
}

pub struct Entity implements IClone {
 native arc.Arc[NativeResource] @[required]
}

pub fn new_entity(id u64, release fn (u64), releases arc.Atomic[int]) Entity {
 return Entity{native: arc.new(NativeResource{id: id, release: release, releases: releases})}
}

pub fn (entity &Entity) clone() Entity {
 return Entity{native: entity.native.clone()}
}

pub fn (entity &Entity) id() u64 { return entity.native.get().id }
pub fn (entity &Entity) strong_count() u64 { return entity.native.strong_count() }
pub fn (entity &'a Entity) resource['a]() &'a NativeResource { return entity.native.get() }

pub struct WeakEntity {
 native arc.Weak[NativeResource] @[required]
}

pub fn (entity &Entity) downgrade() WeakEntity { return WeakEntity{native: entity.native.downgrade()} }
pub fn (weak &WeakEntity) clone() WeakEntity { return WeakEntity{native: weak.native.clone()} }
pub fn (weak &WeakEntity) upgrade() ?Entity {
 value := weak.native.upgrade() or { return none }
 return Entity{native: value}
}

// Each key denotes a GPUI refinement leaf; its value is canonical JSON supplied
// by the StyleCodec bridge. Flattening optional nested refinements is the
// bridge's responsibility. This keeps unknown properties intact.
pub struct Style implements IClone {
pub mut:
 values map[string]string
}

pub fn (style &Style) clone() Style { return Style{values: style.values.clone()} }
pub fn (style &Style) is_superset_of(other &Style) bool {
 for key, value in other.values {
  if key !in style.values || style.values[key] != value { return false }
 }
 return true
}
pub fn (style &Style) subtract(other &Style) Style {
 mut result := Style{}
 for key, value in style.values {
  if key !in other.values || other.values[key] != value { result.values[key] = value.clone() }
 }
 return result
}
pub fn (mut style Style) refine(other &Style) {
 for key, value in other.values { style.values[key] = value.clone() }
}
pub fn (style &Style) equal(other &Style) bool {
 return style.values.len == other.values.len && style.is_superset_of(other)
}

pub interface StyleCodec {
 serialize(style &Style, pretty bool) !string
 parse(text &string) !Style
}

pub struct StyleMethod {
pub:
 name string
 documentation ?string
 default_style Style
 invoke fn (&Style) Style @[required]
}

pub fn new_style_method(name string, documentation ?string, invoke fn (&Style) Style) StyleMethod {
 empty := Style{}
 return StyleMethod{name: name, documentation: documentation, default_style: invoke(&empty), invoke: invoke}
}

pub struct MethodCatalog {
pub:
 methods []StyleMethod
}

// Include StyledExt methods first so that those methods take precedence.
pub fn style_methods(extension []StyleMethod, styled []StyleMethod) arc.Arc[MethodCatalog] {
 mut first := move_methods(extension)
 mut second := move_methods(styled)
 mut methods := []StyleMethod{}
 for first.len > 0 { methods << first.pop_left() }
 for second.len > 0 { methods << second.pop_left() }
 return arc.new(MethodCatalog{methods: methods})
}

pub struct Range {
pub:
 start int
 end int
}

pub struct Diagnostic {
pub:
 range Range
 message string = 'unrecognized'
 severity string = 'warning'
 primary bool = true
 group_id int
}

pub struct Size {
pub:
 width f32
 height f32
}
pub struct Point {
pub:
 x f32
 y f32
}
pub struct Bounds {
pub:
 origin Point
 size Size
}
pub struct InspectorState implements IClone {
pub:
 base_style Style
 bounds Bounds
 content_size Size
}
pub fn (state &InspectorState) clone() InspectorState {
 return InspectorState{base_style: state.base_style.clone(), bounds: state.bounds, content_size: state.content_size}
}

pub struct EditorOptions {
pub:
 full bool = true
 singleton bool = true
 soft_wrap string = 'editor_width'
 line_numbers bool
 code_actions bool
 bookmarks bool
 breakpoints bool
 git_diff_gutter bool
 runnables bool
 mouse_wheel_zoom bool
 edit_predictions bool
 minimap bool
}

pub enum OperationKind { worktree open_path rust_language }
pub enum PollState { pending ready failed }
pub struct PollResult {
pub:
 state PollState
 id u64
 message string
}
pub enum SubscriptionKind { json_edited rust_edited }

// Required imported services. begin/poll must retain a request until its owning
// Entity is released; the request's release hook cancels unfinished work.
pub interface Host {
mut:
 resource(kind string, id u64) Entity
 begin(kind OperationKind, project &Entity, path &string, worktree u64) Entity
 poll(operation &Entity) PollResult
 local_rust_buffer(language u64) Entity
 create_editor(project &Entity, buffer &Entity, options &EditorOptions) Entity
 subscribe(editor &Entity, kind SubscriptionKind) Entity
 install_completion_provider(editor &Entity, inspector WeakEntity)
 buffer_text(buffer &Entity) string
 set_buffer_text(buffer &Entity, text string)
 set_diagnostics(buffer &Entity, server_id u64, entries []Diagnostic)
 inspector_state(id &string) ?InspectorState
 set_inspector_style(id &string, style Style)
 refresh()
 notify()
}

pub enum Action { none reset_style }
pub struct Node {
pub:
 kind string
 id string
 text string
 tooltip string
 properties map[string]string
 action Action
 entity_id u64
 entity ?Entity
 listener ?WeakEntity
 children []Node
}

pub fn style_json_path(windows bool) string {
 return if windows { r'C:\zed-inspector-style.json' } else { '/zed-inspector-style.json' }
}

fn move_methods(methods []StyleMethod) []StyleMethod { return methods }

pub fn (mut entity Entity) release() { entity.native.drop() }
