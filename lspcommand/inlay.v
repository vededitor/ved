// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

pub enum HintKind { type_hint parameter }
pub enum LabelKind { text parts }
pub enum ResolveKind { resolved can_resolve resolving }
pub struct Tooltip implements IClone {
pub mut:
	is_markup bool
	content Markup
}
pub struct LspLabelPart implements IClone {
pub mut:
	value string
	tooltip ?Tooltip
	location ?LspLocation
	command ?LspAction
}
pub struct LspInlayLabel implements IClone {
pub mut:
	kind LabelKind
	text string
	parts []LspLabelPart
}
pub struct ServerLocation implements IClone { pub mut: server_id u64 location LspLocation }
pub struct ServerCommand implements IClone { pub mut: server_id u64 command LspAction }
pub struct InlayLabelPart implements IClone {
pub mut:
	value string
	tooltip ?Tooltip
	location ?ServerLocation
	command ?ServerCommand
}
pub struct InlayLabel implements IClone {
pub mut:
	kind LabelKind
	text string
	parts []InlayLabelPart
}
pub struct LspInlayHint implements IClone {
pub mut:
	position Point
	kind ?int
	label LspInlayLabel
	text_edits ?[]TextEdit
	padding_left ?bool
	padding_right ?bool
	tooltip ?Tooltip
	data ?JsonData
}
pub struct InlayHintTextEdits implements IClone { pub mut: edits []AnchoredEdit buffer_version Version }
pub struct ResolveState implements IClone { pub mut: kind ResolveKind server_id u64 data ?JsonData }
pub struct InlayHint implements IClone {
pub mut:
	position Anchor
	kind ?HintKind
	label InlayLabel
	text_edits ?InlayHintTextEdits
	padding_left bool
	padding_right bool
	tooltip ?Tooltip
	resolve_state ResolveState
}
pub struct ProtoInlayEdit implements IClone { pub mut: range ?ProtoAnchorRange new_text string }
pub struct ProtoInlayEdits implements IClone { pub mut: edits []ProtoInlayEdit buffer_version Version }
pub struct ProtoTooltip implements IClone { pub mut: has_content bool = true is_markup bool is_markdown bool value string }
pub struct ProtoInlayPart implements IClone {
pub mut:
	value string
	tooltip ?ProtoTooltip
	location_url ?string
	location_start ?Point
	location_end ?Point
	server_id ?u64
	command ?ProtoCodeAction
}
pub struct ProtoInlayLabel implements IClone { pub mut: has_content bool = true kind LabelKind text string parts []ProtoInlayPart }
pub struct ProtoLspResolveState implements IClone { pub mut: server_id u64 value ?string }
pub struct ProtoResolveState implements IClone { pub mut: state int lsp ?ProtoLspResolveState }
pub struct ProtoInlayHint implements IClone {
pub mut:
	position ?Anchor
	label ?ProtoInlayLabel
	text_edits ?ProtoInlayEdits
	padding_left bool
	padding_right bool
	kind ?string
	tooltip ?ProtoTooltip
	resolve_state ?ProtoResolveState
}

