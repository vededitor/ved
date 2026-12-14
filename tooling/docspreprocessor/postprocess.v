// SPDX-License-Identifier: GPL-3.0-or-later
module docspreprocessor

import tooling.aidiscovery
import modules.settings.keymapfile
import os
import modules.foundation.utilpaths

pub struct TitlePattern {}

pub fn title_regex() TitlePattern { return TitlePattern{} }

// Immutable pattern equivalent to OnceLock<Regex>; there is no mutable cache
// and captures own their bytes instead of borrowing a temporary matcher.
fn (pattern &TitlePattern) find(contents &string) ?(int, int, string) {
	mut offset := 0
	for offset < contents.len {
		relative := contents[offset..].index('<title>') or { return none }
		start := offset + relative
		offset = start + 7
		end := contents[offset..].index('</title>') or { return none }
		body := contents[offset..offset + end].trim(rust_whitespace)
		if !body.contains('\n') { return start, offset + end + 8, body }
	}
	return none
}

pub fn pretty_path['a](path &'a string, root &string) &'a string {
	return pretty_path_for_style(path, root, native_path_style())
}

fn native_path_style() utilpaths.PathStyle {
	$if windows {
		return .windows
	}
	return .unix
}

// Path::strip_prefix compares complete components in the native platform's
// syntax. Components normalize separators and nonleading dots for comparison;
// the returned view retains interior bytes from the original borrowed path.
fn pretty_path_for_style['a](path &'a string, root &string, style utilpaths.PathStyle) &'a string {
	value := utilpaths.Path{ raw: path.clone(), style: style }
	prefix := utilpaths.Path{ raw: root.clone(), style: style }
	if !utilpaths.path_starts_with(&value, &prefix) { return path }
	parts := utilpaths.components(&value)
	base := utilpaths.components(&prefix)
	if base.values.len == parts.values.len { return &path[path.len..] }
	// Components::as_path trims ignored trailing components, while preserving
	// the original root and leading separators when no prefix was consumed.
	start := parts.values[base.values.len].start
	end := parts.values.last().end
	return &path[start..end]
}

pub fn extract_title_from_page(contents &string, path &string) !string {
	pattern := title_regex()
	_, _, title := pattern.find(contents) or { return error('Failed to find title in ${*path}') }
	return title.trim(rust_whitespace).trim_string_right('- Zed').trim(rust_whitespace)
}

fn metadata_match(contents &string) ?(int, int, string) {
	prefix := '<!-- ZED_META '
	mut offset := 0
	for offset < contents.len {
		relative := contents[offset..].index(prefix) or { return none }
		start := offset + relative
		body := start + prefix.len
		line_end := contents[body..].index('\n') or { contents.len - body }
		line := contents[body..body + line_end]
		if suffix := line.last_index(' -->') { return start, body + suffix + 4, line[..suffix] }
		offset = body
	}
	return none
}

pub fn site_url(environment &Environment) string {
	if configured := environment.site_url {
		if configured.trim(rust_whitespace).len > 0 { return configured.clone() }
	}
	return match environment.docs_channel {
		'nightly' { '/docs/nightly/' }
		'preview' { '/docs/preview/' }
		else { '/docs/' }
	}
}

fn discovery_items(book &Book) []aidiscovery.BookItem {
	mut result := []aidiscovery.BookItem{}
	for item in book.items {
		kind := match item.kind {
			.chapter { aidiscovery.BookItemKind.chapter }
			.part_title { aidiscovery.BookItemKind.part_title }
			.separator { aidiscovery.BookItemKind.separator }
		}
		if item.kind == .chapter {
			result << aidiscovery.BookItem{
				kind:        kind
				name:        item.chapter.name.clone()
				content:     item.chapter.content.clone()
				source_path: if path := item.chapter.source_path {
					?string(path.clone())
				} else {
					?string(none)
				}
			}
		} else {
			result << aidiscovery.BookItem{ kind: kind, name: item.name.clone() }
		}
	}
	return result
}

