module aidiscovery

import os

fn test_pages_and_front_matter() {
	s0 := 'Guide'
	s1 := 'Summary'
	s2 := 'SUMMARY.md'
	s3 := 'First'
	s4 := 'first.md'
	s5 := '<!-- ZED_META {"description":"  A   useful guide  "} -->\n# First'
	s6 := 'Draft'
	s7 := ''
	s8 := 'A useful guide'
	s9 := '# First'
	s10 := '<!-- ZED_META {"description":3} -->'
	s11 := '<!-- ZED_META {"description":"  "} -->'
	s12 := '<!-- ZED_META {}\n -->'

	book := [BookItem{ kind: .part_title, name: s0 },
		BookItem{ kind: .chapter, name: s1, source_path: s2 },
		BookItem{ kind: .chapter, name: s3, source_path: s4, content: s5 },
		BookItem{ kind: .chapter, name: s6 }]
	pages := docs_pages(&book) or { panic(err) }
	assert pages.len == 1
	assert pages[0].section == s0
	assert pages[0].description or { s7 } == s8
	assert markdown_source_contents(&pages[0].content) == s9
	assert docs_page_metadata(s10) == none
	assert docs_page_description(s11) == none
	assert markdown_source_contents(s12) == s12
}

fn test_channel_links_and_fragments() {
	s0 := 'https://zed.dev/docs/a https://zed.dev/docs/preview/b https://zed.dev/docs/nightly/c'
	s1 := '/docs/preview/'
	s2 := 'https://zed.dev/docs/preview/a https://zed.dev/docs/preview/b https://zed.dev/docs/nightly/c'
	s3 := 'guide.html#x'
	s4 := ''
	s5 := 'guide.md#x'
	s6 := '/docs/guide#x'
	s7 := '/docs/guide.md#x'
	s8 := 'https://x.test/'
	s9 := '/docs/a.html#fragment'
	s10 := '/docs/a#fragment'
	s11 := '/docs/nightly/'
	s12 := '/docs/a.html'
	s13 := '/docs/nightly/a.html'
	s14 := '/community'
	s15 := '/docs'
	s16 := 'a\\b.md'
	s17 := '/docs/a/b.md'
	s18 := '[\\]'
	s19 := '\\[\\\\\\]'
	s20 := '<a & "b\'">'
	s21 := '&lt;a &amp; &quot;b&apos;&quot;&gt;'

	assert rewrite_docs_links(s0, s1) == s2
	assert html_path_to_markdown(s3) or { s4 } == s5
	assert html_path_to_markdown(s6) or { s4 } == s7
	assert html_path_to_markdown(s8) == none
	assert strip_html_suffix(s9) or { s4 } == s10
	assert redirect_destination(s11, s12) == s13
	assert redirect_destination(s11, s14) == s14
	assert docs_url(s15, s16) == s17
	assert markdown_text(s18) == s19
	assert xml_escape(s20) == s21
}

fn test_frontmatter_directive() {
	s0 := '---\ntitle: A\n---\n# A'
	s1 := '/docs/'
	s2 := '---\ntitle: A\n---\n\n> For'
	s3 := '# A'
	s4 := '---\nunclosed'
	s5 := '> For'

	result := add_llms_markdown_directive(s0, s1)
	assert result.starts_with(s2)
	assert result.ends_with(s3)
	assert add_llms_markdown_directive(s4, s1).starts_with(s5)
}

fn test_artifact_files_and_aliases() {
	s0 := 'TMPDIR'
	s1 := 'docs'
	s2 := 'Guide'
	s3 := '[Start]'
	s4 := 'getting-started.md'
	s5 := '# Start'
	s6 := 'Advanced'
	s7 := 'More'
	s8 := 'sub/more.md'
	s9 := 'A&B'
	s10 := 'Body'
	s11 := '/docs/preview/'
	s12 := 'index.md'
	s13 := ''
	s14 := 'llms.txt'
	s15 := '## Guide\n\n- [\\[Start\\]](https://zed.dev/docs/preview/getting-started.md)'
	s16 := '## Advanced'
	s17 := 'sitemap.xml'
	s18 := 'https://zed.dev/docs/preview/sub/more.html'
	s19 := 'old.html'
	s20 := '/docs/getting-started.html'
	s21 := 'external.html'
	s22 := 'https://outside.invalid/'
	s23 := '_redirects'
	s24 := '/docs/old.md /docs/preview/getting-started.md 301'
	s25 := 'old.md'
	s26 := 'This page moved'
	s27 := 'getting-started.html'
	s28 := '<head></head>'
	s29 := '/docs/'
	s30 := 'href="/docs/getting-started.md"'
	s31 := '-different/getting-started.html'

	root := os.join_path(os.getenv(s0), 'aidiscovery_${os.getpid()}')
	os.mkdir_all(root) or { panic(err) }
	defer { os.rmdir_all(root) or {} }
	destination := os.join_path(root, s1)
	os.mkdir_all(destination) or { panic(err) }
	pages := [DocsPage{ section: s2, title: s3, source_path: s4, content: s5 },
		DocsPage{ section: s6, title: s7, source_path: s8, description: s9, content: s10 }]
	write_ai_discovery_artifacts(&pages, &destination, s11) or { panic(err) }
	assert os.read_file(os.join_path(destination, s12)) or { s13 } == os.read_file(os.join_path(destination, s4)) or { s13 }
	llms := os.read_file(os.join_path(destination, s14)) or { panic(err) }
	assert llms.contains(s15)
	assert llms.contains(s16)
	sitemap := os.read_file(os.join_path(destination, s17)) or { panic(err) }
	assert sitemap.contains(s18)
	redirects := [Redirect{ source: s19, destination: s20 }, Redirect{ source: s21, destination: s22 }]
	write_pages_redirects(&destination, &redirects, s11) or { panic(err) }
	redirect_file := os.read_file(os.join_path(root, s23)) or { panic(err) }
	assert redirect_file.contains(s24)
	write_markdown_redirect_aliases(&destination, &redirects, s11) or { panic(err) }
	assert os.read_file(os.join_path(destination, s25)) or { s13 }.contains(s26)
	html := os.join_path(destination, s27)
	assert add_markdown_alternate_link(s28, &html, &destination, s29).contains(s30)
	outside := destination + s31
	assert add_markdown_alternate_link(s28, &outside, &destination, s29) == s28
}

fn test_unicode_whitespace_matches_rust() {
	metadata := '<!-- ZED_META {"description":"\\u00a0Hello\\u2003world\\u0085"} -->'
	assert docs_page_description(&metadata) or { '' } == 'Hello world'
	markdown := '\u00a0\u2003# Title'
	assert markdown_source_contents(&markdown) == '# Title'
}
