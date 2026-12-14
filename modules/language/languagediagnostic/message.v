// SPDX-License-Identifier: GPL-3.0-or-later
module languagediagnostic

import json2
import sync.arc

pub enum MarkupKind {
	plaintext
	markdown
}

pub struct MarkupContent implements IClone {
pub:
	kind MarkupKind
	value string
}

enum Rendering {
	plain
	adapter_markdown
	lsp_markup
}

/// A diagnostic's display text together with the information needed to render it and
/// round-trip server-provided markup.
///
/// The text is shared so large Markdown messages do not need separate owned copies for
/// display and LSP requests.
pub struct DiagnosticMessage {
	text arc.Arc[string] @[required]
	rendering Rendering
	markup_kind MarkupKind
	render_text arc.Arc[string] @[required]
	/// Kept only when trimming changes the display text.
	has_untrimmed bool
}

pub struct BorrowedMarkup['a] {
pub:
	kind MarkupKind
	value &'a string
}

pub type LspMessage = string | MarkupContent

pub fn plain(text string) DiagnosticMessage {
	return from_shared(arc.new(text))
}

pub fn from_shared(text arc.Arc[string]) DiagnosticMessage {
	return DiagnosticMessage{text: text.clone(), render_text: text}
}

pub fn from_string(text string) DiagnosticMessage { return plain(text) }

pub fn from_borrowed(text &string) DiagnosticMessage { return plain(text.clone()) }

pub fn plain_with_adapter_markdown(text string, markdown ?string) DiagnosticMessage {
	owner := arc.new(text)
	if md := markdown {
		return DiagnosticMessage{
			text: owner.clone()
			rendering: .adapter_markdown
			render_text: if md == *owner.get() { owner.clone() } else { arc.new(md) }
		}
	}
	return from_shared(owner)
}

pub fn from_lsp_markup(markup &MarkupContent) DiagnosticMessage {
	trimmed := trim_unicode(&markup.value)
	owner := arc.new(trimmed)
	return DiagnosticMessage{
		text: owner.clone()
		rendering: .lsp_markup
		markup_kind: markup.kind
		render_text: if *owner.get() == markup.value { owner.clone() } else { arc.new(markup.value.clone()) }
		has_untrimmed: *owner.get() != markup.value
	}
}

// Rust str::trim uses Unicode White_Space, including NEL and non-breaking spaces.
fn whitespace(r rune) bool {
	return r in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680), rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (r >= 0x2000 && r <= 0x200a)
}

fn trim_unicode(value &string) string {
	runes := value.runes()
	mut first := 0
	mut last := runes.len
	for first < last && whitespace(runes[first]) { first++ }
	for last > first && whitespace(runes[last - 1]) { last-- }
	return runes[first..last].string()
}

pub fn (message &DiagnosticMessage) clone() DiagnosticMessage {
	return DiagnosticMessage{
		text: message.text.clone()
		rendering: message.rendering
		markup_kind: message.markup_kind
		render_text: message.render_text.clone()
		has_untrimmed: message.has_untrimmed
	}
}

pub fn (message &'a DiagnosticMessage) as_str['a]() &'a string { return message.text.get() }

pub fn (message &'a DiagnosticMessage) as_shared_string['a]() &'a arc.Arc[string] { return &message.text }

pub fn (message &'a DiagnosticMessage) as_ref['a]() &'a string { return message.as_str() }

pub fn (message &DiagnosticMessage) str() string { return message.as_str().clone() }

pub fn (message &'a DiagnosticMessage) markdown['a]() ?&'a string {
	if message.rendering == .adapter_markdown {
		return message.render_text.get()
	}
	if message.rendering == .lsp_markup && message.markup_kind == .markdown {
		return message.render_text.get()
	}
	return none
}

pub fn (message &'a DiagnosticMessage) lsp_markup['a]() ?BorrowedMarkup['a] {
	if message.rendering != .lsp_markup { return none }
	return BorrowedMarkup['a]{kind: message.markup_kind, value: message.render_text.get()}
}

pub fn (message &DiagnosticMessage) has_lsp_markup() bool { return message.rendering == .lsp_markup }

pub fn (message &DiagnosticMessage) rendered_eq(other &DiagnosticMessage) bool {
	if *message.as_str() != *other.as_str() { return false }
	if a := message.markdown() {
		if b := other.markdown() { return *a == *b }
		return false
	}
	return other.markdown() == none
}

pub fn (message &DiagnosticMessage) to_lsp_message() LspMessage {
	if markup := message.lsp_markup() {
		return MarkupContent{kind: markup.kind, value: markup.value.clone()}
	}
	return message.as_str().clone()
}

pub fn default_message() DiagnosticMessage { return plain('') }

struct WireMarkup {
	kind string @[required]
	value string @[required]
}

struct WireMessage {
	message string @[required]
	markdown ?string @[json_null]
	lsp_markup ?WireMarkup @[json_null]
}

pub fn (message &DiagnosticMessage) serialize() string {
	wire := WireMessage{
		message: message.as_str().clone()
		markdown: if md := message.markdown() { md.clone() } else { none }
		lsp_markup: if markup := message.lsp_markup() {
			WireMarkup{kind: markup.kind.str(), value: markup.value.clone()}
		} else { none }
	}
	return json2.encode(wire)
}

pub fn deserialize(encoded &string) !DiagnosticMessage {
	wire := json2.decode[WireMessage](*encoded)!
	if markup := wire.lsp_markup {
		kind := match markup.kind {
			'markdown' { MarkupKind.markdown }
			'plaintext' { MarkupKind.plaintext }
			else { return error('invalid LSP markup kind: ${markup.kind}') }
		}
		return message_from_wire(wire.message.clone(), markup.value.clone(), kind)
	}
	return plain_with_adapter_markdown(wire.message.clone(), if md := wire.markdown { md.clone() } else { none })
}

// Keep ownership acquisition outside the fallible deserializer's branch.
fn message_from_wire(display string, original string, kind MarkupKind) DiagnosticMessage {
	owner := arc.new(display)
	changed := original != *owner.get()
	return DiagnosticMessage{
		text: owner.clone()
		rendering: .lsp_markup
		markup_kind: kind
		render_text: if original == *owner.get() { owner.clone() } else { arc.new(original) }
		has_untrimmed: changed
	}
}
