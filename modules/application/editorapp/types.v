// SPDX-License-Identifier: GPL-3.0-or-later
// Native editor integration over the ownership translation in textbuffer/.
// This module is application glue, not another counted Rust source translation.
module editorapp

import modules.text.textbuffer as tb

// Positions exposed to the platform are zero-based Unicode scalar columns.
// Document edits and selections always use UTF-8 byte offsets.
pub struct Position implements Copy {
pub:
	row    int
	column int
}

pub struct SelectionRange implements Copy {
pub:
	start int
	end   int
}

pub struct SelectionState implements Copy {
pub:
	cursor int
	anchor int
	// The order the selection was added in, as Zed's selection ids: the
	// newest has the largest.
	id     int
}

struct LineEndingChange implements Copy {
	before tb.LineEnding
	after  tb.LineEnding
}

struct TransactionHistory implements Copy {
mut:
	project_search_id u64
	search_baseline   u64
	before          SelectionState
	after           SelectionState
	before_wordwise bool
	after_wordwise  bool
	line_ending     ?LineEndingChange
	change_anchor   ?tb.Anchor
}

// Select Next starts a whole-word search when invoked from a caret.
pub struct SelectNextState implements Copy {
pub mut:
	wordwise bool
	done     bool
}

// The document uniquely owns the real translated text::Buffer. No renderer or
// input adapter keeps a second mutable text string. Returned strings are owned
// snapshots; callbacks must not retain borrowed pointers into this document.
pub struct Document implements Owned {
pub mut:
	cursor           int
	anchor           int
	preferred_column int = -1
	path             string
	read_only        bool
mut:
	select_next         SelectNextState
	buffer              tb.Buffer
	line_starts         []int
	transaction_history map[string]TransactionHistory
	change_navigation_index ?int
	previewing_movement bool
	selection_undo      []SelectionSnapshot
	selection_redo      []SelectionSnapshot
	bracket_pairs       []AutoBracketPair
	// The selections besides the newest one, which cursor and anchor hold,
	// in no order, and the ones each transaction restores on undo and redo.
	others              []SelectionState
	others_history      map[string]OtherSelections
	newest_id           int
	next_selection_id   int
	bookmarks           []Bookmark
	folds               []Fold
	saved_text          string
	baseline_generation u64
	saved_line_ending   tb.LineEnding
	disk_bytes          string
	observed_disk       ?DiskStamp
	disk_status_value   DiskStatus
	has_disk_snapshot   bool
	has_bom             bool
}
