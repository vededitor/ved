// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/inspector_ui/src/div_inspector.rs.
module divinspector

import encoding.utf8

struct NameRange {
 name string
 range ?Range
}

pub fn is_not_identifier_char(value rune) bool {
 return !utf8.is_letter(value) && !utf8.is_number(value) && value != `_`
}

fn split_names(text &string) []NameRange {
 mut result := []NameRange{}
 mut offset := 0
 mut start := -1
 for character in text.runes() {
  width := character.length_in_bytes()
  if is_not_identifier_char(character) {
   if start >= 0 { result << NameRange{name: (*text)[start..offset], range: Range{start: start, end: offset}} }
   start = -1
  } else if start < 0 { start = offset }
  offset += width
 }
 if start >= 0 { result << NameRange{name: (*text)[start..offset], range: Range{start: start, end: offset}} }
 return result
}

pub fn guess_rust_code_from_style(goal &Style, catalog &MethodCatalog) (string, Style) {
 mut code := 'fn build() -> Div {\n    div()'.to_owned()
 mut style := Style{}
 for method in catalog.methods {
  if !goal.is_superset_of(&method.default_style) { continue }
  before := style.clone()
  style = method.invoke(&style)
  if !before.equal(&style) { code += '\n        .${method.name}()' }
 }
 code += '\n}'
 return code, style
}

pub struct Completion {
pub:
 replace_range Range
 new_text string
 label string
 documentation ?string
 source string = 'custom'
 documentation_kind string = 'multi_line_markdown'
 match_start ?int
 snippet_deduplication_key ?string
 icon_path ?string
 icon_color ?string
 insert_text_mode ?string
 confirm ?string
 group ?string
}
pub struct CompletionResponse {
pub:
 completions []Completion
 is_incomplete bool
 display_options string = 'default'
}

pub struct RustStyleCompletionProvider {
 inspector WeakEntity @[required]
}

pub fn new_completion_provider(inspector &DivInspector) RustStyleCompletionProvider {
 return RustStyleCompletionProvider{inspector: inspector.downgrade()}
}

pub fn (provider &RustStyleCompletionProvider) completions(snapshot &string, position int, mut inspector DivInspector) []CompletionResponse {
 range := completion_replace_range(snapshot, position) or { return []CompletionResponse{} }
 mut owner := provider.inspector.upgrade() or { return []CompletionResponse{} }
 defer { owner.release() }
 if owner.id() != inspector.identity.id() { return []CompletionResponse{} }
 inspector.rust_completion_replace_range = range
 mut completions := []Completion{}
 for method in inspector.catalog.get().methods {
  mut documentation := ?string(none)
  if value := method.documentation { documentation = value.clone() }
  completions << Completion{replace_range: range, new_text: '.${method.name}()', label: method.name.clone(), documentation: documentation}
 }
 return [CompletionResponse{completions: completions}]
}

pub fn (provider &RustStyleCompletionProvider) is_completion_trigger(snapshot &string, position int) bool {
 return completion_replace_range(snapshot, position) != none
}

pub struct DeferredSelection {
 inspector WeakEntity @[required]
 completion ?string
}

pub fn (provider &RustStyleCompletionProvider) selection_changed(selected ?string) DeferredSelection {
 return DeferredSelection{inspector: provider.inspector.clone(), completion: selected}
}

pub fn (deferred DeferredSelection) run(mut inspector DivInspector, codec &StyleCodec, mut host Host) bool {
 mut owner := deferred.inspector.upgrade() or { return false }
 defer { owner.release() }
 if owner.id() != inspector.identity.id() { return false }
 inspector.handle_rust_completion_selection_change(deferred.completion, codec, mut host)
 return true
}

pub fn (provider &RustStyleCompletionProvider) sort_completions() bool { return false }

pub fn completion_replace_range(snapshot &string, offset int) ?Range {
 if offset < 0 || offset > snapshot.len { return none }
 mut line_start := offset
 for line_start > 0 && (*snapshot)[line_start - 1] != `\n` { line_start-- }
 mut line_end := offset
 for line_end < snapshot.len && (*snapshot)[line_end] != `\n` { line_end++ }
 if line_start == line_end { return none }
 before := (*snapshot)[line_start..offset]
 after := (*snapshot)[offset..line_end]
 mut start := 0
 mut byte_offset := 0
 for character in before.runes() {
  if is_not_identifier_char(character) && character != `.` { start = byte_offset + 1 }
  byte_offset += character.length_in_bytes()
 }
 mut end := line_end - line_start
 byte_offset = 0
 for character in after.runes() {
  if is_not_identifier_char(character) && character != `(` && character != `)` { end = byte_offset }
  byte_offset += character.length_in_bytes()
 }
 // Preserve the source's rfind-on-suffix offsets (there is no cursor offset
 // added to end). This observable behavior is covered by a regression.
 if end <= start { return none }
 return Range{start: line_start + start, end: line_start + end}
}
