// vtest vflags: -ownership
module uicolor

fn swatch(value f32) Hsla { return Hsla{h: value, l: 0.5} }

fn test_every_semantic_mapping_and_copy_payload() {
	palette := Palette{
		text: swatch(1), text_muted: swatch(2), created: swatch(3), modified: swatch(4),
		conflict: swatch(5), ignored: swatch(6), debugger_accent: swatch(7), deleted: swatch(8),
		text_disabled: swatch(9), hidden: swatch(10), hint: swatch(11), info: swatch(12),
		text_placeholder: swatch(13), text_accent: swatch(14), error: swatch(15), success: swatch(16),
		version_control_added: swatch(17), version_control_conflict: swatch(18),
		version_control_deleted: swatch(19), version_control_ignored: swatch(20),
		version_control_modified: swatch(21), warning: swatch(22), players: [swatch(23), swatch(24)]
	}
	kinds := [ColorKind.default_color, .muted, .created, .modified, .conflict, .ignored, .debugger,
		.deleted, .disabled, .hidden, .hint, .info, .placeholder, .accent, .error, .success,
		.version_control_added, .version_control_conflict, .version_control_deleted,
		.version_control_ignored, .version_control_modified, .warning]
	for i, kind in kinds { assert semantic_color(kind).color(&palette).h == f32(i + 1) }
	assert semantic_color(.selected).color(&palette) == palette.text_accent
	assert player_color(3).color(&palette).h == 24
	custom := from_hsla(swatch(30))
	copy := custom
	assert custom.color(&palette) == copy.color(&palette)
	assert custom.color(&palette).h == 30
}

fn test_preview_exact_groups_labels_and_documentation() {
	view := preview()
	assert view.vertical && view.gap == 6
	assert view.groups.len == 3
	assert view.groups[0].title == 'Text Colors'
	assert view.groups[1].title == 'Status Colors'
	assert view.groups[2].title == 'Version Control Colors'
	assert view.groups[0].items[0].name == 'Default'
	assert view.groups[0].items[0].label == 'Default text color'
	assert view.groups[2].items[3].color.kind == .conflict
	for group in view.groups { for item in group.items { assert item.description.len > 0 } }
	assert scope() == 'Utilities'
	assert description().contains('consistent meaning')
	assert variant_docs(.custom).contains('HIGHLY')
}
