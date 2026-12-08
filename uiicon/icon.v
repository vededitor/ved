// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/ui/src/components/icon.rs.
module uiicon

import sync.arc

// The icons crate supplies this table. Numeric identities remain Copy, as
// Rust's IconName enum does; paths and display names belong to the catalog.
pub struct IconName implements Copy {
pub:
	id u32
}

pub const bitbucket = IconName{1}
pub const gerrit = IconName{2}
pub const codeberg = IconName{3}
pub const forgejo = IconName{4}
pub const github = IconName{5}
pub const gitlab = IconName{6}
pub const gitea = IconName{7}
pub const sourcehut = IconName{8}
pub const link = IconName{9}
pub const star = IconName{10}

pub struct IconDefinition implements IClone {
pub:
	name         IconName
	path         string
	display_name string
}

pub struct Catalog {
pub:
	definitions []IconDefinition
}

pub fn (catalog &Catalog) definition(name IconName) !IconDefinition {
	for entry in catalog.definitions {
		if entry.name == name { return entry.clone() }
	}
	return error('IconName ${name.id} is absent from the icons catalog adapter')
}

pub enum Color {
	default_
	muted
	accent
	error
	conflict
	success
	custom
}

pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
}

pub struct Theme implements Copy {
pub:
	text                        Hsla
	muted                       Hsla
	accent                      Hsla
	error                       Hsla
	conflict                    Hsla
	success                     Hsla
	elevated_surface_background Hsla
	border_variant              Hsla
	element_disabled            Hsla
}

pub struct IconColor implements Copy {
pub:
	kind   Color
	custom Hsla
}

pub fn (color IconColor) resolve(theme &Theme) Hsla {
	return match color.kind {
		.default_ { theme.text }
		.muted { theme.muted }
		.accent { theme.accent }
		.error { theme.error }
		.conflict { theme.conflict }
		.success { theme.success }
		.custom { color.custom }
	}
}

pub struct Transformation implements Copy {
pub:
	x_scale  f32 = 1
	y_scale  f32 = 1
	x_skew   f32
	y_skew   f32
	x_offset f32
	y_offset f32
}

// Rust Duration keeps nanoseconds even when the rotation is shorter than 1ms.
pub struct Duration implements Copy {
	seconds     u64
	nanoseconds u32
}

pub fn duration(seconds u64, nanoseconds u32) !Duration {
	if nanoseconds >= 1000000000 {
		return error('Duration nanoseconds must be less than one second')
	}
	return Duration{ seconds: seconds, nanoseconds: nanoseconds }
}

pub fn milliseconds(value u64) Duration {
	return Duration{ seconds: value / 1000, nanoseconds: u32(value % 1000) * 1000000 }
}

pub fn (value Duration) secs() u64 { return value.seconds }

pub fn (value Duration) subsec_nanos() u32 { return value.nanoseconds }

pub enum IconSizeKind {
	indicator
	xsmall
	small
	medium
	xlarge
	custom
}

pub struct IconSize implements Copy {
pub:
	kind        IconSizeKind = .medium
	custom_rems f32
}

pub fn (size IconSize) rems() f32 {
	return match size.kind {
		.indicator { f32(10) / 16 }
		.xsmall { f32(12) / 16 }
		.small { f32(14) / 16 }
		.medium { f32(1) }
		.xlarge { f32(3) }
		.custom { size.custom_rems }
	}
}

// Window rem size and the current density-dependent Base00/Base02 spacings
// are supplied by GPUI/theme adapters, rather than hardcoded to one density.
pub struct Metrics implements Copy {
pub:
	rem_size f32 = 16
	base00   f32
	base02   f32 = 2
}

pub fn (size IconSize) square_components(metrics Metrics) (f32, f32) {
	padding := match size.kind {
		.indicator { metrics.base00 }
		.custom { size.custom_rems * metrics.rem_size }
		else { metrics.base02 }
	}
	return size.rems() * metrics.rem_size, padding
}

pub fn (size IconSize) square(metrics Metrics) f32 {
	icon_size, padding := size.square_components(metrics)
	return icon_size + padding * 2
}

pub fn git_hosting_provider_icon(provider_name &string) IconName {
	return match *provider_name {
		'Bitbucket' { bitbucket }
		'Chromium' { gerrit }
		'Codeberg' { codeberg }
		'Forgejo Self-Hosted' { forgejo }
		'GitHub' { github }
		'GitLab' { gitlab }
		'Gitea' { gitea }
		'SourceHut' { sourcehut }
		else { link }
	}
}

pub enum SourceKind {
	embedded
	external
	external_svg
}

pub struct IconSource {
pub:
	kind SourceKind
	path string
}

pub struct Icon implements Owned {
mut:
	source          arc.Arc[IconSource]
	color_value     IconColor
	hover_color     ?IconColor
	size_value      f32 = 1
	transformation  Transformation
	rotation_period ?Duration
}

pub fn new_icon(name IconName, catalog &Catalog) !Icon {
	definition := catalog.definition(name)!
	return Icon{ source: arc.new(IconSource{ kind: .embedded, path: definition.path.clone() }) }
}

