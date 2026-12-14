// SPDX-License-Identifier: GPL-3.0-or-later
// Deterministic integration checks for all ten after-400 batch-three ports.
module main

import modules.ui.apcacontrast
import modules.sandbox.canonicalpath
import modules.editor.customhighlights
import modules.agent.edit_prediction.excerptranges
import modules.agent.edit_prediction.filterlanguages
import modules.git.forgejohost
import modules.gpui.gpuiqueue
import modules.ui.mermaidaccentcolors
import os
import modules.foundation.utilmarkdown
import modules.theme.vscodethemeconverter

fn check_theme_conversion() {
	source := vscodethemeconverter.VsCodeTheme{
		colors: {
			'editor.background': '#102030'
			'editor.foreground': '#eeeeee'
		}
	}
	converter := vscodethemeconverter.new(source.clone(), vscodethemeconverter.ThemeMetadata{
		name:       'Integration theme'
		appearance: .dark
	}, map[string][]string{})
	content := converter.convert() or { panic(err) }
	assert content.name == 'Integration theme' && content.appearance == .dark
	assert content.style.colors.editor_background or { panic('background') } == '#102030'
	assert source.colors['editor.background'] == '#102030'
}

fn check_language_detection() {
	// Supplied config assets stand in for the editor's embedded grammars.
	configs := [filterlanguages.EmbeddedConfig{
		path:    'v/config.toml'
		content: 'name = "V"\npath_suffixes = ["v"]\n'
	}, filterlanguages.EmbeddedConfig{
		path:    'rust/config.toml'
		content: 'name = "Rust"\npath_suffixes = ["rs"]\n'
	}]
	mapping := filterlanguages.build_extension_to_language_map(&configs)
	line := '{"cursor_path":"src/main.V"}'
	path := filterlanguages.get_cursor_path(&line) or { panic('cursor path') }
	assert filterlanguages.detect_language(&path, &mapping) or { panic('language') } == 'V'
	assert filterlanguages.get_all_languages(&mapping).len == 2
	assert configs.len == 2 && line.contains('src/main.V')
}

fn check_owned_priority_queue() {
	mut sender, mut receiver := gpuiqueue.new_priority_queue[string]()
	assert sender.send(.medium, 'first'.to_owned()) == none
	assert sender.spin_send(.medium, 'second'.to_owned()) == none
	assert receiver.len() == 2
	// Queued owners survive the sender and are delivered in FIFO order.
	sender.drop()
	assert receiver.pop() or { panic(err) } == 'first'
	assert receiver.pop() or { panic(err) } == 'second'
	assert receiver.try_pop().status == .disconnected
}

fn overlay_style(_ customhighlights.HighlightStyle, top customhighlights.HighlightStyle) customhighlights.HighlightStyle {
	return top
}

fn check_highlight_chunks() {
	snapshot := customhighlights.new_snapshot([
		customhighlights.source_chunk(0, 'abcd'.to_owned(), none, customhighlights.ChunkMetadata{}),
	], [customhighlights.BufferSpan{1, customhighlights.ByteRange{0, 4}}])
	highlights := customhighlights.TextHighlights{
		entries: [customhighlights.TextHighlight{
			tag:    customhighlights.HighlightKey{.editor, 0}
			style:  customhighlights.HighlightStyle{7}
			ranges: [customhighlights.AnchorRange{customhighlights.Anchor{1}, customhighlights.Anchor{3}}]
		}]
	}
	mut chunks := snapshot.new_chunks(customhighlights.ByteRange{0, 4},
		customhighlights.LanguageAwareStyling{}, &highlights, none,
		customhighlights.StyleHost{ highlight: overlay_style })
	first := chunks.next() or { panic('first chunk') }
	second := chunks.next() or { panic('highlighted chunk') }
	third := chunks.next() or { panic('last chunk') }
	assert first.text.copy_value() == 'a' && first.highlight_style == none
	assert second.text.copy_value() == 'bc'
	assert (second.highlight_style or { panic('style') }).id == 7
	assert third.text.copy_value() == 'd' && third.highlight_style == none
	assert chunks.next() == none && snapshot.chunk_count() == 1
}

