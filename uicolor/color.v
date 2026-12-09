// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/ui/src/styles/color.rs at 1ee5d079.
module uicolor

pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
}

pub enum ColorKind {
	default_color
	accent
	conflict
	created
	custom
	debugger
	deleted
	disabled
	error
	hidden
	hint
	ignored
	info
	modified
	muted
	placeholder
	player
	selected
	success
	version_control_added
	version_control_conflict
	version_control_deleted
	version_control_ignored
	version_control_modified
	warning
}

// Color's payloads are scalars, preserving Rust Copy and Clone.
pub struct Color implements Copy {
pub:
	kind ColorKind
	custom Hsla
	player u32
}

// Palette is the typed ActiveTheme dependency boundary. The caller supplies
// actual theme colors; no ambient theme or invented defaults are consulted.
pub struct Palette implements IClone {
pub:
	text Hsla
	text_muted Hsla
	text_disabled Hsla
	text_placeholder Hsla
	text_accent Hsla
	debugger_accent Hsla
	created Hsla
	modified Hsla
	conflict Hsla
	ignored Hsla
	deleted Hsla
	hidden Hsla
	hint Hsla
	info Hsla
	error Hsla
	success Hsla
	warning Hsla
	version_control_added Hsla
	version_control_conflict Hsla
	version_control_deleted Hsla
	version_control_ignored Hsla
	version_control_modified Hsla
	players []Hsla
	player_color fn (&[]Hsla, u32) Hsla = default_player_color
}

fn default_player_color(players &[]Hsla, index u32) Hsla {
	if players.len == 0 { return Hsla{} }
	return players[int(index % u32(players.len))]
}

pub fn semantic_color(kind ColorKind) Color { return Color{kind: kind} }
pub fn player_color(index u32) Color { return Color{kind: .player, player: index} }

// color borrows the active palette and returns a copyable HSLA value.
pub fn (color &Color) color(palette &Palette) Hsla {
	return match color.kind {
		.default_color { palette.text }
		.muted { palette.text_muted }
		.created { palette.created }
		.modified { palette.modified }
		.conflict { palette.conflict }
		.ignored { palette.ignored }
		.debugger { palette.debugger_accent }
		.deleted { palette.deleted }
		.disabled { palette.text_disabled }
		.hidden { palette.hidden }
		.hint { palette.hint }
		.info { palette.info }
		.placeholder { palette.text_placeholder }
		.accent, .selected { palette.text_accent }
		.player { palette.player_color(&palette.players, color.player) }
		.error { palette.error }
		.success { palette.success }
		.version_control_added { palette.version_control_added }
		.version_control_conflict { palette.version_control_conflict }
		.version_control_deleted { palette.version_control_deleted }
		.version_control_ignored { palette.version_control_ignored }
		.version_control_modified { palette.version_control_modified }
		.warning { palette.warning }
		.custom { color.custom }
	}
}

pub fn from_hsla(color Hsla) Color { return Color{kind: .custom, custom: color} }
pub fn scope() string { return 'Utilities' }
pub fn description() string { return 'Sets a color that has a consistent meaning across all themes.' }

// Preview is the owned GPUI component tree boundary. A native renderer consumes
// these exact groups, labels, colors and documented descriptions.
pub struct PreviewItem implements IClone {
pub:
	name string
	label string
	color Color
	description string
}

pub struct PreviewGroup implements IClone {
pub:
	title string
	items []PreviewItem
}

pub struct Preview implements IClone {
pub:
	vertical bool = true
	gap int = 6
	groups []PreviewGroup
}

fn example(name string, label string, kind ColorKind) PreviewItem {
	return PreviewItem{name: name, label: label, color: Color{kind: kind}, description: variant_docs(kind)}
}

pub fn preview() Preview {
	return Preview{groups: [
		PreviewGroup{title: 'Text Colors', items: [
			example('Default', 'Default text color', .default_color),
			example('Muted', 'Muted text color', .muted),
			example('Accent', 'Accent text color', .accent),
			example('Disabled', 'Disabled text color', .disabled),
		]},
		PreviewGroup{title: 'Status Colors', items: [
			example('Success', 'Success status', .success),
			example('Warning', 'Warning status', .warning),
			example('Error', 'Error status', .error),
			example('Info', 'Info status', .info),
		]},
		PreviewGroup{title: 'Version Control Colors', items: [
			example('Created', 'Created item', .created),
			example('Modified', 'Modified item', .modified),
			example('Deleted', 'Deleted item', .deleted),
			example('Conflict', 'Conflict item', .conflict),
		]},
	]}
}
