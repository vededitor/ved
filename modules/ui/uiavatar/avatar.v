// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/ui/src/components/avatar.rs.
module uiavatar

import math
import sync.arc
import modules.gpui.gpuicolor
import modules.ui.uiicon

pub struct NativeLease implements Owned, Drop {
pub:
	id u64
	release fn (u64) @[required]
}
pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }
pub enum SourceKind { uri native }
pub struct ImageSource implements Owned {
pub:
	kind SourceKind
	uri string
	native_owners []arc.Arc[NativeLease]
}
pub fn image_uri(uri string) ImageSource { return ImageSource{uri: uri} }
pub fn native_image(owner arc.Arc[NativeLease]) ImageSource { return ImageSource{kind: .native, native_owners: [owner]} }
pub enum Unit { pixels rems }
pub struct AbsoluteLength implements Copy {
pub:
	value f32
	unit Unit
}
pub fn pixels(value f32) AbsoluteLength { return AbsoluteLength{value: value} }
pub fn rems(value f32) AbsoluteLength { return AbsoluteLength{value: value, unit: .rems} }
pub fn (length AbsoluteLength) to_pixels(rem_size f32) f32 {
	return if length.unit == .pixels { length.value } else { length.value * rem_size }
}
pub struct Theme implements Copy {
pub:
	rem_size f32 = 16
	element_disabled gpuicolor.Hsla
	text_muted gpuicolor.Hsla
	error gpuicolor.Hsla
	error_background gpuicolor.Hsla
	created gpuicolor.Hsla
	deleted gpuicolor.Hsla
	border gpuicolor.Hsla
}
pub enum Kind { div image icon native }
pub enum IconName { person mic_mute audio_off }
pub enum Rounding { none full small pixels }
pub struct Style implements Copy {
pub:
	width ?AbsoluteLength
	height ?AbsoluteLength
	size_full bool
	absolute bool
	bottom ?AbsoluteLength
	right ?AbsoluteLength
	row bool
	items_center bool
	justify_center bool
	padding_x_pixels f32
	padding_y_pixels f32
	rounding Rounding
	radius_pixels f32
	border_pixels f32
	border_color ?gpuicolor.Hsla
	background ?gpuicolor.Hsla
}
pub struct TooltipContext {
pub mut:
	revision int
}
pub struct TooltipView implements Owned {
pub:
	text string
	native_owners []arc.Arc[NativeLease]
}
pub struct TooltipBuilder implements Owned {
pub:
	payload []string
	build fn (&[]string, mut TooltipContext) TooltipView @[required]
}
pub struct Node implements Owned {
pub:
	kind Kind
	id string
	style Style
	icon IconName
	icon_rems f32
	icon_color gpuicolor.Hsla
	image ?ImageSource
	grayscale bool
	children []Node
	fallback []Node
	tooltip []TooltipBuilder
	native_owners []arc.Arc[NativeLease]
}
pub fn native_element(owner arc.Arc[NativeLease]) Node { return Node{kind: .native, native_owners: [owner]} }
pub fn (node &Node) open_tooltip(mut context TooltipContext) ?TooltipView {
	if node.tooltip.len == 0 { return none }
	return node.tooltip[0].build(&node.tooltip[0].payload, mut context)
}
pub interface Renderer { render(Node) ! }
pub struct MissingRenderer {}
pub fn (_ MissingRenderer) render(_ Node) ! { return error('GPUI avatar/image renderer adapter is unavailable') }

pub struct Avatar implements Owned {
mut:
	image ImageSource
	is_grayscale bool
	size_value ?AbsoluteLength
	border_value ?gpuicolor.Hsla
	indicator_value ?Indicator
}
pub type Indicator = AvatarAudioStatusIndicator | AvatarAvailabilityIndicator | Node
pub fn new(src ImageSource) Avatar { return Avatar{image: src} }
pub fn (avatar Avatar) grayscale(value bool) Avatar {
	mut owned := avatar
	owned.is_grayscale = value
	return owned
}
pub fn (avatar Avatar) border_color(color gpuicolor.Hsla) Avatar {
	mut owned := avatar
	owned.border_value = color
	return owned
}
pub fn (avatar Avatar) size(value ?AbsoluteLength) Avatar {
	mut owned := avatar
	owned.size_value = value
	return owned
}
pub fn (avatar Avatar) indicator(value ?Indicator) Avatar {
	mut owned := avatar
	owned.indicator_value = value
	return owned
}
pub fn (avatar Avatar) render(theme &Theme) Node {
	owned := avatar
	border_width := if owned.border_value != none { f32(1) } else { f32(0) }
	image_size := owned.size_value or { rems(1) }
	container_size := image_size.to_pixels(theme.rem_size) + border_width * 2
	fallback := Node{
		style: Style{row: true, items_center: true, size_full: true, justify_center: true}
		children: [Node{kind: .icon, icon: .person, icon_rems: uiicon.IconSize{kind: .small}.rems(), icon_color: theme.text_muted}]
	}
	mut children := [Node{
		kind: .image
		image: owned.image
		grayscale: owned.is_grayscale
		style: Style{size_full: true, rounding: .full, background: theme.element_disabled}
		fallback: [fallback]
	}]
	if indicator := owned.indicator_value { children << Node{children: [render_indicator(indicator, theme)]} }
	return Node{
		style: Style{width: pixels(container_size), height: pixels(container_size), rounding: .full,
			border_pixels: border_width, border_color: owned.border_value}
		children: children
	}
}
fn render_indicator(indicator Indicator, theme &Theme) Node {
	return match indicator {
		AvatarAudioStatusIndicator { indicator.render(theme) }
		AvatarAvailabilityIndicator { indicator.render(theme) }
		Node { indicator }
	}
}

