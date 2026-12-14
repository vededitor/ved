//! Builds a theme-aware CSS stylesheet and appends it into the SVG's `<style>`
//! element. All selectors are scoped to the SVG's `id` to prevent leaking.
//!
//! ```xml
//! <!-- before -->
//! <style>.node rect { fill: white; }</style>
//!
//! <!-- after -->
//! <style>.node rect { fill: white; }
//! #mermaid-1 .node rect { fill: #89b4fa !important; }
//! /* ... theme rules ... */
//! </style>
//! ```

// SPDX-License-Identifier: GPL-3.0-or-later
module mermaidcss

import encoding.utf8
import modules.ui.mermaidaccentcolors as xml

// The existing XML boundary acquires borrowed parser bytes as owned events.
// This iterator consumes its source and transfers pending events to the caller.
pub struct InjectCss {
mut:
	inner xml.EventSource
	// A single owned slot implements mem::take without aliasing string storage.
	css_slot []string
	in_style bool
	injected bool
	pending []xml.Event
}

pub fn (mut iterator InjectCss) next() ?xml.EventItem {
	if iterator.pending.len > 0 {
		return xml.EventItem{event: iterator.pending.pop_left()}
	}
	item := iterator.inner.next() or { return none }
	if item.error_text != none { return item }
	event := item.event
	if event.kind == .start && event.element.name == 'style' {
		iterator.in_style = true
		return xml.EventItem{event: event}
	}
	if event.kind == .end && event.element.name == 'style' {
		iterator.in_style = false
		if !iterator.injected {
			iterator.injected = true
			css := iterator.css_slot.pop()
			iterator.css_slot << ''.to_owned()
			iterator.pending << xml.Event{kind: .text, text: css}
			iterator.pending << event
			return xml.EventItem{event: iterator.pending.pop_left()}
		}
		return xml.EventItem{event: event}
	}
	if event.kind == .text && iterator.in_style {
		iterator.injected = true
		if !utf8.validate_str(event.text) {
			return xml.EventItem{error_text: 'invalid UTF-8 in style text'}
		}
		combined := event.text + iterator.css_slot[0]
		return xml.EventItem{event: xml.Event{kind: .text, text: combined}}
	}
	return xml.EventItem{event: event}
}

pub fn process(events xml.EventSource, theme &MermaidTheme, svg_id &string, adapters ColorAdapters) InjectCss {
	return InjectCss{inner: events, css_slot: [build_injected_css(theme, svg_id, adapters)]}
}

// This entry point accepts a stylesheet already scoped and owned by its caller.
pub fn inject_stylesheet(events xml.EventSource, stylesheet string) InjectCss {
	return InjectCss{inner: events, css_slot: [stylesheet]}
}
