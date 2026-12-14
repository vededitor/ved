// Zed crates/mermaid_render/src/postprocess/accent_colors/mindmap.rs
// @ 1ee5d079e0c70319134f3579db345be210b808bb.
module mermaidaccentcolors

import strconv

pub struct MindmapAccents {
mut:
	section_classes []string
	section_g_stack []AccentStackEntry
	nodes NodeTracker
	current_text_section ?int
}

pub fn new_mindmap() MindmapAccents { return MindmapAccents{} }

pub fn (mut state MindmapAccents) process_event(event Event) !Event {
	if event.kind == .start && event.element.name == 'g' {
		if is_foreign_object_fallback_group(&event.element)! {
			state.section_g_stack << no_accent()
			return event
		}
		section := state.parse_section_class(&event.element, 'class')!
		if idx := section.index {
			mut tracks := false
			if translation := parse_translate(&event.element) {
				state.nodes.start_node(translation.x, translation.y, 0.0, idx)
				tracks = true
			}
			state.section_g_stack << accent(idx, tracks)
		} else {
			state.section_g_stack << no_accent()
		}
		return event
	}
	if event.kind == .end && event.element.name == 'g' {
		if state.section_g_stack.len > 0 {
			entry := state.section_g_stack.pop()
			if entry.tracks_node() { state.nodes.maybe_finish_node() }
		}
		return event
	}
	if event.kind == .start || event.kind == .empty {
		name := &event.element.name
		if *name in ['path', 'rect', 'circle', 'polygon', 'ellipse'] {
			if *name == 'path' { state.nodes.update_half_height(&event.element) }
			return event
		}
		if *name == 'text' || *name == 'tspan' {
			section := state.parse_section_class(&event.element, 'data-merman-source-classes')!
			mut section_idx := section.index
			if section_idx == none { section_idx = state.current_section_accent() }
			if section_idx == none && *name == 'text' { section_idx = state.nodes.lookup_accent(&event.element) }
			if *name == 'text' { state.current_text_section = section_idx }
			idx := section_idx or { state.current_text_section or { return event } }
			if class_name := state.section_class_name(idx) {
				return add_to_event(&event, &event.element, &class_name)!
			}
			return event
		}
	}
	if event.kind == .end && event.element.name == 'text' {
		state.current_text_section = none
	}
	return event
}

struct SectionIndex {
	index ?int
}

fn (mut state MindmapAccents) parse_section_class(element &Element, attribute string) !SectionIndex {
	attr := element.attribute(attribute)!
	if !attr.present { return SectionIndex{} }
	class := normalize_attribute(&attr.raw)!
	tokens := unicode_fields(&class)
	is_root := 'section-root' in tokens
	for token in tokens {
		if !token.starts_with('section-') { continue }
		rest := token['section-'.len..]
		mut valid := rest == '-1'
		if !valid {
			if _ := strconv.parse_uint(rest, 10, 32) { valid = true }
		}
		if valid {
			name := if is_root { 'section-root section--1'.to_owned() } else { 'section-${rest}' }
			index := state.section_classes.len
			state.section_classes << name
			return SectionIndex{index: index}
		}
	}
	return SectionIndex{}
}

fn (state &MindmapAccents) current_section_accent() ?int {
	return current_stack_accent(&state.section_g_stack)
}

fn (state &MindmapAccents) section_class_name(idx int) ?string {
	if idx < 0 || idx >= state.section_classes.len { return none }
	// An independent copy crosses the mutable event-processor boundary.
	return state.section_classes[idx].clone()
}

fn process_mindmap(mut state HandlerState, event Event) !Event {
	return state.mindmap.process_event(event)
}
