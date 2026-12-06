module mermaidaccentcolors

pub enum DiagramType {
	flowchart
	mindmap
	class_diagram
	state_diagram
	sequence_diagram
	unhandled
}

pub fn detect_diagram_type(element &Element) DiagramType {
	attr := element.attribute('class') or { return .sequence_diagram }
	if !attr.present { return .sequence_diagram }
	class := normalize_attribute(&attr.raw) or { return .sequence_diagram }
	for token in unicode_fields(&class) {
		match token {
			'flowchart' { return .flowchart }
			'mindmap', 'mindmapDiagram' { return .mindmap }
			'classDiagram' { return .class_diagram }
			'statediagram' { return .state_diagram }
			'journey' { return .unhandled }
			else {}
		}
	}
	return .sequence_diagram
}

pub struct MermaidTheme implements IClone {
pub:
	accent_colors []string
}

// External sibling handler state is owned by this iterator and is passed only
// through an exclusive mut borrow to the chosen handler callback.
pub struct HandlerState {
pub:
	diagram      DiagramType
	accent_count int
pub mut:
	tracker  NodeTracker
	stack    []AccentStackEntry
	counters map[string]int
}

pub type ProcessEvent = fn (mut HandlerState, Event) !Event

pub struct HandlerAdapters {
pub:
	class_diagram ProcessEvent = missing_class_diagram
	mindmap       ProcessEvent = missing_mindmap
	sequence      ProcessEvent = missing_sequence
}

fn missing_class_diagram(mut state HandlerState, event Event) !Event {
	return error('class_diagram::ClassDiagramAccents adapter is not connected (${state.diagram}, ${event.element.name})')
}

fn missing_mindmap(mut state HandlerState, event Event) !Event {
	return error('mindmap::MindmapAccents adapter is not connected (${state.diagram}, ${event.element.name})')
}

fn missing_sequence(mut state HandlerState, event Event) !Event {
	return error('sequence_diagram::SequenceDiagramAccents adapter is not connected (${state.diagram}, ${event.element.name})')
}

/// Different diagrams require different state when computing accent colors.
enum HandlerKind {
	/// Before we have identified the diagram type
	pending
	/// Diagram type doesn't require injecting classes.
	passthrough
	class_diagram
	mindmap
	sequence
}

pub struct AccentColors {
	theme    MermaidTheme
	adapters HandlerAdapters
mut:
	inner              EventSource
	handler            HandlerKind
	state              HandlerState
	in_legend          bool
	legend_color_idx   int
	in_plot            bool
	plot_depth         int
	plot_path_done     bool
	pie_color_idx      int
	quadrant_point_idx int
}

pub fn (mut iterator AccentColors) process_chart_colors(event Event) !Event {
	is_open := event.kind == .start || event.kind == .empty
	if is_open && event.element.name == 'g' {
		is_start := event.kind == .start
		// Only a real opening tag increases nesting depth. Self-closing `<g/>`
		// elements have no matching `</g>`, so counting them would leave
		// `plot_depth` permanently inflated and `in_plot` stuck on.
		if iterator.in_plot && is_start { iterator.plot_depth++ }
		attr := event.element.attribute('class')!
		if attr.present {
			class := normalize_attribute(&attr.raw)!
			if class == 'plot' {
				if is_start && !iterator.in_plot {
					iterator.in_plot = true
					iterator.plot_depth = 1
					iterator.plot_path_done = false
				}
			} else if class == 'legend' {
				iterator.in_legend = true
			} else if class == 'data-point' {
				count := iterator.theme.accent_colors.len
				if count > 0 {
					index := iterator.quadrant_point_idx % count
					iterator.quadrant_point_idx++
					name := accent_class_name(index)
					return add_to_event(&event, &event.element, &name)
				}
			}
		}
		return event
	}
	if event.kind == .end && event.element.name == 'g' {
		if iterator.in_plot {
			if iterator.plot_depth > 0 { iterator.plot_depth-- }
			if iterator.plot_depth == 0 { iterator.in_plot = false }
		}
		return event
	}
	if is_open && event.element.name == 'rect' {
		if iterator.in_legend && iterator.legend_color_idx < 8 {
			name := chart_color_class_name(iterator.legend_color_idx)
			iterator.legend_color_idx++
			iterator.in_legend = false
			return add_to_event(&event, &event.element, &name)
		} else if iterator.in_plot {
			name := chart_color_class_name(0)
			return add_to_event(&event, &event.element, &name)
		}
		return event
	}
	if is_open && event.element.name == 'path' {
		attr := event.element.attribute('class')!
		mut class := ''
		if attr.present { class = normalize_attribute(&attr.raw)! }
		if attr.present && class == 'pieCircle' {
			name := chart_color_class_name(iterator.pie_color_idx % 8)
			iterator.pie_color_idx++
			return add_to_event(&event, &event.element, &name)
		}
		if iterator.in_plot && !iterator.plot_path_done {
			stroke := event.element.attribute('stroke')!
			if stroke.present {
				iterator.plot_path_done = true
				name := chart_color_class_name(1)
				return add_to_event(&event, &event.element, &name)
			}
		}
		return event
	}
	return event
}

fn (mut iterator AccentColors) dispatch(event Event) !Event {
	match iterator.handler {
		.class_diagram { return iterator.adapters.class_diagram(mut iterator.state, event) }
		.mindmap { return iterator.adapters.mindmap(mut iterator.state, event) }
		.sequence { return iterator.adapters.sequence(mut iterator.state, event) }
		.pending, .passthrough { return event }
	}
}

pub fn (mut iterator AccentColors) next() ?EventItem {
	item := iterator.inner.next() or { return none }
	if item.error_text != none { return item }
	event := item.event
	if iterator.handler == .pending && (event.kind == .start || event.kind == .empty) && event.element.name == 'svg' {
		diagram := detect_diagram_type(&event.element)
		iterator.state = HandlerState{ diagram: diagram, accent_count: iterator.theme.accent_colors.len }
		iterator.handler = match diagram {
			.flowchart, .class_diagram, .state_diagram { HandlerKind.class_diagram }
			.mindmap { HandlerKind.mindmap }
			.sequence_diagram { HandlerKind.sequence }
			.unhandled { HandlerKind.passthrough }
		}
	}
	dispatched := iterator.dispatch(event) or { return EventItem{ error_text: err.msg() } }
	processed := iterator.process_chart_colors(dispatched) or { return EventItem{ error_text: err.msg() } }
	return EventItem{ event: processed }
}

pub fn process(events EventSource, theme &MermaidTheme) AccentColors {
	return process_with_handlers(events, theme, HandlerAdapters{})
}

pub fn process_with_handlers(events EventSource, theme &MermaidTheme, adapters HandlerAdapters) AccentColors {
	return AccentColors{ inner: events, theme: theme.clone(), adapters: adapters }
}
