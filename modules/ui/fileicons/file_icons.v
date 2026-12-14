// SPDX-License-Identifier: GPL-3.0-or-later
module fileicons

import encoding.utf8
import modules.theme.icontheme
import sync.arc
import modules.foundation.utilpaths

// Typed App/GlobalTheme/ThemeRegistry boundary. The active theme is mandatory;
// an absent default represents the registry's failed default-theme lookup.
pub struct ThemeContext {
pub:
	active arc.Arc[icontheme.IconTheme]
	default_theme ?arc.Arc[icontheme.IconTheme]
}

pub struct FileIcons {
	icon_theme arc.Arc[icontheme.IconTheme]
}

/// What a panel draws ahead of a directory's name, in render order.
pub struct FolderIndicators {
pub:
	chevron ?arc.Arc[string]
	icon ?arc.Arc[string]
}

pub enum FolderIndicator { icon chevron both }

pub fn get(cx &ThemeContext) FileIcons { return FileIcons{icon_theme:cx.active.clone()} }

pub fn get_icon(path &string, cx &ThemeContext) ?arc.Arc[string] {
	this := get(cx)
	// TODO: Associate a type with the languages and have the file's language
	//       override these associations
	if name := file_name(path) {
		// check if file name is in suffixes
		// e.g. catch file named `eslint.config.js` instead of `.eslint.config.js`
		if icon := this.icon_from_suffix(&name,cx) { return icon }
		mut typ := name.clone()
		mut first_prefix := ''.to_owned()
		mut has_first_prefix := false
		for {
			dot := typ.index('.') or { break }
			if !has_first_prefix {
				first_prefix = typ[..dot]
				has_first_prefix = true
			}
			suffix := typ[dot+1..]
			if icon := this.icon_from_suffix(&suffix,cx) { return icon }
			typ = suffix
		}
		if has_first_prefix {
			if icon := this.icon_from_suffix(&first_prefix,cx) {
				// check if stem (before first dot) is in stems
				// e.g. catch file named `Dockerfile.prod` or `Podfile.lock`
				return icon
			}
		}
	}
	// handle cases where the file extension is made up of multiple important
	// parts (e.g Component.stories.tsx) that refer to an alternative icon style
	if suffix := multiple_extensions(path) {
		if icon := this.icon_from_suffix(&suffix,cx) { return icon }
	}
	// primary case: check if the files extension or the hidden file name
	// matches some icon path
	if suffix := extension_or_hidden_file_name(path) {
		if icon := this.icon_from_suffix(&suffix,cx) { return icon }
	}
	// this _should_ only happen when the file is hidden (has leading '.')
	// and is not a "special" file we have an icon (e.g. not `.eslint.config.js`)
	// that should be caught above. In the remaining cases, we want to check
	// for a normal supported extension e.g. `.data.json` -> `json`
	if extension := file_extension(path) {
		if icon := this.icon_from_suffix(&extension,cx) { return icon }
	}
	default_type := 'default'
	return this.get_icon_for_type(&default_type,cx)
}

fn (this &FileIcons) icon_from_suffix(suffix &string, cx &ThemeContext) ?arc.Arc[string] {
	theme := this.icon_theme.get()
	if typ := theme.file_stems[*suffix] { return this.get_icon_for_type(&typ,cx) }
	if typ := theme.file_suffixes[*suffix] { return this.get_icon_for_type(&typ,cx) }
	return none
}

pub fn default_icon_theme(cx &ThemeContext) ?arc.Arc[icontheme.IconTheme] {
	return cx.default_theme?.clone()
}

pub fn (this &FileIcons) get_icon_for_type(typ &string, cx &ThemeContext) ?arc.Arc[string] {
	if icon := icon_for_type_in_theme(&cx.active,typ) { return icon }
	if theme := default_icon_theme(cx) { return icon_for_type_in_theme(&theme,typ) }
	return none
}

pub fn icon_for_type_in_theme(theme &arc.Arc[icontheme.IconTheme], typ &string) ?arc.Arc[string] {
	data := theme.get()
	if *typ in data.file_icons {
		return data.file_icons[*typ].path.clone()
	}
	return none
}