fn check_canonical_path_identity() {
	$if linux {
		cwd := os.getwd()
		path := canonicalpath.resolve(&cwd) or { panic(err) }
		shared_path := path.clone()
		assert path.equals(&shared_path)
		identity := canonicalpath.linux_fd_identity(path.fd()) or { panic('pinned identity') }
		assert identity.inode != 0
		assert shared_path.into_path() == path.path()
		assert canonicalpath.linux_fd_identity(path.fd()) != none
	} $else {
		// Filesystem canonicalization on other hosts requires their typed adapter.
		drive := r'C:\workspace'
		canonicalpath.require_windows_grant_shape(&drive) or { panic(err) }
	}
}

fn check_forgejo_links() {
	provider := forgejohost.public_instance()
	remote_text := 'git@codeberg.org:zed-industries/zed.git'
	remote := provider.parse_remote_url(&remote_text) or { panic('remote') }
	branch := 'feature/ownership'
	pull_request := provider.build_create_pull_request_url(&remote, &branch) or { panic('compare URL') }
	assert pull_request.str() == 'https://codeberg.org/zed-industries/zed/compare/feature/ownership'
	permalink := provider.build_permalink(remote, forgejohost.BuildPermalinkParams{
		sha:       'abc123'
		path:      'src/main.v'
		selection: forgejohost.LineSelection{2, 4}
	})
	assert permalink.str() == 'https://codeberg.org/zed-industries/zed/src/commit/abc123/src/main.v#L3-L5'
	assert provider.name() == 'Codeberg'
}

fn check_excerpt_ranges() {
	text := 'first\nsecond\nthird'.to_owned()
	syntax := []excerptranges.ByteRange{}
	editable, context := excerptranges.compute_editable_and_context_ranges(&text, 7, &syntax, 0, 0)
	assert editable.start == 6 && editable.end == 12
	assert context.start == 6 && context.end == 12
	ranges := excerptranges.compute_legacy_excerpt_ranges(&text, 7, &syntax)
	assert ranges.editable_150.start == 0 && ranges.editable_150.end == text.len
	assert (ranges.context_8192 or { panic('context range') }).end == text.len
	assert text == 'first\nsecond\nthird' && syntax.len == 0
}

fn check_apca_contrast() {
	black := apcacontrast.Hsla{ a: 1 }
	white := apcacontrast.Hsla{ l: 1, a: 1 }
	assert apcacontrast.apca_contrast(black, white) > 106
	assert apcacontrast.apca_contrast(white, black) < -107
	foreground := apcacontrast.Hsla{ h: 0.2, s: 0.35, l: 0.8, a: 0.75 }
	adjusted := apcacontrast.ensure_minimum_contrast(foreground, white, 60)
	assert apcacontrast.apca_contrast(adjusted, white) >= 60
	assert adjusted.a == foreground.a
}

fn check_markdown_owners() {
	text := '<value> *emphasis*'.to_owned()
	formatter := utilmarkdown.new_escaped(&text)
	assert formatter.str() == '&lt;value&gt; \\*emphasis\\*'
	assert text == '<value> *emphasis*'
	url := './file.md#L3C5'.to_owned()
	parts := utilmarkdown.split_local_url_fragment(&url)
	fragment := parts.fragment() or { panic('fragment') }
	position := utilmarkdown.source_position_from_fragment(&fragment) or { panic('position') }
	assert parts.path() == './file.md' && position.line == 2 && position.column == 4
}

fn check_mermaid_accent_events() {
	theme := mermaidaccentcolors.MermaidTheme{ accent_colors: ['red', 'green'] }
	events := [mermaidaccentcolors.Event{
		kind:    .empty
		element: mermaidaccentcolors.Element{
			name:       'g'
			attributes: [mermaidaccentcolors.Attribute{ key: 'class', value: 'data-point' }]
		}
	}]
	mut iterator := mermaidaccentcolors.process(mermaidaccentcolors.array_source(events), &theme)
	item := iterator.next() or { panic('SVG event') }
	assert item.error_text == none
	assert item.event.element.attributes[0].value == 'data-point zed-accent-0'
	assert iterator.next() == none && theme.accent_colors.len == 2
}

fn main() {
	check_theme_conversion()
	check_language_detection()
	check_owned_priority_queue()
	check_highlight_chunks()
	check_canonical_path_identity()
	check_forgejo_links()
	check_excerpt_ranges()
	check_apca_contrast()
	check_markdown_owners()
	check_mermaid_accent_events()
	println('top800 after-400 batch 3: all 10 module integration checks passed')
}
