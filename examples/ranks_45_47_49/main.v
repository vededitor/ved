module main

import modules.editor.displaymap
import modules.ui.markdownpreview
import modules.editor.hoverpopover

fn main() {
	$if !ownership ? {
		$compile_error('ranks 45, 47 and 49 require V -ownership')
	}

	// Display offsets crossing a line use the new line's column.
	start := displaymap.display_point_new(displaymap.DisplayRow{ value: 3 }, 7)
	delta := displaymap.display_point_new(displaymap.DisplayRow{ value: 1 }, 2)
	position := start.add(delta)
	println('display position: row ${position.row().value}, column ${position.column()}')

	// Hide search hits that intersect source omitted by the Markdown renderer.
	matches := [
		markdownpreview.SourceRange{ start: 0, end: 7 },
		markdownpreview.SourceRange{ start: 14, end: 19 },
		markdownpreview.SourceRange{ start: 26, end: 34 },
	]
	exclusions := [markdownpreview.SourceRange{ start: 12, end: 24 }]
	visible := markdownpreview.filter_non_rendered_matches(matches, &exclusions)
	println('visible Markdown search hits: ${visible.len}')

	// Hover assembly keeps Markdown and code blocks within one byte budget.
	blocks := [
		hoverpopover.HoverBlock{
			kind: .markdown
			text: 'A preview owns its document and borrows its editor state.'.to_owned()
		},
		hoverpopover.HoverBlock{
			kind:     .code
			language: 'v'
			text:     'fn render(view &Preview) string'.to_owned()
		},
	]
	markdown := hoverpopover.combine_hover_blocks_with_budget(&blocks, 96)
	println('hover Markdown (${markdown.len} bytes):\n${markdown}')
}
