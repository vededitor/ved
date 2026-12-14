module aidiscovery

import os
import json2
import encoding.utf8

const rust_whitespace = '\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000'

// mdbook is a sibling dependency. These owned records preserve its iterator's
// chapter/part ordering; callers flatten nested book items in preorder.
pub enum BookItemKind {
	chapter
	part_title
	separator
}

pub struct BookItem {
pub:
	kind        BookItemKind
	name        string
	content     string
	source_path ?string
}

pub struct DocsPage {
pub:
	section     string
	title       string
	description ?string
	source_path string
	content     string
}

pub struct Redirect {
pub:
	source      string
	destination string
}

pub fn write_ai_discovery_artifacts(pages &[]DocsPage, destination &string, site_url &string) ! {
	copy_markdown_sources(destination, site_url, pages)!
	write_llms_txt(destination, site_url, pages)!
	write_sitemap_xml(destination, site_url, pages)!
}

pub fn docs_pages(book &[]BookItem) ![]DocsPage {
	mut pages := []DocsPage{}
	mut section := 'Docs'.to_owned()
	for item in book {
		if item.kind != .chapter {
			if item.kind == .part_title { section = item.name.clone() }
			continue
		}
		path := item.source_path or { continue }
		if path == 'SUMMARY.md' { continue }
		pages << DocsPage{ section: section.clone(), title: item.name.clone(), description: docs_page_description(&item.content), source_path: path.clone(), content: item.content.clone() }
	}
	return pages
}

fn join_path(base &string, child &string) string {
	if os.is_abs_path(*child) { return child.clone() }
	return os.join_path(*base, *child)
}

pub fn copy_markdown_sources(destination &string, site_url &string, pages &[]DocsPage) ! {
	for page in pages {
		path := join_path(destination, &page.source_path)
		parent := os.dir(path.clone())
		os.mkdir_all(parent) or { return error('failed to create markdown destination ${parent}: ${err}') }
		source := markdown_source_contents(&page.content)
		contents := rewrite_docs_links(&source, site_url)
		os.write_file(path.clone(), add_llms_markdown_directive(&contents, site_url)) or { return error('failed to write markdown page ${page.source_path} to ${path}: ${err}') }
	}
	getting_started := os.join_path(*destination, 'getting-started.md')
	if os.exists(getting_started) {
		os.cp(getting_started, os.join_path(*destination, 'index.md')) or { return error('failed to write index.md markdown alias: ${err}') }
	}
}

// The Rust OnceLock stores an immutable regular expression. This immutable
// matcher implements the same first-match, single-line, greedy capture without
// an allocation or mutable regular-expression cache.
struct FrontMatterPattern {}

fn front_matter_comment_regex() FrontMatterPattern { return FrontMatterPattern{} }

fn (pattern &FrontMatterPattern) find(contents &string) ?(int, int, string) {
	prefix := '<!-- ZED_META '
	mut offset := 0
	for offset < contents.len {
		relative := contents[offset..].index(prefix) or { return none }
		start := offset + relative
		body_start := start + prefix.len
		end_of_line := contents[body_start..].index('\n') or { contents.len - body_start }
		line := contents[body_start..body_start + end_of_line]
		if suffix := line.last_index(' -->') {
			return start, body_start + suffix + 4, line[..suffix]
		}
		offset = body_start
	}
	return none
}

pub fn markdown_source_contents(contents &string) string {
	pattern := front_matter_comment_regex()
	if start, end, _ := pattern.find(contents) {
		return (contents[..start] + contents[end..]).trim_left(rust_whitespace)
	}
	return contents.trim_left(rust_whitespace)
}

pub fn docs_page_metadata(contents &string) ?map[string]string {
	pattern := front_matter_comment_regex()
	_, _, value := pattern.find(contents) or { return none }
	return json2.decode[map[string]string](value) or { return none }
}

pub fn docs_page_description(contents &string) ?string {
	metadata := docs_page_metadata(contents) or { return none }
	value := metadata['description'] or { return none }
	description := normalize_description(&value)
	if description == '' { return none }
	return description
}