pub enum AudioStatus { muted deafened }
pub struct AvatarAudioStatusIndicator implements Owned {
mut:
	audio_status AudioStatus
	tooltip_value ?TooltipBuilder
}
pub fn new_audio_indicator(audio_status AudioStatus) AvatarAudioStatusIndicator {
	return AvatarAudioStatusIndicator{audio_status: audio_status}
}
pub fn (indicator AvatarAudioStatusIndicator) tooltip(tooltip TooltipBuilder) AvatarAudioStatusIndicator {
	mut owned := indicator
	owned.tooltip_value = tooltip
	return owned
}
pub fn (indicator AvatarAudioStatusIndicator) render(theme &Theme) Node {
	owned := indicator
	icon_rems := uiicon.IconSize{kind: .indicator}.rems()
	width_pixels := icon_rems * theme.rem_size
	mut tooltip := []TooltipBuilder{}
	if builder := owned.tooltip_value { tooltip << builder }
	return Node{
		style: Style{absolute: true, bottom: rems(f32(-3) / 16), right: rems(f32(-6) / 16), width: pixels(width_pixels + 4), height: rems(icon_rems)}
		children: [Node{
			id: 'muted-indicator'
			style: Style{row: true, items_center: true, justify_center: true, padding_x_pixels: 4, padding_y_pixels: 2,
				background: theme.error_background, rounding: .small}
			children: [Node{kind: .icon, icon: if owned.audio_status == .muted { IconName.mic_mute } else { IconName.audio_off },
				icon_rems: icon_rems, icon_color: theme.error}]
			tooltip: tooltip
		}]
	}
}

pub enum CollaboratorAvailability { free busy }
pub struct AvatarAvailabilityIndicator implements Owned {
mut:
	availability CollaboratorAvailability
	avatar_size_value ?f32
	border_value ?gpuicolor.Hsla
}
pub fn new_availability_indicator(availability CollaboratorAvailability) AvatarAvailabilityIndicator {
	return AvatarAvailabilityIndicator{availability: availability}
}
pub fn (indicator AvatarAvailabilityIndicator) avatar_size(size ?f32) AvatarAvailabilityIndicator {
	mut owned := indicator
	owned.avatar_size_value = size
	return owned
}
pub fn (indicator AvatarAvailabilityIndicator) border_color(color gpuicolor.Hsla) AvatarAvailabilityIndicator {
	mut owned := indicator
	owned.border_value = color
	return owned
}
pub fn (indicator AvatarAvailabilityIndicator) render(theme &Theme) Node {
	owned := indicator
	avatar_size := owned.avatar_size_value or { theme.rem_size }
	// HACK: non-integer sizes result in oval indicators.
	indicator_size := f32(math.round(avatar_size * f32(0.4)))
	border_width := if owned.border_value != none { f32(2) } else { f32(0) }
	container_size := indicator_size + border_width * 2
	return Node{
		style: Style{absolute: true, bottom: pixels(-border_width), right: pixels(-border_width),
			width: pixels(container_size), height: pixels(container_size), rounding: .pixels, radius_pixels: container_size,
			border_pixels: border_width, border_color: owned.border_value,
			background: if owned.availability == .free { theme.created } else { theme.deleted }}
	}
}

pub fn scope() string { return 'Collaboration' }
pub fn description() string {
	return 'An element that renders a user avatar with customizable appearance options.\n\n# Examples\n\n```\nuse ui::Avatar;\n\nAvatar::new("path/to/image.png")\n    .grayscale(true)\n    .border_color(gpui::red());\n```'
}
pub struct Example implements Owned {
pub:
	group string
	name string
	description string
	avatar Node
}
pub struct Preview implements Owned {
pub:
	gap_rems f32 = 1.5
	examples []Example
}
pub fn preview(theme &Theme) Preview {
	image := 'https://avatars.githubusercontent.com/u/1714999?v=4'
	return Preview{examples: [
		Example{name: 'Default', avatar: new(image_uri(image)).render(theme)},
		Example{name: 'Grayscale', avatar: new(image_uri(image)).grayscale(true).render(theme)},
		Example{name: 'Border', description: 'Can be used to create visual space by setting the border color to match the background, which creates the appearance of a gap around the avatar.', avatar: new(image_uri(image)).border_color(theme.border).render(theme)},
		Example{group: 'Indicator Styles', name: 'Muted', description: "Indicates the collaborator's mic is muted.", avatar: new(image_uri(image)).indicator(Indicator(new_audio_indicator(.muted))).render(theme)},
		Example{group: 'Indicator Styles', name: 'Deafened', description: "Indicates that both the collaborator's mic and audio are muted.", avatar: new(image_uri(image)).indicator(Indicator(new_audio_indicator(.deafened))).render(theme)},
		Example{group: 'Indicator Styles', name: 'Availability: Free', description: 'Indicates that the person is free, usually meaning they are not in a call.', avatar: new(image_uri(image)).indicator(Indicator(new_availability_indicator(.free))).render(theme)},
		Example{group: 'Indicator Styles', name: 'Availability: Busy', description: 'Indicates that the person is busy, usually meaning they are in a channel or direct call.', avatar: new(image_uri(image)).indicator(Indicator(new_availability_indicator(.busy))).render(theme)},
	]}
}
