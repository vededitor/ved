// SPDX-License-Identifier: GPL-3.0-or-later
// Native editor integration over the ownership translation in textbuffer/.
// This module is application glue, not another counted Rust source translation.
module editorapp

import textbuffer as tb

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

struct SelectionState implements Copy {
	cursor int
	anchor int
}

struct LineEndingChange implements Copy {
	before tb.LineEnding
	after  tb.LineEnding
}

struct TransactionHistory implements Copy {
mut:
	before        SelectionState
	after         SelectionState
	line_ending   ?LineEndingChange
	change_anchor ?tb.Anchor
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
	buffer              tb.Buffer
	line_starts         []int
	transaction_history map[string]TransactionHistory
	change_navigation_index ?int
	selection_undo      []AnchoredSelection
	selection_redo      []AnchoredSelection
	bracket_pairs       []AutoBracketPair
	bookmarks           []Bookmark
	folds               []Fold
	saved_text          string
	saved_line_ending   tb.LineEnding
	disk_bytes          string
	observed_disk       ?DiskStamp
	disk_status_value   DiskStatus
	has_disk_snapshot   bool
	has_bom             bool
}