pub fn write_llms_txt(destination &string, site_url &string, pages &[]DocsPage) ! {
	mut contents := '# Zed Docs\n\n> Official Zed documentation index with links to Markdown versions of each docs page.\n\nUse these links for concise Markdown copies of Zed documentation pages. Each linked page mirrors the corresponding `/docs/*.html` page without site navigation or styling.\n\n'.to_owned()
	mut section := ''
	mut has_section := false
	for page in pages {
		if !has_section || section != page.section {
			if has_section { contents += '\n' }
			contents += '## ' + markdown_text(&page.section) + '\n\n'
			section = page.section.clone()
			has_section = true
		}
		contents += '- [' + markdown_text(&page.title) + '](' + absolute_docs_url(site_url, &page.source_path) + ')'
		if description := page.description { contents += ': ' + markdown_text(&description) }
		contents += '\n'
	}
	os.write_file(os.join_path(*destination, 'llms.txt'), contents) or { return error('failed to write llms.txt: ${err}') }
}

pub fn markdown_text(value &string) string {
	return value.replace('\\', '\\\\').replace('[', '\\[').replace(']', '\\]')
}

fn with_extension(path &string, extension &string) string {
	name := os.file_name(*path)
	if dot := name.last_index('.') {
		if dot > 0 { return path[..path.len - name.len + dot] + '.' + *extension }
	}
	return *path + '.' + *extension
}

pub fn write_sitemap_xml(destination &string, site_url &string, pages &[]DocsPage) ! {
	mut contents := '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'.to_owned()
	for page in pages {
		extension := 'html'
		path := with_extension(&page.source_path, &extension)
		url := absolute_docs_url(site_url, &path)
		contents += '  <url><loc>' + xml_escape(&url) + '</loc></url>\n'
	}
	contents += '</urlset>\n'
	os.write_file(os.join_path(*destination, 'sitemap.xml'), contents) or { return error('failed to write sitemap.xml: ${err}') }
}

pub fn write_pages_redirects(destination &string, redirects &[]Redirect, site_url &string) ! {
	if *destination == '/' || *destination == '' { return }
	deploy_root := os.dir(*destination)
	mut contents := ''.to_owned()
	internal_site := '/docs/'
	for redirect in redirects {
		source := docs_path(&internal_site, &redirect.source)
		target := redirect_destination(site_url, &redirect.destination)
		contents = write_redirect_line(&contents, &source, &target)
		if stripped := strip_html_suffix(&redirect.source) {
			stripped_target := strip_html_suffix(&redirect.destination) or { redirect.destination.clone() }
			extensionless_source := docs_path(&internal_site, &stripped)
			extensionless_target := redirect_destination(site_url, &stripped_target)
			contents = write_redirect_line(&contents, &extensionless_source, &extensionless_target)
		}
		if markdown_source := html_path_to_markdown(&redirect.source) {
			if markdown_target := html_path_to_markdown(&redirect.destination) {
				source_url := docs_path(&internal_site, &markdown_source)
				target_url := redirect_destination(site_url, &markdown_target)
				contents = write_redirect_line(&contents, &source_url, &target_url)
			}
		}
	}
	os.write_file(os.join_path(deploy_root, '_redirects'), contents) or { return error('failed to write Cloudflare Pages _redirects: ${err}') }
}

pub fn write_markdown_redirect_aliases(destination &string, redirects &[]Redirect, site_url &string) ! {
	for redirect in redirects {
		source_markdown := html_path_to_markdown(&redirect.source) or { continue }
		target_markdown := html_path_to_markdown(&redirect.destination) or { continue }
		trimmed_source := source_markdown.trim_left('/')
		// trim_start_matches("/docs/") removes repeated occurrences, not a set of characters.
		mut trimmed_target := target_markdown.clone()
		for trimmed_target.starts_with('/docs/') { trimmed_target = trimmed_target[6..] }
		source_path := join_path(destination, &trimmed_source)
		target_path := join_path(destination, &trimmed_target)
		if !os.exists(target_path) { continue }
		parent := os.dir(source_path.clone())
		os.mkdir_all(parent) or { return error('failed to create markdown alias directory ${parent}: ${err}') }
		llms_file := 'llms.txt'
		llms_url := docs_url(site_url, &llms_file)
		target_url := redirect_destination(site_url, &target_markdown)
		contents := '# Moved\n\n> For the complete documentation index and Markdown links, see [llms.txt](${llms_url}).\n\nThis page moved to [the current docs page](${target_url}).\n'
		os.write_file(source_path.clone(), contents) or { return error('failed to write markdown redirect alias from ${redirect.destination} to ${source_path}: ${err}') }
	}
}