pub fn get_folder_icon(expanded bool, path &string, cx &ThemeContext) ?arc.Arc[string] {
	if icon := folder_icon_in_theme(&cx.active,path,expanded) { return icon }
	if theme := default_icon_theme(cx) {
		if icon := folder_icon_in_theme(&theme,path,expanded) { return icon }
	}
	// If we can't find a specific folder icon for the folder at the given path, fall back to the generic folder
	// icon.
	return get_generic_folder_icon(expanded,cx)
}

pub fn folder_icon_in_theme(theme &arc.Arc[icontheme.IconTheme], path &string, expanded bool) ?arc.Arc[string] {
	filename := file_name(path) or { return none }
	name := utilpaths.trim_unicode(&filename)
	if name.len == 0 { return none }
	data := theme.get()
	if name !in data.named_directory_icons { return none }
	if expanded {
		return data.named_directory_icons[name].expanded?.clone()
	}
	return data.named_directory_icons[name].collapsed?.clone()
}

pub fn get_generic_folder_icon(expanded bool, cx &ThemeContext) ?arc.Arc[string] {
	if icon := generic_folder_icon_in_theme(&cx.active,expanded) { return icon }
	if theme := default_icon_theme(cx) { return generic_folder_icon_in_theme(&theme,expanded) }
	return none
}

pub fn generic_folder_icon_in_theme(theme &arc.Arc[icontheme.IconTheme], expanded bool) ?arc.Arc[string] {
	data := theme.get()
	if expanded {
		return data.directory_icons.expanded?.clone()
	}
	return data.directory_icons.collapsed?.clone()
}

pub fn get_chevron_icon(expanded bool, cx &ThemeContext) ?arc.Arc[string] {
	if icon := chevron_icon_in_theme(&cx.active,expanded) { return icon }
	if theme := default_icon_theme(cx) { return chevron_icon_in_theme(&theme,expanded) }
	return none
}

pub fn chevron_icon_in_theme(theme &arc.Arc[icontheme.IconTheme], expanded bool) ?arc.Arc[string] {
	data := theme.get()
	if expanded {
		return data.chevron_icons.expanded?.clone()
	}
	return data.chevron_icons.collapsed?.clone()
}

/// Resolves what a panel should draw ahead of a directory's name. Shared by every
/// panel that exposes a `folder_indicator` setting so they stay in agreement.
pub fn get_folder_indicators(indicator FolderIndicator, expanded bool, path &string, cx &ThemeContext) FolderIndicators {
	chevron := if indicator in [.chevron,.both] { get_chevron_icon(expanded,cx) } else { ?arc.Arc[string](none) }
	icon := if indicator in [.icon,.both] { get_folder_icon(expanded,path,cx) } else { ?arc.Arc[string](none) }
	return FolderIndicators{chevron:chevron,icon:icon}
}

// Standard Path and util::paths adapters preserve UTF-8 refusal and host path
// components, including Windows drive, UNC and verbatim prefixes. Their returned
// substrings own storage; lookups only borrow them.
fn file_name(path &string) ?string {
	return file_name_for_style(path,utilpaths.local_style())
}

fn file_name_for_style(path &string, style utilpaths.PathStyle) ?string {
	parsed := utilpaths.path(path.clone(),style)
	name := utilpaths.file_name(&parsed)
	if !name.found || !utf8.validate_str(name.text) { return none }
	return name.text.clone()
}
fn multiple_extensions(path &string) ?string {
	name := file_name(path) or { return none }
	parts := name.split('.')
	if parts.len < 3 { return none }
	return parts[1..].join('.')
}
fn extension_or_hidden_file_name(path &string) ?string {
	name := file_name(path) or { return none }
	if name.starts_with('.') { return name[1..] }
	if pos := name.last_index('.') { return name[pos+1..] }
	return name
}
fn file_extension(path &string) ?string {
	name := file_name(path) or { return none }
	pos := name.last_index('.') or { return none }
	if pos == 0 { return none }
	return name[pos+1..]
}
