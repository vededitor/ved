// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/agent_ui/src/ui/terminal_tool_header.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module terminaltoolheader

pub const elapsed_display_threshold_seconds = u64(10)

pub struct Duration {
pub:
	seconds     u64
	nanoseconds u32
}

pub struct ClickEvent {
pub:
	button int
}

pub struct Window {}

pub struct AppContext {
pub mut:
	opened_urls []string
	toggles     int
	stops       int
}

pub type ClickHandler = fn (event &ClickEvent, mut window Window, mut app AppContext)

pub struct TerminalSandboxWarning implements IClone {
pub:
	title    string
	detail   string
	docs_url string
}

pub struct Color {
pub:
	r f64
	g f64
	b f64
	a f64 = 1
}

pub fn (color Color) opacity(amount f64) Color {
	factor := if amount < 0 {
		f64(0)
	} else if amount > 1 {
		f64(1)
	} else {
		amount
	}
	return Color{color.r, color.g, color.b, color.a * factor}
}

// GPUI's Hsla::blend delegates to Rgba::blend. For a partial foreground it
// interpolates RGB by the foreground alpha and preserves the background alpha.
// This deliberately matches that helper for translucent themes as well.
pub fn (background Color) blend(foreground Color) Color {
	if foreground.a >= 1 { return foreground }
	if foreground.a <= 0 { return background }
	return Color{
		r: background.r * (1 - foreground.a) + foreground.r * foreground.a
		g: background.g * (1 - foreground.a) + foreground.g * foreground.a
		b: background.b * (1 - foreground.a) + foreground.b * foreground.a
		a: background.a
	}
}

pub struct Theme {
pub:
	element_background Color
	editor_foreground  Color
	border             Color
}

pub struct Tooltip implements IClone {
pub:
	title string
	meta  string
}

pub struct Element implements IClone {
pub:
	kind             string = 'div'
	id               string
	text             string
	icon             string
	styles           []string
	background       Color
	border           Color
	children         []Element
	tooltip          ?Tooltip
	on_click         ?ClickHandler
	open_url         ?string
	hover_group      string
	expanded         bool
	rotation_seconds int
	debug_selector   string
}

pub fn (element &Element) click(event &ClickEvent, mut window Window, mut app AppContext) {
	if handler := element.on_click { handler(event, mut window, mut app) }
	if url := element.open_url { app.opened_urls << url.clone() }
}

pub struct TerminalToolHeader {
mut:
	id                     string
	hover_group            string
	working_dir            string
	is_expanded            bool
	elapsed_value          ?Duration
	running_value          bool
	truncated_tooltip      ?string
	failed_value           bool
	exit_code              ?i64
	sandbox_warning_value  ?TerminalSandboxWarning
	on_toggle_expand_value ?ClickHandler
	on_stop_value          ?ClickHandler
	stop_description_value string = 'Also possible by placing your cursor inside the terminal and using regular terminal bindings.'
	command_slot_value     ?Element
	rounded_top            bool
	rounded_bottom         bool
}

pub fn new_header(id string, hover_group string, working_dir string, is_expanded bool) TerminalToolHeader {
	return TerminalToolHeader{ id: id, hover_group: hover_group, working_dir: working_dir, is_expanded: is_expanded }
}

pub fn (self TerminalToolHeader) rounded_corners(top bool, bottom bool) TerminalToolHeader {
	mut result := self
	result.rounded_top = top
	result.rounded_bottom = bottom
	return result
}

pub fn (self TerminalToolHeader) elapsed(elapsed Duration) TerminalToolHeader {
	mut result := self
	result.elapsed_value = elapsed
	return result
}

pub fn (self TerminalToolHeader) running(running bool) TerminalToolHeader {
	mut result := self
	result.running_value = running
	return result
}

pub fn (self TerminalToolHeader) truncated(tooltip string) TerminalToolHeader {
	mut result := self
	result.truncated_tooltip = tooltip
	return result
}

pub fn (self TerminalToolHeader) failed(exit_code ?i64) TerminalToolHeader {
	mut result := self
	result.failed_value = true
	result.exit_code = exit_code
	return result
}

pub fn (self TerminalToolHeader) sandbox_warning(warning TerminalSandboxWarning) TerminalToolHeader {
	mut result := self
	result.sandbox_warning_value = warning
	return result
}

