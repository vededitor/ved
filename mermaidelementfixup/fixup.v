// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/mermaid_render/src/postprocess/element_fixup.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module mermaidelementfixup

import math
import strconv

// The XML reader adapter owns names/raw attribute values. It must set errors for
// malformed attributes and provide normalized XML 1.0 attribute values.
pub struct Maybe[T] {
pub:
 value ?T
}
pub struct Attribute implements IClone {
pub:
 name string
 value string
 normalized string
 has_normalized bool
 error_message string
}
pub fn (a &Attribute) value_normalized() !string {
 if a.error_message != '' { return error(a.error_message) }
 return if a.has_normalized { a.normalized.clone() } else { a.value.clone() }
}
pub fn (a &Attribute) local_name() string { return a.name.all_after_last(':').clone() }
pub struct Element implements IClone {
pub:
 name string
 attributes []Attribute
 error_message string
}
pub fn (e &Element) attribute(name &string) !Maybe[Attribute] {
 if e.error_message != '' { return error(e.error_message) }
 for a in e.attributes {
  if a.error_message != '' { return error(a.error_message) }
  // quick_xml's exact-name lookup is intentionally distinct from local_name().
  if a.name == *name { return Maybe[Attribute]{value: a.clone()} }
 }
 return Maybe[Attribute]{}
}
pub enum EventKind { start empty end text other }
pub struct Event implements IClone {
pub:
 kind EventKind
 element Element
 payload string
}
pub struct XmlResult implements IClone {
pub:
 event ?Event
 error_message string
}
pub struct Theme {
pub:
 background_css string
 text_color_css string
 font_family string
}
pub struct ElementFixup {
 events []XmlResult
 background_css string
 text_color_css string
 font_family_css string
mut:
 position int
 svg_seen bool
 skip_rect_depth int
}
pub fn rewrite_attr(e &Element, name &string, new_value &string) !Element {
 if e.error_message != '' { return error(e.error_message) }
 mut attributes := []Attribute{}
 for a in e.attributes {
  if a.error_message != '' { return error(a.error_message) }
  if a.local_name() == *name {
   attributes << Attribute{name: a.local_name(), value: new_value.clone()}
  } else { attributes << a.clone() }
 }
 return Element{name: e.name.clone(), attributes: attributes}
}
pub fn rewrap(event &Event, elem Element) Event {
 return Event{kind: if event.kind == .start { .start } else { .empty }, element: elem}
}
pub fn is_bad_rect(e &Element) !bool {
 for name in ['width', 'height'] {
  maybe_attr := e.attribute(&name)!
  if a := maybe_attr.value {
   val := a.value_normalized()!
   trimmed := val.trim_space()
   if trimmed == '' { return true }
   if n := strconv.atof64(trimmed) {
    if math.is_nan(n) || math.is_inf(n, 0) || n <= 0 { return true }
   }
  } else { return true }
 }
 return false
}
pub fn is_hardcoded_text_fill(value &string) bool {
 return *value in ['', '#333', 'black', '#000', '#000000', 'white', '#fff', '#ffffff']
}
pub fn push_font_style(style string, family &string) string { return style + 'font-family: ${*family};' }
pub fn font_style(family &string) string { return push_font_style('', family) }
// none is the borrowed Cow branch; a present value owns an independent rewrite.
pub fn rewrite_background_style(style &string, background &string) ?string {
 property := 'background-color:'
 start := style.index(property) or { return none }
 value_start := start + property.len
 suffix := (*style)[value_start..]
 value_end := value_start + (suffix.index(';') or { suffix.len })
 value := (*style)[value_start..value_end].trim_space().to_lower()
 if value !in ['white', '#fff', '#ffffff'] { return none }
 return (*style)[..value_start] + *background + (*style)[value_end..]
}
pub fn font_family_declaration_value(declaration &string) ?string {
 split := declaration.index(':') or { return none }
 if (*declaration)[..split].trim_space().to_lower() != 'font-family' { return none }
 return (*declaration)[split + 1..].trim_space().clone()
}
pub fn rewrite_font_style(style &string, family &string) ?string {
 mut count := 0
 mut target := false
 for declaration in style.split(';') {
  if value := font_family_declaration_value(&declaration) { count++; target = value == *family }
 }
 if count == 1 && target { return none }
 mut rewritten := ''
 for part in style.split(';') {
  declaration := part.trim_space()
  if declaration == '' { continue }
  if _ := font_family_declaration_value(&declaration) { continue }
  if rewritten != '' { rewritten += ' ' }
  rewritten += declaration + ';'
 }
 if rewritten != '' { rewritten += ' ' }
 rewritten = push_font_style(rewritten, family)
 return rewritten
}
pub fn (f &ElementFixup) rewrite_svg_style(e &Element) !Maybe[Element] {
 name := 'style'
 maybe_attr := e.attribute(&name)!
 if a := maybe_attr.value {
  style := a.value_normalized()!
  if rewritten := rewrite_background_style(&style, &f.background_css) {
   return Maybe[Element]{value: rewrite_attr(e, &name, &rewritten)!}
  }
 }
 return Maybe[Element]{}
}
pub fn (f &ElementFixup) rewrite_text_element(e &Element, fix_fill bool) !Element {
 if e.error_message != '' { return error(e.error_message) }
 mut attributes := []Attribute{}
 mut has_family := false
 mut has_style := false
 for a in e.attributes {
  if a.error_message != '' { return error(a.error_message) }
  name := a.local_name()
  match name {
   'fill' {
    if fix_fill {
     value := a.value_normalized()!
     if is_hardcoded_text_fill(&value) {
      attributes << Attribute{name: 'fill', value: f.text_color_css.clone()}
      continue
     }
    }
    attributes << a.clone()
   }
   'font-family' { has_family = true; attributes << Attribute{name: 'font-family', value: f.font_family_css.clone()} }
   'style' {
    has_style = true
    style := a.value_normalized()!
    replacement := rewrite_font_style(&style, &f.font_family_css) or { style.clone() }
    attributes << Attribute{name: 'style', value: replacement}
   }
   else { attributes << a.clone() }
  }
 }
 if !has_family { attributes << Attribute{name: 'font-family', value: f.font_family_css.clone()} }
 if !has_style { attributes << Attribute{name: 'style', value: font_style(&f.font_family_css)} }
 return Element{name: e.name.clone(), attributes: attributes}
}
pub fn (mut f ElementFixup) process_event(event Event) !Maybe[Event] {
 if event.kind in [.start, .empty] {
  match event.element.name {
   'svg' {
    if !f.svg_seen {
     f.svg_seen = true
     maybe_elem := f.rewrite_svg_style(&event.element)!
     if elem := maybe_elem.value { return Maybe[Event]{value: rewrap(&event, elem)} }
    }
   }
   'rect' {
    if is_bad_rect(&event.element)! {
     if event.kind == .start { f.skip_rect_depth = 1 }
     return Maybe[Event]{}
    }
   }
   'text', 'tspan' {
    elem := f.rewrite_text_element(&event.element, event.element.name == 'text')!
    return Maybe[Event]{value: rewrap(&event, elem)}
   }
   else {}
  }
 }
 return Maybe[Event]{value: event}
}
pub fn (mut f ElementFixup) next() ?XmlResult {
 for f.position < f.events.len {
  row := f.events[f.position].clone()
  f.position++
  if row.error_message != '' { return row }
  event := row.event or { continue }
  if f.skip_rect_depth > 0 {
   if event.kind == .start { f.skip_rect_depth++ }
   if event.kind == .end { f.skip_rect_depth-- }
   continue
  }
  result := f.process_event(event) or { return XmlResult{error_message: err.msg()} }
  if value := result.value { return XmlResult{event: value} }
 }
 return none
}
pub fn process(events []XmlResult, theme &Theme) ElementFixup {
 return ElementFixup{events: events, background_css: theme.background_css.clone(), text_color_css: theme.text_color_css.clone(), font_family_css: theme.font_family.clone()}
}
