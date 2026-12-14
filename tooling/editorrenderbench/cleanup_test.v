// vtest vflags: -ownership
module editorrenderbench

#include "@VMODROOT/tooling/editorrenderbench/ownership_checks/heap_checks.h"

fn C.zed_cleanup_begin()
fn C.zed_cleanup_end() int
fn C.zed_cleanup_allocations() int

fn test_joined_lines_release_inputs_and_preserve_empty_and_unicode_content() {
	$if track_heap ? {
		C.zed_cleanup_begin()
	}
	result := OwnedLines{
		values: [
			join_owned_lines(['λ'.repeat(3).to_owned(), '界'.repeat(2).to_owned(),
				'tail'.repeat(2).to_owned()]),
			join_owned_lines([]string{}),
			join_owned_lines(['single'.repeat(2).to_owned()]),
		]
	}
	assert result.values[0] == 'λλλ\n界界\ntailtail'
	assert result.values[1] == ''
	assert result.values[2] == 'singlesingle'
	drop_owned(result)
	$if track_heap ? {
		live := C.zed_cleanup_end()
		assert C.zed_cleanup_allocations() > 0
		assert live == 0
	}
}