pub fn icon_from_name(name IconName, catalog &Catalog) !Icon { return new_icon(name, catalog) }

pub fn from_path(path string) Icon {
	kind := if path.starts_with('icons/') { SourceKind.embedded } else { SourceKind.external }
	return Icon{ source: arc.new(IconSource{ kind: kind, path: path }) }
}

pub fn from_external_svg(path string) Icon {
	return Icon{ source: arc.new(IconSource{ kind: .external_svg, path: path }) }
}

pub fn (icon &Icon) clone() Icon {
	return Icon{
		source:          icon.source.clone()
		color_value:     icon.color_value
		hover_color:     icon.hover_color
		size_value:      icon.size_value
		transformation:  icon.transformation
		rotation_period: icon.rotation_period
	}
}

pub fn (icon &Icon) source_weak() arc.Weak[IconSource] { return icon.source.downgrade() }

// fetch_asset starts the host's cache request and returns its cancellation /
// waiter handle. Rust immediately drops that handle; the cache owns the fetch.
pub struct AssetRequest implements Owned, Drop {
pub:
	token   u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

pub fn (mut request AssetRequest) drop() { request.release(request.token) }

pub struct AssetLoader implements Copy {
pub:
	fetch fn (string) !AssetRequest = missing_loader
}

fn missing_loader(_ string) !AssetRequest { return error('GPUI image asset loader is unavailable') }

fn preload_external(path string, loader AssetLoader) ! {
	request := loader.fetch(path)!
	drop_owned(request)
}

pub fn (icon &Icon) preload(loader AssetLoader) ! {
	if icon.source.get().kind == .external {
		preload_external(icon.source.get().path.clone(), loader)!
	}
}

pub fn (icon Icon) color(value IconColor) Icon {
	mut owned := icon
	owned.color_value = value
	return owned
}

pub fn (icon Icon) size(value IconSize) Icon {
	mut owned := icon
	owned.size_value = value.rems()
	return owned
}

pub fn (icon Icon) group_hover_color(value ?IconColor) Icon {
	mut owned := icon
	owned.hover_color = value
	return owned
}

pub fn (icon Icon) custom_size(value f32) Icon {
	mut owned := icon
	owned.size_value = value
	return owned
}

pub fn (icon Icon) transform(value Transformation) Icon {
	mut owned := icon
	owned.transformation = value
	return owned
}

pub fn (icon Icon) animate_rotation(period Duration) Icon {
	mut owned := icon
	owned.rotation_period = period
	return owned
}

// This is the complete render command for the missing SVG/image element host.
// A strong source lease remains in the command through asynchronous rendering.
pub struct RenderedIcon implements Owned {
pub:
	source            arc.Arc[IconSource]
	size_rems         f32
	flex_none         bool = true
	color             Hsla
	transformation    Transformation
	rotation_period   ?Duration
	group_hover_color ?Hsla
	group_name        string
}

pub fn (icon Icon) render(theme &Theme) RenderedIcon {
	mut owned := icon
	color := owned.color_value.resolve(theme)
	is_raster := owned.source.get().kind == .external
	mut hover := ?Hsla(none)
	if hover_color := owned.hover_color {
		if !is_raster { hover = hover_color.resolve(theme) }
	}
	transformation := if is_raster { Transformation{} } else { owned.transformation }
	rotation := if is_raster { ?Duration(none) } else { owned.rotation_period }
	return RenderedIcon{
		source:            owned.source
		size_rems:         owned.size_value
		color:             color
		transformation:    transformation
		rotation_period:   rotation
		group_hover_color: hover
		group_name:        ''
	}
}

// An AnimationElement is opaque to this source. The adapter retains exactly
// the original host animation and releases it after the last wrapper is gone.
pub struct AnimationState implements Owned, Drop {
pub:
	token   u64
	release fn (u64) = no_release
}

pub fn (mut animation AnimationState) drop() { animation.release(animation.token) }

pub fn animation(token u64, release fn (u64)) arc.Arc[AnimationState] {
	return arc.new(AnimationState{ token: token, release: release })
}

pub struct AnimatedIcon implements Owned {
	icon      Icon
	animation arc.Arc[AnimationState]
}

pub fn animated_icon(icon Icon, animation arc.Arc[AnimationState]) AnimatedIcon {
	return AnimatedIcon{ icon: icon, animation: animation }
}

pub struct AnyIcon implements Owned {
mut:
	icon Icon
	// An empty / one-element owning array represents the two Rust variants.
	animation []arc.Arc[AnimationState]
}

pub fn any_from_icon(icon Icon) AnyIcon { return AnyIcon{ icon: icon } }

pub fn any_from_animated(animated AnimatedIcon) AnyIcon {
	// Retain both fields, then release the consumed wrapper before returning.
	// This preserves the same shared allocations while avoiding the current V
	// backend's premature cleanup of partially moved aggregate fields.
	inner := animated.icon.clone()
	lease := animated.animation.clone()
	drop_owned(animated)
	return AnyIcon{ icon: inner, animation: [lease] }
}

fn clone_animation_leases(leases &[]arc.Arc[AnimationState]) []arc.Arc[AnimationState] {
	mut result := []arc.Arc[AnimationState]{}
	for lease in *leases { result << lease.clone() }
	return result
}

pub fn (icon AnyIcon) map(mapping fn (Icon) Icon) AnyIcon {
	// Release the old wrapper before invoking the FnOnce mapping: its source
	// and animation each have exactly their original strong-owner count.
	inner := icon.icon.clone()
	leases := clone_animation_leases(&icon.animation)
	drop_owned(icon)
	mapped := mapping(inner)
	return AnyIcon{ icon: mapped, animation: leases }
}

pub struct RenderedAnyIcon implements Owned {
pub:
	icon      RenderedIcon
	animation []arc.Arc[AnimationState]
}

pub fn (icon AnyIcon) render(theme &Theme) RenderedAnyIcon {
	inner := icon.icon.clone()
	leases := clone_animation_leases(&icon.animation)
	drop_owned(icon)
	return RenderedAnyIcon{ icon: inner.render(theme), animation: leases }
}

pub struct Indicator implements Copy {
pub:
	color IconColor
	kind  u32
}

pub struct IconWithIndicator implements Owned {
mut:
	icon            Icon
	indicator_value ?Indicator
	border_color    ?Hsla
}

pub fn icon_with_indicator(icon Icon, indicator ?Indicator) IconWithIndicator {
	return IconWithIndicator{ icon: icon, indicator_value: indicator }
}

pub fn (icon IconWithIndicator) indicator(value ?Indicator) IconWithIndicator {
	mut owned := icon
	owned.indicator_value = value
	return owned
}

pub fn (icon IconWithIndicator) indicator_color(value IconColor) IconWithIndicator {
	mut owned := icon
	if indicator := owned.indicator_value {
		owned.indicator_value = Indicator{ color: value, kind: indicator.kind }
	}
	return owned
}

pub fn (icon IconWithIndicator) indicator_border_color(value ?Hsla) IconWithIndicator {
	mut owned := icon
	owned.border_color = value
	return owned
}

pub struct RenderedIndicator implements Copy {
pub:
	indicator    Indicator
	color        Hsla
	border_color Hsla
	absolute     bool = true
	size_rems    f32  = 0.625
	border_px    f32  = 2
	rounded_full bool = true
	bottom_rems  f32  = -0.125
	right_rems   f32  = -0.125
}

pub struct RenderedIconWithIndicator implements Owned {
pub:
	icon      RenderedIcon
	relative  bool = true
	indicator ?RenderedIndicator
}

pub fn (icon IconWithIndicator) render(theme &Theme) RenderedIconWithIndicator {
	mut owned := icon
	border_color := owned.border_color or { theme.elevated_surface_background }
	mut result := ?RenderedIndicator(none)
	if indicator := owned.indicator_value {
		result = RenderedIndicator{ indicator: indicator, color: indicator.color.resolve(theme), border_color: border_color }
	}
	return RenderedIconWithIndicator{ icon: owned.icon.render(theme), indicator: result }
}

pub fn scope() string { return 'Images' }

pub fn description() string {
	return 'A versatile icon component that supports SVG and image-based icons with customizable size, color, and transformations.'
}

pub struct PreviewEntry implements Owned {
pub:
	label          string
	icon           RenderedIcon
	width_rems     f32 = 6
	padding_rems   f32 = 0.375
	gap_rems       f32 = 0.5
	border_px      f32 = 1
	border_color   Hsla
	background     Hsla
	rounded_small  bool = true
	centered       bool = true
	label_xsmall   bool = true
	truncate_label bool = true
	min_width_zero bool = true
}

pub struct Preview implements Owned {
pub:
	vertical_gap_rems f32    = 1.5
	sizes_title       string = 'Sizes'
	sizes_example     string = 'XSmall, Small, Default, Large'
	sizes_gap_rems    f32    = 0.25
	sizes             []RenderedIcon
	all_title         string = 'All Icons'
	all_cache_name    string = 'all icons'
	all_wrap          bool   = true
	all_gap_rems      f32    = 0.5
	all_icons         []PreviewEntry
}

pub fn preview(catalog &Catalog, theme &Theme) !Preview {
	mut sizes := []RenderedIcon{}
	for size in [IconSizeKind.xsmall, .small, .medium, .xlarge] {
		icon := new_icon(star, catalog)!
		sizes << icon.size(IconSize{ kind: size }).render(theme)
	}
	mut all_icons := []PreviewEntry{}
	for definition in catalog.definitions {
		icon := new_icon(definition.name, catalog)!
		all_icons << PreviewEntry{
			label:        definition.display_name.clone()
			icon:         icon.render(theme)
			border_color: theme.border_variant
			background:   theme.element_disabled
		}
	}
	return Preview{ sizes: sizes, all_icons: all_icons }
}
