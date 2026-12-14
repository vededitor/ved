module uiicon

import sync.arc

#include "@VMODROOT/modules/ui/uiicon/ownership_checks/counters.h"

fn C.uiicon_reset_counts()
fn C.uiicon_release(token u64)
fn C.uiicon_fetch()
fn C.uiicon_release_count(token u64) int
fn C.uiicon_fetch_count() int

fn test_sizes_and_dynamic_spacing() {
	metrics := Metrics{ rem_size: 20, base00: 1, base02: 3 }
	assert IconSize{ kind: .indicator }.rems() == 0.625
	assert IconSize{ kind: .xsmall }.rems() == 0.75
	assert IconSize{ kind: .small }.rems() == 0.875
	assert IconSize{}.rems() == 1
	assert IconSize{ kind: .xlarge }.rems() == 3
	assert IconSize{ kind: .indicator }.square(metrics) == 14.5
	assert IconSize{ kind: .medium }.square(metrics) == 26
	assert IconSize{ kind: .custom, custom_rems: 2 }.square(metrics) == 120
}

fn test_provider_mapping_and_catalog_lookup() {
	github_name := 'GitHub'
	chromium_name := 'Chromium'
	forgejo_name := 'Forgejo Self-Hosted'
	unknown_name := 'unknown'
	assert git_hosting_provider_icon(&github_name) == github
	assert git_hosting_provider_icon(&chromium_name) == gerrit
	assert git_hosting_provider_icon(&forgejo_name) == forgejo
	assert git_hosting_provider_icon(&unknown_name) == link
	catalog := Catalog{ definitions: [IconDefinition{ name: star, path: 'icons/star.svg', display_name: 'Star' }] }
	icon := new_icon(star, &catalog) or { panic(err) }
	node := icon.render(&Theme{})
	assert node.source.get().kind == .embedded
	assert node.source.get().path == 'icons/star.svg'
	if _ := new_icon(github, &catalog) {
		assert false
	}
}

fn test_svg_and_raster_render_branches() {
	theme := Theme{ text: Hsla{ l: 0.2 }, accent: Hsla{ h: 0.7 } }
	transform := Transformation{ x_offset: 4 }
	svg_icon := from_external_svg('/theme/color.svg').color(IconColor{ kind: .accent })
		.group_hover_color(IconColor{ kind: .default_ }).custom_size(2).transform(transform).animate_rotation(milliseconds(900))
	svg := svg_icon.render(&theme)
	assert svg.source.get().kind == .external_svg
	assert svg.transformation.x_offset == 4
	assert (svg.rotation_period or { Duration{} }) == milliseconds(900)
	assert (svg.group_hover_color or { Hsla{} }).l == 0.2
	assert svg.size_rems == 2 && svg.flex_none && svg.color.h == 0.7
	raster := from_path('/theme/picture.png').group_hover_color(IconColor{ kind: .accent })
		.transform(transform).animate_rotation(milliseconds(900)).render(&theme)
	assert raster.source.get().kind == .external
	assert raster.transformation.x_offset == 0 && raster.rotation_period == none
	assert raster.group_hover_color == none
	exact_period := duration(2, 987654321) or { panic(err) }
	precise := from_path('icons/precise.svg').animate_rotation(exact_period).render(&theme)
	assert (precise.rotation_period or { Duration{} }) == exact_period
	assert (precise.rotation_period or { Duration{} }).subsec_nanos() == 987654321
}

fn make_source_survivor() (Icon, arc.Weak[IconSource]) {
	icon := from_path('icons/owned.svg'.clone())
	weak := icon.source_weak()
	return icon.clone(), weak
}

fn release_survivor(icon Icon) {
	node := icon.render(&Theme{})
	assert node.source.get().path == 'icons/owned.svg'
}

fn test_shared_source_survives_clone_then_expires() {
	icon, weak := make_source_survivor()
	assert icon.source.strong_count() == 1
	release_survivor(icon)
	assert weak.upgrade() == none
}

fn mapping(icon Icon) Icon { return icon.size(IconSize{ kind: .small }) }

fn release_animation(token u64) { C.uiicon_release(token) }

fn test_any_icon_mapping_preserves_animation_ownership() {
	C.uiicon_reset_counts()
	shared := animation(17, release_animation)
	weak := shared.downgrade()
	wrapped := any_from_animated(animated_icon(from_path('icons/star.svg'), shared))
	changed := wrapped.map(mapping)
	shown := changed.render(&Theme{})
	assert shown.animation.len == 1 && shown.animation[0].get().token == 17
	assert shown.icon.size_rems == 0.875
	drop_owned(shown)
	assert weak.upgrade() == none
	assert C.uiicon_release_count(17) == 1
	plain := any_from_icon(from_path('icons/star.svg')).map(mapping).render(&Theme{})
	assert plain.animation.len == 0
}

fn test_indicator_geometry_and_component_preview() {
	theme := Theme{ elevated_surface_background: Hsla{ h: 0.4 }, error: Hsla{ h: 0.1 } }
	icon := icon_with_indicator(from_path('icons/star.svg'), Indicator{}).indicator_color(IconColor{ kind: .error })
	rendered := icon.render(&theme)
	indicator := rendered.indicator or { panic('missing indicator') }
	assert indicator.border_color.h == 0.4 && indicator.color.h == 0.1
	assert indicator.bottom_rems == -0.125 && indicator.right_rems == -0.125
	assert indicator.size_rems == 0.625 && indicator.border_px == 2
	missing := icon_with_indicator(from_path('icons/star.svg'), none).indicator_color(IconColor{ kind: .error })
	assert missing.render(&theme).indicator == none
	catalog := Catalog{ definitions: [IconDefinition{ name: star, path: 'icons/star.svg', display_name: 'Star' }] }
	examples := preview(&catalog, &theme) or { panic(err) }
	assert examples.sizes.len == 4 && examples.sizes[3].size_rems == 3
	assert examples.all_icons.len == 1 && examples.all_icons[0].label == 'Star'
	assert examples.all_wrap && examples.all_cache_name == 'all icons'
}

fn fetch_asset(path string) !AssetRequest {
	assert path == '/theme/icon.png'
	C.uiicon_fetch()
	return AssetRequest{ token: 23, release: release_animation }
}

fn test_preload_only_external_images() {
	C.uiicon_reset_counts()
	loader := AssetLoader{ fetch: fetch_asset }
	from_path('/theme/icon.png').preload(loader) or { panic(err) }
	from_path('icons/star.svg').preload(AssetLoader{}) or { panic(err) }
	from_external_svg('/theme/vector.svg').preload(AssetLoader{}) or { panic(err) }
	assert C.uiicon_fetch_count() == 1
	assert C.uiicon_release_count(23) == 1
	if _ := from_path('/theme/icon.png').preload(AssetLoader{}) {
		assert false
	}
}
