// SPDX-License-Identifier: GPL-3.0-or-later
module uicallout

import sync.arc

$if !ownership ? { $compile_error('uicallout requires V -ownership') }

pub enum CalloutBorderPosition { top bottom }
pub enum Severity { info success warning error }

// Owned GPUI lowering. The native renderer consumes this ordered tree and
// resolves its theme color names and source builder style operations.
pub struct Element implements IClone {
pub mut:
	kind string
	id string
	text ?arc.Arc[string]
	icon string
	color string
	styles []string
	attributes map[string]string
	children []Element
	height f32
	min_height f32
	width f32
	background string
	background_opacity f32 = 1
	border_color string
}

pub fn (value &Element) clone() Element {
	mut children := []Element{cap: value.children.len}
	for child in value.children { children << child.clone() }
	mut text := ?arc.Arc[string](none)
	if original := value.text { text = original.clone() }
	return Element{kind: value.kind.clone(), id: value.id.clone(), text: text,
		icon: value.icon.clone(), color: value.color.clone(), styles: value.styles.clone(),
		attributes: value.attributes.clone(), children: children, height: value.height, min_height: value.min_height,
		width: value.width, background: value.background.clone(),
		background_opacity: value.background_opacity, border_color: value.border_color.clone()}
}

pub interface Renderer { render(Element) ! }
pub struct MissingRenderer {}
pub fn (_ MissingRenderer) render(_ Element) ! { return error('GPUI callout renderer adapter is not connected') }

pub fn label(text string) Element { return Element{kind: 'label', text: arc.new(text)} }

pub struct Callout {
mut:
	severity_value Severity
	icon_value ?string
	title_value ?arc.Arc[string]
	description_value ?arc.Arc[string]
	description_slot_value ?Element
	actions_slot_value ?Element
	dismiss_action_value ?Element
	line_height_value ?f32
	border_position_value CalloutBorderPosition
	scrollable_description_value bool = true
}

pub fn new_callout() Callout { return Callout{} }
pub fn (value Callout) severity(severity Severity) Callout { mut result := value; result.severity_value = severity; return result }
pub fn (value Callout) icon(icon string) Callout { mut result := value; result.icon_value = icon; return result }
pub fn (value Callout) title(text string) Callout { mut result := value; result.title_value = arc.new(text); return result }
pub fn (value Callout) description(text string) Callout { mut result := value; result.description_value = arc.new(text); return result }
pub fn (value Callout) scrollable_description(scrollable bool) Callout { mut result := value; result.scrollable_description_value = scrollable; return result }
pub fn (value Callout) description_slot(element Element) Callout { mut result := value; result.description_slot_value = element; return result }
pub fn (value Callout) actions_slot(element Element) Callout { mut result := value; result.actions_slot_value = element; return result }
pub fn (value Callout) dismiss_action(element Element) Callout { mut result := value; result.dismiss_action_value = element; return result }
pub fn (value Callout) line_height(height f32) Callout { mut result := value; result.line_height_value = height; return result }
pub fn (value Callout) border_position(position CalloutBorderPosition) Callout { mut result := value; result.border_position_value = position; return result }

fn (value &Callout) has_actions() bool { return value.actions_slot_value != none || value.dismiss_action_value != none }

pub fn (value Callout) render(window_line_height f32) Element {
	return render_callout(&value, window_line_height)
}

fn render_callout(value &Callout, window_line_height f32) Element {
	height := value.line_height_value or { window_line_height }
	has_actions := value.has_actions()
	icon, color, background, opacity := match value.severity_value {
		.info { 'info', 'muted', 'info_background', f32(0.1) }
		.success { 'check', 'success', 'success', f32(0.1) }
		.warning { 'warning', 'warning', 'warning_background', f32(0.2) }
		.error { 'x_circle', 'error', 'error', f32(0.08) }
	}
	border_style := if value.border_position_value == .top { 'border_t_1' } else { 'border_b_1' }
	mut root_children := []Element{}
	// The pinned source uses the supplied icon only as a presence flag. The
	// displayed icon is selected from severity, including in its previews.
	if value.icon_value != none {
		root_children << Element{kind: 'h_flex', height: height, styles: ['justify_center'], children: [Element{kind: 'icon', icon: icon, color: color, styles: ['size_small']}]}
	}
	mut heading := Element{kind: 'h_flex', min_height: height, styles: ['w_full', 'gap_1', 'justify_between', 'flex_wrap']}
	if title := value.title_value {
		heading.children << Element{kind: 'div', styles: ['min_w_0', 'flex_1'], children: [Element{kind: 'label', text: title.clone(), styles: ['size_small']}]}
	}
	if has_actions {
		mut actions := Element{kind: 'h_flex', styles: ['gap_0p5']}
		if action := value.actions_slot_value { actions.children << action.clone() }
		if dismiss := value.dismiss_action_value { actions.children << dismiss }
		heading.children << actions
	}
	mut body := Element{kind: 'v_flex', styles: ['min_w_0', 'min_h_0', 'w_full'], children: [heading]}
	mut description_container := Element{kind: 'div', id: 'callout-description-slot', styles: ['w_full', 'text_ui_sm']}
	if value.scrollable_description_value { description_container.styles << ['max_h_32', 'flex_1', 'overflow_y_scroll'] }
	if slot := value.description_slot_value {
		description_container.children << slot.clone()
		body.children << description_container
	} else if text := value.description_value {
		description_container.color = 'text_muted'
		description_container.children << Element{kind: 'text', text: text.clone()}
		body.children << description_container
	}
	root_children << body
	return Element{kind: 'h_flex', styles: ['min_w_0', 'w_full', 'p_2', 'gap_2', 'items_start', border_style, 'overflow_x_hidden'], border_color: 'border', background: background, background_opacity: opacity, children: root_children}
}

