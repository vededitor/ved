// SPDX-License-Identifier: GPL-3.0-or-later
module editorrunnables

import sync.arc

pub struct TemplatesTask implements Owned {
	services  arc.Arc[ServiceBox] @[required]
	selection InventorySelection
	language  NativeHandle @[required]
	tags      []string
mut:
	index     int
	current   []TemplatesFuture
	collected []TemplateBinding
	done      bool
}

pub fn templates_with_tags(services arc.Arc[ServiceBox], project &NativeHandle, mut runnable Runnable) !TemplatesTask {
	selection := services.get().api.inventory_selection(project, runnable.buffer_id)!
	tags := runnable.tags.clone()
	runnable.tags.clear()
	return TemplatesTask{ services: services, selection: selection, language: runnable.language.clone(), tags: tags }
}

pub fn (mut task TemplatesTask) poll() TemplatesPoll {
	if task.done { return TemplatesPoll{ templates: task.collected.clone() } }
	if task.selection.inventory.len > 0 {
		for task.index < task.tags.len {
			if task.current.len == 0 {
				task.current << task.services.get().api.list_tasks(&task.selection.inventory[0], &task.selection.buffer, &task.language, task.selection.worktree_id)
			}
			result := task.current[0].poll()
			if result.pending { return TemplatesPoll{ pending: true } }
			for binding in &result.templates {
				if task.tags[task.index] in binding.template.tags {
					task.collected << binding.clone()
				}
			}
			task.current.clear()
			task.index++
		}
	}
	// Stable sorting preserves duplicates collected for separate matching tags.
	mut sorted := []TemplateBinding{}
	for task.collected.len > 0 {
		mut first := 0
		for i in 1 .. task.collected.len {
			if task.services.get().api.compare_sources(&task.collected[i].kind, &task.collected[first].kind) < 0 {
				first = i
			}
		}
		sorted << task.collected[first].clone()
		task.collected.delete(first)
	}
	if sorted.len > 0 {
		// Strongest source wins; if we have worktree tag binding, prefer that to
		// global and language bindings;
		// if we have a global binding, prefer that to language binding.
		for i in 1 .. sorted.len {
			if task.services.get().api.compare_sources(&sorted[0].kind, &sorted[i].kind) != 0 {
				sorted.trim(i)
				break
			}
		}
	}
	task.collected = sorted
	task.done = true
	return TemplatesPoll{ templates: task.collected.clone() }
}

pub struct RowsPoll implements Owned {
pub:
	pending bool
	rows    []RunnableRow
}

pub struct RowsTask implements Owned {
	services   arc.Arc[ServiceBox] @[required]
	project    NativeHandle        @[required]
	snapshot   Snapshot            @[required]
	prefer_lsp bool
mut:
	ranges  []RunnableRange
	index   int
	current []TemplatesTask
	rows    []RunnableRow
	done    bool
}

pub fn runnable_rows(services arc.Arc[ServiceBox], project NativeHandle, snapshot Snapshot, prefer_lsp bool, ranges []RunnableRange) RowsTask {
	return RowsTask{ services: services, project: project, snapshot: snapshot, prefer_lsp: prefer_lsp, ranges: ranges }
}

pub fn (mut task RowsTask) poll() RowsPoll {
	if task.done { return RowsPoll{ rows: task.rows.clone() } }
	for task.index < task.ranges.len {
		if task.current.len == 0 {
			pending := templates_with_tags(task.services.clone(), &task.project, mut task.ranges[task.index].runnable) or {
				task.index++
				continue
			}
			task.current << pending
		}
		result := task.current[0].poll()
		if result.pending { return RowsPoll{ pending: true } }
		mut bindings := []TemplateBinding{}
		for binding in &result.templates {
			if !task.prefer_lsp || binding.kind.kind != .language { bindings << binding.clone() }
		}
		if bindings.len > 0 {
			source := &task.ranges[task.index]
			point := task.services.get().api.point(&task.snapshot, source.run_range.start)
			if line := task.services.get().api.buffer_line_for_row(&task.snapshot, point.row) {
				task.rows << RunnableRow{ key: TaskKey{source.buffer_id, line.start.row}, tasks: RunnableTasks{ templates: bindings, offset: source.run_range.start, context_range: source.full_range, column: point.column, extra_variables: source.extra_captures.clone() } }
			}
		}
		task.current.clear()
		task.index++
	}
	task.done = true
	return RowsPoll{ rows: task.rows.clone() }
}
