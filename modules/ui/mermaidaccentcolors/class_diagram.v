// Zed crates/mermaid_render/src/postprocess/accent_colors/class_diagram.rs.
module mermaidaccentcolors
struct LabelAccent { index ?int }
pub struct ClassDiagramAccents {
mut:
	accent_count int
	accent_g_stack []AccentStackEntry
	node_counter int
	nodes NodeTracker
	current_text_accent ?int
	label_accents map[string]LabelAccent
	label_definition_depth ?int
}
pub fn new_class_diagram(accent_count int) ClassDiagramAccents {return ClassDiagramAccents{accent_count:accent_count}}
pub fn (mut s ClassDiagramAccents) process_event(event Event) !Event {
	if s.accent_count==0 {return event}
	if event.kind==.start && event.element.name=='g' {
		if is_foreign_object_fallback_group(&event.element)! {s.accent_g_stack << no_accent();return event}
		id:=event.element.attribute('id')!
		if id.present {
			key:=normalize_attribute(&id.raw)!
			if key in s.label_accents {
				idx:=s.label_accents[key].index
				s.label_accents.delete(key)
				if value:=idx {s.accent_g_stack << accent(value,false)} else {s.accent_g_stack << no_accent()}
				s.label_definition_depth=s.accent_g_stack.len
				return event
			}
		}
		attr:=event.element.attribute('class')!
		mut is_node:=false
		if attr.present {
			class:=normalize_attribute(&attr.raw)!
			tokens:=unicode_fields(&class)
			is_node='node' in tokens || 'stateGroup' in tokens
		}
		if is_node {
			idx:=s.node_counter%s.accent_count
			s.node_counter++
			mut tracks:=false
			if t:=parse_translate(&event.element) {s.nodes.start_node(t.x,t.y,30,idx);tracks=true}
			s.accent_g_stack << accent(idx,tracks)
			name:=accent_class_name(idx)
			return add_to_event(&event,&event.element,&name)
		}
		s.accent_g_stack << no_accent()
		return event
	}
	if event.kind==.end && event.element.name=='g' {
		if depth:=s.label_definition_depth {if depth==s.accent_g_stack.len {s.label_definition_depth=none}}
		if s.accent_g_stack.len>0 {entry:=s.accent_g_stack.pop();if entry.tracks_node() {s.nodes.maybe_finish_node()}}
		return event
	}
	if event.kind==.start || event.kind==.empty {
		name:=&event.element.name
		if *name=='use' {
			href:=event.element.attribute('href')!
			if href.present {
				value:=normalize_attribute(&href.raw)!
				if value.starts_with('#') {s.label_accents[value[1..]]=LabelAccent{index:current_stack_accent(&s.accent_g_stack)}}
			}
		} else if *name in ['rect','path','circle','polygon','ellipse'] {
			if *name=='path' {s.nodes.update_half_height(&event.element)}
		} else if *name in ['text','tspan'] {
			is_text:=*name=='text'
			mut idx:=s.current_text_accent
			if is_text {
				if s.label_definition_depth!=none {idx=current_stack_accent(&s.accent_g_stack)}
				else {idx=s.nodes.lookup_accent(&event.element);if idx==none {idx=current_stack_accent(&s.accent_g_stack)}}
			}
			if value:=idx {
				if is_text && event.kind==.start {s.current_text_accent=value}
				class:=accent_class_name(value)
				return add_to_event(&event,&event.element,&class)
			}
		}
	} else if event.kind==.end && event.element.name=='text' {s.current_text_accent=none}
	return event
}
fn process_class_diagram(mut state HandlerState,event Event) !Event {
	state.class_diagram.accent_count=state.accent_count
	return state.class_diagram.process_event(event)
}
