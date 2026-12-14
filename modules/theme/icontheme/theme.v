// SPDX-License-Identifier: GPL-3.0-or-later
module icontheme

import sync.arc

// Appearance is the typed boundary for the sibling theme crate.
pub enum Appearance { light dark }

/// An icon theme.
pub struct IconTheme {
pub:
	/// The unique ID for the icon theme.
	id string
	/// The name of the icon theme.
	name arc.Arc[string]
	/// The appearance of the icon theme (e.g., light or dark).
	appearance Appearance
	/// The icons used for directories.
	directory_icons DirectoryIcons
	/// The icons used for named directories.
	named_directory_icons map[string]DirectoryIcons
	/// The icons used for chevrons.
	chevron_icons ChevronIcons
	/// The mapping of file stems to their associated icon keys.
	file_stems map[string]string
	/// The mapping of file suffixes to their associated icon keys.
	file_suffixes map[string]string
	/// The mapping of icon keys to icon definitions.
	file_icons map[string]IconDefinition
}

/// The icons used for directories.
pub struct DirectoryIcons implements IClone {
pub:
	/// The path to the icon to use for a collapsed directory.
	collapsed ?arc.Arc[string]
	/// The path to the icon to use for an expanded directory.
	expanded ?arc.Arc[string]
}

/// The icons used for chevrons.
pub struct ChevronIcons {
pub:
	/// The path to the icon to use for a collapsed chevron.
	collapsed ?arc.Arc[string]
	/// The path to the icon to use for an expanded chevron.
	expanded ?arc.Arc[string]
}

/// An icon definition.
pub struct IconDefinition {
pub:
	/// The path to the icon file.
	path arc.Arc[string]
}

pub struct Association {
pub:
	key string
	values []string
}

/// Returns a mapping of file associations to icon keys.
pub fn icon_keys_by_association(associations_by_icon_key &[]Association) map[string]string {
	mut result := map[string]string{}
	for association in associations_by_icon_key {
		for value in association.values {
			result[value.clone()] = association.key.clone()
		}
	}
	return result
}

/// The name of the default icon theme.
pub const default_icon_theme_name = 'Zed (Default)'

// The LazyLock initializer is pure and infallible. This process-lifetime
// constant owns the same Arc allocation returned by every default lookup.
const default_theme = create_default_theme()

fn create_default_theme() arc.Arc[IconTheme] {
	stem_associations := file_stem_associations()
	suffix_associations := file_suffix_associations()
	paths := file_icon_paths()
	mut icons := map[string]IconDefinition{}
	for key, path in paths {
		icons[key.clone()] = IconDefinition{path: arc.new(path.clone())}
	}
	return arc.new(IconTheme{
		id: 'zed'.to_owned()
		name: arc.new(default_icon_theme_name.to_owned())
		appearance: .dark
		directory_icons: DirectoryIcons{
			collapsed: arc.new('icons/file_icons/folder.svg'.to_owned())
			expanded: arc.new('icons/file_icons/folder_open.svg'.to_owned())
		}
		named_directory_icons: map[string]DirectoryIcons{}
		chevron_icons: ChevronIcons{
			collapsed: arc.new('icons/file_icons/chevron_right.svg'.to_owned())
			expanded: arc.new('icons/file_icons/chevron_down.svg'.to_owned())
		}
		file_stems: icon_keys_by_association(&stem_associations)
		file_suffixes: icon_keys_by_association(&suffix_associations)
		file_icons: icons
	})
}

/// Returns the default icon theme.
pub fn default_icon_theme() arc.Arc[IconTheme] {
	return default_theme.clone()
}

// Match the full name and then progressively shorter extensions before
// falling back to the stem. This covers names such as .prettier.config.js.
pub fn default_file_icon_path(name &string) string {
	theme := default_theme.get()
	if path := theme.associated_icon_path(name) { return path }
	mut stem_end := -1
	for index in 0 .. name.len {
		if (*name)[index] != `.` { continue }
		if stem_end < 0 { stem_end = index }
		suffix := (*name)[index + 1..]
		if path := theme.associated_icon_path(&suffix) { return path }
	}
	if stem_end > 0 {
		stem := (*name)[..stem_end]
		if path := theme.associated_icon_path(&stem) { return path }
	}
	return 'icons/file_icons/file.svg'.to_owned()
}

fn (theme &IconTheme) associated_icon_path(name &string) ?string {
	key := theme.file_stems[*name] or { theme.file_suffixes[*name] or { return none } }
	defer { drop_owned(key) }
	icon := theme.file_icons[key] or { return none }
	defer { drop_owned(icon.path) }
	return icon.path.get().clone()
}
