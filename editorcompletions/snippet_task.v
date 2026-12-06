// SPDX-License-Identifier: GPL-3.0-or-later
module editorcompletions

// The background executor consumes this job and owns the text, classifier,
// matcher, scopes, and the exact native snapshot from which text was captured.
// run borrows the job; the executor releases its owner on completion or cancel.
pub struct SnippetJob implements Owned {
pub:
	work SnippetWork
}

pub fn (job &SnippetJob) run() OperationOutput {
	response := snippet_completions(&job.work.text, job.work.position, &job.work.scopes,
		&job.work.classifier, &job.work.unicode, &job.work.matcher)
	defer { drop_owned(response) }
	mut completions := []Completion{cap: response.completions.len}
	for index in 0 .. response.completions.len {
		completions << snippet_completion_from_dto(&response.completions[index],
			&job.work.snapshot, job.work.cursor)
	}
	return OperationOutput{
		responses: [CompletionResponse{
			completions:     completions
			display_options: DisplayOptions{}
			is_incomplete:   response.is_incomplete
		}]
	}
}

// The source creates the start anchor in its captured snapshot and retains the
// original cursor anchor as the end, including its identity and bias. Rebuilding
// that end from a byte offset would change how later buffer edits affect it.
pub fn snippet_completion_from_dto(value &SnippetCompletion, snapshot &Snapshot, cursor Anchor) Completion {
	start := snapshot.borrow().anchor_at(value.replace_range.start, .left)
	return Completion{
		replace_range:             AnchorRange{ start: start, end: cursor }
		new_text:                  value.new_text.clone()
		label:                     value.label.clone()
		source:                    CompletionSource{
			kind:      .lsp
			server_id: value.source.server_id
			resolved:  value.source.resolved
		}
		icon_path:                 value.icon_path
		icon_color:                value.icon_color
		documentation:             value.documentation
		insert_text_mode:          value.insert_text_mode
		match_start:               if offset := value.match_start {
			?Anchor(snapshot.borrow().anchor_at(offset, .left))
		} else {
			?Anchor(none)
		}
		snippet_deduplication_key: value.snippet_deduplication_key
		group:                     value.group
		// Preserve every LSP field and its defaults for the native completion
		// processor, independently of the temporary pure-function response.
		snippet_details:           [value.clone()]
	}
}