pub fn scope() string { return 'DataDisplay' }
pub fn description() string { return 'Used to display a callout for situations where the user needs to know some information, and likely make a decision. This might be a thread running out of tokens, or running out of prompts on a plan and needing to upgrade.' }

fn preview_button(id string, text string) Element { return Element{kind: 'button', id: id, text: arc.new(text), styles: ['label_size_small']} }
fn single_action() Element { return preview_button('got-it', 'Got it') }
fn multiple_actions() Element { return Element{kind: 'h_flex', styles: ['gap_0p5'], children: [preview_button('update', 'Backup & Update'), preview_button('dismiss', 'Dismiss')]} }
fn single_example(title string, callout Callout, line_height f32, width f32) Element { return Element{kind: 'single_example', text: arc.new(title), width: width, children: [callout.render(line_height)]} }

pub fn preview(line_height f32) Element {
	mut long_description := Element{kind: 'v_flex', styles: ['gap_1']}
	for text in ['You exceeded your current quota.', 'For more information, visit the docs.', 'Error details:', '• Quota exceeded for metric', '• Limit: 0', '• Model: gemini-3.1-pro', 'Please retry in 26.33s.', 'Additional details:', '- Request ID: abc123def456', '- Timestamp: 2024-01-15T10:30:00Z', '- Region: us-central1', '- Service: generativelanguage.googleapis.com', '- Error Code: RESOURCE_EXHAUSTED', '- Retry After: 26s', 'This error occurs when you have exceeded your API quota.'] {
		long_description.children << Element{kind: 'label', text: arc.new(text), color: 'muted', styles: ['size_small']}
	}
	basics := Element{kind: 'example_group', children: [
		single_example('Simple with Title Only', new_callout().icon('info').title('System maintenance scheduled for tonight').actions_slot(single_action()), line_height, 580),
		single_example('With Title and Description', new_callout().icon('warning').title('Your settings contain deprecated values').description("We'll backup your current settings and update them to the new format.").actions_slot(single_action()), line_height, 580),
		single_example('Error with Multiple Actions', new_callout().icon('close').title('Thread reached the token limit').description('Start a new thread from a summary to continue the conversation.').actions_slot(multiple_actions()), line_height, 580),
		single_example('Multi-line Description', new_callout().icon('sparkle').title('Upgrade to Pro').description('• Unlimited threads\n• Priority support\n• Advanced analytics').actions_slot(multiple_actions()), line_height, 580),
		single_example('Scrollable Long Description', new_callout().severity(.error).icon('x_circle').title('Very Long API Error Description').description_slot(long_description).actions_slot(single_action()), line_height, 580),
	]}
	severity := Element{kind: 'example_group_with_title', text: arc.new('Severity'), children: [
		single_example('Info', new_callout().icon('info').title('System maintenance scheduled for tonight').actions_slot(single_action()), line_height, 0),
		single_example('Warning', new_callout().severity(.warning).icon('triangle').title('System maintenance scheduled for tonight').actions_slot(single_action()), line_height, 0),
		single_example('Error', new_callout().severity(.error).icon('x_circle').title('System maintenance scheduled for tonight').actions_slot(single_action()), line_height, 0),
		single_example('Success', new_callout().severity(.success).icon('check').title('System maintenance scheduled for tonight').actions_slot(single_action()), line_height, 0),
	]}
	return Element{kind: 'v_flex', styles: ['gap_4'], children: [basics, severity]}
}