pub fn (self TerminalToolHeader) on_toggle_expand(handler ClickHandler) TerminalToolHeader {
	mut result := self
	result.on_toggle_expand_value = handler
	return result
}

pub fn (self TerminalToolHeader) on_stop(handler ClickHandler) TerminalToolHeader {
	mut result := self
	result.on_stop_value = handler
	return result
}

pub fn (self TerminalToolHeader) stop_description(description string) TerminalToolHeader {
	mut result := self
	result.stop_description_value = description
	return result
}

pub fn (self TerminalToolHeader) command_slot(element Element) TerminalToolHeader {
	mut result := self
	result.command_slot_value = element
	return result
}

fn child_id(id &string, name string) string { return 'terminal-tool-${name}-${*id}' }

// This small missing util::time function retains the pinned upstream formatting.
pub fn duration_alt_display(duration Duration) string {
	hours := duration.seconds / 3600
	minutes := (duration.seconds % 3600) / 60
	seconds := duration.seconds % 60
	if hours > 0 { return '${hours}h ${minutes}m ${seconds}s' }
	if minutes > 0 { return '${minutes}m ${seconds}s' }
	return '${seconds}s'
}

pub fn (self TerminalToolHeader) render(theme &Theme) Element {
	show_elapsed := if duration := self.elapsed_value {
		duration.seconds > elapsed_display_threshold_seconds
			|| (duration.seconds == elapsed_display_threshold_seconds && duration.nanoseconds > 0)
	} else {
		false
	}
	mut row_styles := ['pt_1', 'pl_1p5', 'pr_1', 'flex_none', 'gap_1', 'justify_between', 'rounded_t_md']
	mut children := [Element{
		styles:   ['w_full', 'min_w_0', 'overflow_hidden']
		children: [Element{
			kind:   'Label'
			text:   self.working_dir.clone()
			styles: ['buffer_font', 'size:XSmall', 'color:Muted', 'truncate_start']
		}]
	}, Element{
		kind:        'Disclosure'
		id:          child_id(&self.id, 'disclosure')
		expanded:    self.is_expanded
		hover_group: self.hover_group.clone()
		styles:      ['opened_icon:ChevronUp', 'closed_icon:ChevronDown', 'visible_on_hover']
		on_click:    self.on_toggle_expand_value
	}]
	if show_elapsed {
		duration := self.elapsed_value or { Duration{} }
		mut styles := ['buffer_font', 'color:Muted', 'size:XSmall', 'mr_0p5']
		if self.truncated_tooltip != none { styles << 'mr_0' }
		children << Element{ kind: 'Label', text: '(${duration_alt_display(duration)})', styles: styles }
	}
	if self.running_value {
		row_styles << 'gap_1p5'
		children << Element{ kind: 'Icon', icon: 'LoadCircle', styles: ['size:Small', 'color:Muted'], rotation_seconds: 2 }
		if handler := self.on_stop_value {
			children << Element{ kind: 'Divider', styles: ['vertical', 'color:Border', 'ml_1'] }
			children << Element{
				kind:     'IconButton'
				id:       child_id(&self.id, 'stop')
				icon:     'Stop'
				styles:   ['icon_size:Small', 'icon_color:Error']
				on_click: handler
				tooltip:  Tooltip{'Stop This Command', self.stop_description_value.clone()}
			}
		}
	}
	if tooltip := self.truncated_tooltip {
		children << Element{
			kind:    'IconButton'
			id:      child_id(&self.id, 'truncated')
			icon:    'Info'
			styles:  ['cursor:Arrow', 'style:Transparent', 'icon_size:Small', 'icon_color:Muted']
			tooltip: Tooltip{ title: tooltip.clone() }
		}
	}
	mut debug_selector := ''
	if self.failed_value {
		mut tooltip := ?Tooltip(none)
		if code := self.exit_code {
			debug_selector = 'terminal-tool-failed-Some(${code})'
			tooltip = Tooltip{ title: 'Exited with code ${code}' }
		} else {
			debug_selector = 'terminal-tool-failed-None'
		}
		children << Element{
			kind:    'IconButton'
			id:      child_id(&self.id, 'failed')
			icon:    'Close'
			styles:  ['cursor:Arrow', 'style:Transparent', 'icon_size:Small', 'icon_color:Error']
			tooltip: tooltip
		}
	}
	if warning := self.sandbox_warning_value {
		children << Element{
			kind:     'IconButton'
			id:       child_id(&self.id, 'sandbox-not-applied')
			icon:     'LockOff'
			styles:   ['icon_size:Small']
			tooltip:  Tooltip{warning.title.clone(), '${warning.detail} Click to learn more about sandboxing.'}
			open_url: warning.docs_url.clone()
		}
	}
	mut root_styles := ['text_xs']
	if self.rounded_top { root_styles << 'rounded_t_md' }
	if self.rounded_bottom { root_styles << 'rounded_b_md' }
	mut rows := [Element{
		kind:           'h_flex'
		id:             child_id(&self.id, 'header')
		styles:         row_styles
		children:       children
		debug_selector: debug_selector
	}]
	if command := self.command_slot_value { rows << command.clone() }
	return Element{
		kind:        'v_flex'
		hover_group: self.hover_group.clone()
		styles:      root_styles
		background:  theme.element_background.blend(theme.editor_foreground.opacity(0.025))
		children:    rows
	}
}

