// SPDX-License-Identifier: GPL-3.0-or-later
module docspreprocessor

import aidiscovery
import keymapfile
import os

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
	trimmed := root.trim_right('/\\')
	if *path == trimmed { return &path[path.len..] }
	if path.starts_with(trimmed) && path.len > trimmed.len && (*path)[trimmed.len] in [
		u8(`/`),
		`\\`,
	] {
		return &path[trimmed.len + 1..]
	}
	return path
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
			result << aidiscovery.BookItem{ kind: kind, name: item.chapter.name.clone(), content: item.chapter.content.clone(), source_path: if path := item.chapter.source_path {
				?string(path.clone())
			} else {
				?string(none)
			} }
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
			if info.get_filetype() == .regular && os.file_ext(path) == '.html' && name != 'toc.html' {
				files << path.clone()
			}
		}
	}
	items := discovery_items(&context.book)
	pages := aidiscovery.docs_pages(&items)!
	url := site_url(environment)
	aidiscovery.write_ai_discovery_artifacts(&pages, &root_dir, &url)!
	for file in files {
		original := os.read_file(file)!
		mut contents := original.clone()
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
						message := 'Unrecognized frontmatter key: ${kind} in ${*pretty_path(&file, &root_dir)}'
						host.warning(&message)
					}
				}
			}
			contents = contents[..start] + contents[end..]
		}
		meta_description := description or {
			message := 'No meta description found for ${*pretty_path(&file, &root_dir)}'
			host.warning(&message)
			default_description.clone()
		}
		page_path := pretty_path(&file, &root_dir)
		page_title := extract_title_from_page(&contents, page_path)!
		meta_title := title or { default_title.clone() }
		full_title := page_title + ' | ' + meta_title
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