pub fn project_hint_kind(kind ?int) ?HintKind {
	if value := kind { if value == 1 { return .type_hint }; if value == 2 { return .parameter } }
	return none
}
pub fn (kind HintKind) name() string { return if kind == .type_hint { 'type' } else { 'parameter' } }
pub fn hint_kind_from_name(name &string) ?HintKind { if *name == 'type' { return .type_hint }; if *name == 'parameter' { return .parameter }; return none }
// Unknown hint kinds use asymmetric padding first, then surrounding-word
// attachment. This preserves prefix lifetime hints and suffix closing braces.
pub fn hint_position_and_bias(hint &LspInlayHint, snapshot &Snapshot) !(Point, Bias) {
	position := snapshot.clip_point(hint.position, .left)
	if kind := project_hint_kind(hint.kind) { return position, if kind == .type_hint { Bias.right } else { Bias.left } }
	left := hint.padding_left or { false }
	right := hint.padding_right or { false }
	if left && !right { return position, .right }
	if !left && right { return position, .left }
	offset := snapshot.offset_for_point(position, .left)
	range, _ := snapshot.surrounding_word(snapshot, offset, false)!
	return position, if range.start < offset { Bias.right } else { Bias.left }
}
pub fn lsp_inlay_label_to_project(label LspInlayLabel, server_id u64) InlayLabel {
	mut parts := []InlayLabelPart{}
	for part in label.parts {
		mut location := ?ServerLocation(none)
		mut command := ?ServerCommand(none)
		if value := part.location { location = ServerLocation{server_id: server_id, location: value.clone()} }
		if value := part.command { command = ServerCommand{server_id: server_id, command: value.clone()} }
		parts << InlayLabelPart{value: part.value.clone(), tooltip: part.tooltip, location: location, command: command}
	}
	return InlayLabel{kind: label.kind, text: label.text, parts: parts}
}
pub fn lsp_to_project_hint(hint LspInlayHint, position Anchor, snapshot &Snapshot, server_id u64, resolve_state ResolveState, force_no_type_left_padding bool) !InlayHint {
	kind := project_hint_kind(hint.kind)
	mut converted_edits := ?InlayHintTextEdits(none)
	if input_edits := hint.text_edits {
		mut edits := []TextEdit{}
		for edit in input_edits {
			start := snapshot.clip_point(edit.range.start, .left)
			end := snapshot.clip_point(edit.range.end, .left)
			if !start.less_equal(end) { return error('invalid inlay hint text edit range') }
			edits << TextEdit{range: PointRange{start: start, end: end}, new_text: edit.new_text.clone()}
		}
		edits.sort_with_compare(fn (a &TextEdit, b &TextEdit) int { if a.range.start != b.range.start { return if a.range.start.less(b.range.start) { -1 } else { 1 } }; if a.range.end == b.range.end { return 0 }; return if a.range.end.less(b.range.end) { -1 } else { 1 } })
		mut merged := []TextEdit{}
		for edit in edits {
			if merged.len > 0 {
				last := merged.len - 1
				if edit.range.start.less(merged[last].range.end) { return error('overlapping inlay hint text edits') }
				if merged[last].range.end == edit.range.start {
					merged[last] = TextEdit{range: PointRange{start: merged[last].range.start, end: edit.range.end}, new_text: merged[last].new_text + edit.new_text}
					continue
				}
			}
			merged << edit
		}
		mut anchored := []AnchoredEdit{}
		for edit in merged {
			start := snapshot.anchor_after(edit.range.start)
			end := if edit.range.is_empty() { start } else { snapshot.anchor_before(edit.range.end) }
			anchored << AnchoredEdit{range: AnchorRange{start: start, end: end}, new_text: normalize_line_endings(&edit.new_text)}
		}
		converted_edits = InlayHintTextEdits{edits: anchored, buffer_version: snapshot.version.clone()}
	}
	mut padding_left := hint.padding_left or { false }
	if value := kind { if force_no_type_left_padding && value == .type_hint { padding_left = false } }
	return InlayHint{position: position, kind: kind, label: lsp_inlay_label_to_project(hint.label, server_id), text_edits: converted_edits, padding_left: padding_left, padding_right: hint.padding_right or { false }, tooltip: hint.tooltip, resolve_state: resolve_state}
}
pub fn wait_for_hints_version(hints []ProtoInlayHint, version &Version, buffer &BufferHandle, host &Host) !BufferHandle {
	mut required := version.clone()
	for hint in hints { if edits := hint.text_edits { required.join(&edits.buffer_version) } }
	return host.wait_version(buffer, &required)!
}
fn tooltip_to_proto(tooltip &Tooltip) ProtoTooltip { return ProtoTooltip{is_markup: tooltip.is_markup, is_markdown: tooltip.content.kind == .markdown, value: tooltip.content.value.clone()} }
fn tooltip_from_proto(tooltip &ProtoTooltip) Tooltip { return Tooltip{is_markup: tooltip.is_markup, content: Markup{kind: if tooltip.is_markdown { MarkupKind.markdown } else { MarkupKind.plain_text }, value: tooltip.value.clone()}} }
pub fn project_to_proto_hint(hint InlayHint, host &Host) !ProtoInlayHint {
	adapter := host.adapters()
	mut resolve := ProtoResolveState{state: int(hint.resolve_state.kind)}
	if hint.resolve_state.kind == .can_resolve {
		mut value := ?string(none)
		if data := hint.resolve_state.data { value = data.encoded.clone() }
		resolve.lsp = ProtoLspResolveState{server_id: hint.resolve_state.server_id, value: value}
	}
	mut text_edits := ?ProtoInlayEdits(none)
	if input := hint.text_edits {
		mut edits := []ProtoInlayEdit{}
		for edit in input.edits { edits << ProtoInlayEdit{range: serialize_anchor_range(edit.range), new_text: edit.new_text.clone()} }
		text_edits = ProtoInlayEdits{edits: edits, buffer_version: input.buffer_version.clone()}
	}
	mut parts := []ProtoInlayPart{}
	for part in hint.label.parts {
		mut result := ProtoInlayPart{value: part.value.clone()}
		if tooltip := part.tooltip { result.tooltip = tooltip_to_proto(&tooltip) }
		if location := part.location { result.location_url = location.location.uri.clone(); result.location_start = location.location.range.start; result.location_end = location.location.range.end; result.server_id = location.server_id }
		if command := part.command {
			action := CodeAction{server_id: command.server_id, range: AnchorRange{start: hint.position, end: hint.position}, action: command.command.clone(), resolved: true}
			result.command = adapter.serialize_code_action(adapter.id, &action)!
		}
		parts << result
	}
	mut tooltip := ?ProtoTooltip(none)
	if value := hint.tooltip { tooltip = tooltip_to_proto(&value) }
	mut kind := ?string(none)
	if value := hint.kind { kind = value.name() }
	return ProtoInlayHint{position: hint.position, label: ProtoInlayLabel{kind: hint.label.kind, text: hint.label.text, parts: parts}, text_edits: text_edits, padding_left: hint.padding_left, padding_right: hint.padding_right, kind: kind, tooltip: tooltip, resolve_state: resolve}
}
pub fn proto_to_project_hint(hint ProtoInlayHint, host &Host) !InlayHint {
	adapter := host.adapters()
	resolve := if value := hint.resolve_state { value.clone() } else { panic('incorrect proto inlay hint message: no resolve state') }
	mut resolve_state := ResolveState{}
	if resolve.state !in [0, 1, 2] { return error('Unexpected resolve state ${resolve.state} for hint') }
	resolve_state.kind = if resolve.state == 1 { ResolveKind.can_resolve } else if resolve.state == 2 { ResolveKind.resolving } else { ResolveKind.resolved }
	// Parse even an unused LSP state as the Rust conversion does.
	if lsp := resolve.lsp {
		resolve_state.server_id = lsp.server_id
		if value := lsp.value { data := json_data(value.clone())!; if value.trim_space() != 'null' { resolve_state.data = data } }
	} else if resolve.state == 1 { return error('No lsp resolve data for the hint that can be resolved') }
	if resolve.state != 1 { resolve_state.server_id = 0; resolve_state.data = none }
	mut text_edits := ?InlayHintTextEdits(none)
	if input := hint.text_edits {
		mut edits := []AnchoredEdit{}
		for edit in input.edits { range := edit.range or { return error('missing inlay hint text edit range') }; edits << AnchoredEdit{range: deserialize_anchor_range(range)!, new_text: edit.new_text.clone()} }
		text_edits = InlayHintTextEdits{edits: edits, buffer_version: input.buffer_version.clone()}
	}
	position := required_anchor(hint.position, 'invalid position')!
	label := hint.label or { return error('missing label') }
	if !label.has_content { return error('missing label') }
	mut parts := []InlayLabelPart{}
	for part in label.parts {
		mut result := InlayLabelPart{value: part.value.clone()}
		if tooltip := part.tooltip { result.tooltip = if tooltip.has_content { tooltip_from_proto(&tooltip) } else { Tooltip{} } }
		if uri := part.location_url {
			if start := part.location_start { if end := part.location_end { if server_id := part.server_id {
				validate_uri(&uri)!
				result.location = ServerLocation{server_id: server_id, location: LspLocation{uri: uri.clone(), range: PointRange{start: start, end: end}}}
			} } }
		}
		if command := part.command {
			action := adapter.deserialize_code_action(adapter.id, &command)!
			if action.action.kind != .command { return error('unexpected non-command action in inlay hint label part') }
			result.command = ServerCommand{server_id: action.server_id, command: action.action.clone()}
		}
		parts << result
	}
	mut tooltip := ?Tooltip(none)
	if value := hint.tooltip { if value.has_content { tooltip = tooltip_from_proto(&value) } }
	mut kind := ?HintKind(none)
	if name := hint.kind { kind = hint_kind_from_name(&name) }
	return InlayHint{position: position, kind: kind, label: InlayLabel{kind: label.kind, text: label.text, parts: parts}, text_edits: text_edits, padding_left: hint.padding_left, padding_right: hint.padding_right, tooltip: tooltip, resolve_state: resolve_state}
}
fn tooltip_to_lsp(tooltip ?Tooltip) ?Tooltip {
	if value := tooltip { if !value.is_markup || value.content.kind != .code { return value.clone() } }
	return none
}
pub fn project_to_lsp_hint(hint InlayHint, snapshot &Snapshot) !LspInlayHint {
	if !snapshot.can_resolve(hint.position) { return error('invalid inlay hint position anchor') }
	mut text_edits := ?[]TextEdit(none)
	if input := hint.text_edits {
		mut edits := []TextEdit{}
		for edit in input.edits {
			if !snapshot.can_resolve(edit.range.start) { return error('invalid inlay hint text edit start anchor') }
			if !snapshot.can_resolve(edit.range.end) { return error('invalid inlay hint text edit end anchor') }
			range := range_to_points(edit.range, snapshot)!
			if !range.start.less_equal(range.end) { return error('reversed inlay hint text edit range') }
			edits << TextEdit{range: range, new_text: edit.new_text.clone()}
		}
		text_edits = edits
	}
	mut parts := []LspLabelPart{}
	for part in hint.label.parts {
		mut location := ?LspLocation(none)
		if value := part.location { location = value.location.clone() }
		mut command := ?LspAction(none)
		if value := part.command { command = value.command.clone() }
		parts << LspLabelPart{value: part.value.clone(), tooltip: tooltip_to_lsp(part.tooltip), location: location, command: command}
	}
	mut kind := ?int(none)
	if value := hint.kind { kind = if value == .type_hint { 1 } else { 2 } }
	mut data := ?JsonData(none)
	if hint.resolve_state.kind == .can_resolve { data = hint.resolve_state.data }
	return LspInlayHint{position: snapshot.anchor_point(hint.position)!, kind: kind, text_edits: text_edits, tooltip: tooltip_to_lsp(hint.tooltip), label: LspInlayLabel{kind: hint.label.kind, text: hint.label.text, parts: parts}, padding_left: hint.padding_left, padding_right: hint.padding_right, data: data}
}