pub fn handle_postprocessing(mut context RenderContext, environment &Environment, host &Host) ! {
	settings := context.outputs['zed-html'] or { return error('zed-html output defined') }
	options := settings.clone()
	default_description := options.default_description or { return error('Default description not found') }
	default_title := options.default_title or { return error('Default title not found') }
	context.outputs.delete('zed-html')
	context.outputs['html'] = options.clone()
	host.render(mut context)!
	root_dir := context.destination.clone()
	mut files := []string{cap: 128}
	mut queue := [root_dir.clone()]
	for queue.len > 0 {
		directory := queue.pop()
		entries := os.ls(directory) or { return error('failed to read docs dir: ${err}') }
		for name in entries {
			path := os.join_path(directory, name)
			// Rust DirEntry::file_type does not follow symbolic links.
			info := os.lstat(path.clone()) or { return error('Failed to determine file type: ${err}') }
			if info.get_filetype() == .directory { queue << path.clone() }
			if info.get_filetype() == .regular && os.file_ext(path) == '.html' {
				if name == 'toc.html' {
					text := utilpaths.lossy_os(&path, native_path_style())
					render_log(host, .info, 'Ignoring ${text}')
				} else {
					files << path.clone()
				}
			}
		}
	}
	render_log(host, .info, 'Processing ${files.len} `.html` files')
	items := discovery_items(&context.book)
	pages := aidiscovery.docs_pages(&items)!
	url := site_url(environment)
	aidiscovery.write_ai_discovery_artifacts(&pages, &root_dir, &url)!
	for file in files {
		original := os.read_file(file)!
		mut contents := original.clone()
		page_path := pretty_path(&file, &root_dir)
		diagnostic_path := log_path(page_path)
		mut description := ?string(none)
		mut title := ?string(none)
		if start, end, metadata := metadata_match(&contents) {
			data := keymapfile.parse_json(&metadata, false) or { return error('Failed to deserialize metadata: ${err}') }
			if data.kind != .object_value {
				return error('Failed to deserialize metadata: expected string map')
			}
			for i, kind in data.keys {
				value := &data.children[i]
				if value.kind != .string_value {
					return error('Failed to deserialize metadata: expected string value')
				}
				match kind {
					'description' { description = value.text.clone() }
					'title' { title = value.text.clone() }
					else {
						render_log(host, .warning, 'Unrecognized frontmatter key: ${kind} in ${diagnostic_path}')
					}
				}
			}
			contents = contents[..start] + contents[end..]
		}
		meta_description := description or {
			render_log(host, .warning, 'No meta description found for ${diagnostic_path}')
			default_description.clone()
		}
		page_title := extract_title_from_page(&contents, page_path)!
		meta_title := title or {
			render_log(host, .debug, 'No meta title found for ${diagnostic_path}')
			default_title.clone()
		}
		full_title := page_title + ' | ' + meta_title
		render_log(host, .trace, 'Updating ${diagnostic_path}')
		contents = contents.replace('#description#', meta_description).replace('#amplitude_key#', environment.amplitude_key).replace('#consent_io_instance#', environment.consent_io_instance)
		noindex := if environment.docs_channel in ['nightly', 'preview'] {
			'<meta name="robots" content="noindex, nofollow">'
		} else {
			''
		}
		contents = contents.replace('#noindex#', noindex)
		contents = aidiscovery.rewrite_docs_links(&contents, &url)
		contents = aidiscovery.add_markdown_alternate_link(&contents, &file, &root_dir, &url)
		pattern := title_regex()
		if start, end, _ := pattern.find(&contents) {
			contents = contents[..start] + '<title>' + full_title + '</title>' + contents[end..]
		}
		os.write_file(file.clone(), contents)!
	}
	if options.has_redirects {
		aidiscovery.write_markdown_redirect_aliases(&root_dir, &options.redirects, &url)!
		aidiscovery.write_pages_redirects(&root_dir, &options.redirects, &url)!
	}
}