pub fn write_redirect_line(contents &string, source &string, destination &string) string {
	return *contents + *source + ' ' + *destination + ' 301\n'
}

pub fn docs_path(site_url &string, path &string) string {
	trimmed := path.trim_left('/')
	return docs_url(site_url, &trimmed)
}

pub fn redirect_destination(site_url &string, destination &string) string {
	if destination.starts_with('/docs/') {
		path := &destination[6..]
		return docs_url(site_url, path)
	}
	if *destination == '/docs' {
		empty := ''
		return docs_url(site_url, &empty)
	}
	return destination.clone()
}

pub fn strip_html_suffix(path &string) ?string {
	main, fragment := split_fragment(path)
	if !main.ends_with('.html') { return none }
	return main[..main.len - 5] + fragment
}

pub fn html_path_to_markdown(path &string) ?string {
	main, fragment := split_fragment(path)
	if !main.starts_with('/docs/') && main != '/docs' && !main.ends_with('.html') { return none }
	markdown := if main.ends_with('.html') { main[..main.len - 5] } else { main.clone() }
	return markdown + '.md' + fragment
}

pub fn split_fragment(path &string) (string, string) {
	if index := path.index('#') { return path[..index], path[index..] }
	return path.clone(), ''
}

pub fn rewrite_docs_links(contents &string, site_url &string) string {
	stable := 'https://zed.dev/docs/'
	empty := ''
	channel := absolute_docs_url(site_url, &empty)
	if channel == stable { return contents.clone() }
	mut output := ''.to_owned()
	mut offset := 0
	for {
		index := contents[offset..].index(stable) or { break }
		start := offset + index
		output += contents[offset..start]
		offset = start + stable.len
		if contents[offset..].starts_with('preview/') || contents[offset..].starts_with('nightly/') {
			output += stable
		} else {
			output += channel
		}
	}
	output += contents[offset..]
	return output
}

pub fn add_markdown_alternate_link(contents &string, html_file &string, root_dir &string, site_url &string) string {
	root := root_dir.trim_right('/\\')
	prefix := root + os.path_separator
	if !html_file.starts_with(prefix) { return contents.clone() }
	relative := html_file[prefix.len..]
	extension := 'md'
	markdown_path := with_extension(&relative, &extension)
	path := join_path(root_dir, &markdown_path)
	if !os.exists(path) { return contents.clone() }
	url := docs_url(site_url, &markdown_path)
	link := '        <link rel="alternate" type="text/markdown" href="${url}">\n'
	if index := contents.index('</head>') {
		return contents[..index] + link + '    </head>' + contents[index + 7..]
	}
	return contents.clone()
}

pub fn add_llms_markdown_directive(contents &string, site_url &string) string {
	llms_file := 'llms.txt'
	url := docs_url(site_url, &llms_file)
	directive := '> For the complete documentation index and Markdown links, see [llms.txt](${url}).\n\n'
	if contents.starts_with('---\n') {
		if end := contents[4..].index('\n---\n') {
			split := 4 + end + 5
			return contents[..split] + '\n' + directive + contents[split..]
		}
	}
	return directive + *contents
}

pub fn docs_url(site_url &string, path &string) string {
	separator := if site_url.ends_with('/') { '' } else { '/' }
	return *site_url + separator + path.replace('\\', '/')
}

pub fn absolute_docs_url(site_url &string, path &string) string {
	url := docs_url(site_url, path)
	if url.starts_with('http://') || url.starts_with('https://') { return url }
	return 'https://zed.dev' + url
}

pub fn xml_escape(value &string) string {
	return value.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;').replace('"', '&quot;').replace("'", '&apos;')
}

// Rust split_whitespace includes Unicode White_Space, including NEL and NBSP.
fn normalize_description(value &string) string {
	text := value.trim(rust_whitespace).trim('"')
	mut words := []string{}
	mut word := ''.to_owned()
	for character in text.runes() {
		if utf8.is_space(character) {
			if word != '' {
				words << word.clone()
				word = ''
			}
		} else {
			word += character.str()
		}
	}
	if word != '' { words << word }
	return words.join(' ')
}