pub fn scope() string { return 'Agent' }

pub fn name() string { return 'Terminal Tool Header' }

pub fn description() string { return 'The top of a terminal tool call card in the agent panel.' }

pub struct PreviewExample {
pub:
	label string
	card  Element
}

pub struct Preview {
pub:
	styles   []string
	examples []PreviewExample
}

fn preview_card(header TerminalToolHeader, theme &Theme) Element {
	command := Element{
		styles:   ['px_1p5', 'pb_1']
		children: [Element{
			kind:   'Label'
			text:   'cargo build --release'
			styles: ['buffer_font', 'size:XSmall']
		}]
	}
	return Element{
		kind:     'v_flex'
		styles:   ['w_full', 'border_1', 'rounded_md', 'overflow_hidden']
		border:   theme.border.opacity(0.6)
		children: [header.command_slot(command).render(theme)]
	}
}

fn preview_sandbox_warning() TerminalSandboxWarning {
	return TerminalSandboxWarning{'Ran without sandbox', 'Unsandboxed execution is allowed for the rest of this thread.', 'https://zed.dev/docs/ai/sandboxing'}
}

pub fn preview(theme &Theme) Preview {
	working_dir := '/Users/you/projects/zed'
	return Preview{
		styles:   ['v_flex', 'gap_4', 'example_group']
		examples: [
			PreviewExample{'Running', preview_card(new_header('running', 'preview-terminal-header-group-running', working_dir, false).running(true), theme)},
			PreviewExample{'Finished (long-running)', preview_card(new_header('elapsed', 'preview-terminal-header-group-elapsed', working_dir, false).elapsed(Duration{ seconds: 83 }), theme)},
			PreviewExample{'Truncated output', preview_card(new_header('truncated', 'preview-terminal-header-group-truncated', working_dir, true)
				.truncated('Output is 2.5 MB long, and to avoid unexpected token usage, only 16 KB was sent back to the agent.'), theme)},
			PreviewExample{'Failed with exit code', preview_card(new_header('failed', 'preview-terminal-header-group-failed', working_dir, false).failed(i64(101)), theme)},
			PreviewExample{'Ran without sandbox', preview_card(new_header('sandbox', 'preview-terminal-header-group-sandbox', working_dir, false).sandbox_warning(preview_sandbox_warning()), theme)},
			PreviewExample{'Long path (truncated from the start)', Element{
				styles:   ['w_80']
				children: [preview_card(new_header('long-path', 'preview-terminal-header-group-long-path',
					'/Users/you/Documents/GitHub/worktrees/some-monorepo/working-tree-three/packages/deeply/nested/service/backend/src', false), theme)]
			}},
			PreviewExample{'Everything at once', preview_card(new_header('kitchen-sink', 'preview-terminal-header-group-kitchen-sink', working_dir, true)
				.elapsed(Duration{ seconds: 3671 }).truncated('Output was truncated').failed(i64(1)).sandbox_warning(preview_sandbox_warning()), theme)},
		]
	}
}
