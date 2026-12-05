module replcell

import sync.arc

struct CellState {
mut:
	code     []CodeCell
	markdown []MarkdownCell
	raw      []RawCell
}

struct CellEntity implements Drop {
mut:
	state shared CellState
}

// A notebook cell. Clones share the same entity and editor rather than copying it.
pub struct Cell implements Drop {
pub:
	kind CellType
mut:
	inner arc.Arc[CellEntity]
}

pub fn (cell &Cell) clone() Cell { return Cell{ kind: cell.kind, inner: cell.inner.clone() } }

@[markused]
pub fn (mut cell Cell) drop() { cell.inner.drop() }

@[markused]
fn (mut entity CellEntity) drop() {
	lock entity.state {
		entity.state.code = []CodeCell{}
		entity.state.markdown = []MarkdownCell{}
		entity.state.raw = []RawCell{}
	}
}

pub fn load(cell &NotebookCell, languages &arc.Arc[LanguageRegistry], language SharedLanguageTask, mut app App) Cell {
	text := cell.source.join('')
	return match cell.kind {
		.code {
			Cell{ kind: .code, inner: arc.new(CellEntity{ state: CellState{ code: [new_code_cell(CellSource{ existing: true, execution_count: cell.execution_count, outputs: convert_outputs(&cell.outputs) }, cell.id.clone(), cell.metadata.clone(), text, languages.clone(), language)] } }) }
		}
		.markdown {
			Cell{ kind: .markdown, inner: arc.new(CellEntity{ state: CellState{ markdown: [new_markdown_cell(cell.id.clone(), cell.metadata.clone(), text, languages.clone(), mut app)] } }) }
		}
		.raw {
			Cell{ kind: .raw, inner: arc.new(CellEntity{ state: CellState{ raw: [new_raw_cell(cell.id.clone(), cell.metadata.clone(), text)] } }) }
		}
	}
}

pub fn (cell &Cell) poll_tasks(mut app App) {
	entity := cell.inner.get()
	lock entity.state {
		match cell.kind {
			.code { entity.state.code[0].poll_tasks() }
			.markdown { entity.state.markdown[0].poll_tasks(mut app) }
			.raw {}
		}
	}
}

pub fn (cell &Cell) id() string {
	entity := cell.inner.get()
	rlock entity.state {
		return match cell.kind {
			.code { entity.state.code[0].data.identifier.clone() }
			.markdown { entity.state.markdown[0].data.identifier.clone() }
			.raw { entity.state.raw[0].data.identifier.clone() }
		}
	}
}

pub fn (cell &Cell) current_source() string {
	entity := cell.inner.get()
	rlock entity.state {
		return match cell.kind {
			.code { entity.state.code[0].current_source() }
			.markdown { entity.state.markdown[0].current_source() }
			.raw { entity.state.raw[0].data.saved_source.clone() }
		}
	}
}

pub fn (cell &Cell) to_nbformat_cell() NotebookCell {
	entity := cell.inner.get()
	rlock entity.state {
		return match cell.kind {
			.code { entity.state.code[0].to_nbformat_cell() }
			.markdown { entity.state.markdown[0].to_nbformat_cell() }
			.raw { entity.state.raw[0].to_nbformat_cell() }
		}
	}
}

pub fn (cell &Cell) is_dirty() bool {
	entity := cell.inner.get()
	rlock entity.state {
		return match cell.kind {
			.code { entity.state.code[0].is_dirty() }
			.markdown { entity.state.markdown[0].is_dirty() }
			.raw { false }
		}
	}
}

pub fn (cell &Cell) move_to(direction MovementDirection, mut app App) {
	entity := cell.inner.get()
	lock entity.state {
		match cell.kind {
			.code { move_in_editor(&entity.state.code[0].editor_handle, direction) }
			.markdown {
				entity.state.markdown[0].set_editing(true)
				move_in_editor(&entity.state.markdown[0].editor_handle, direction)
				app.notify(&entity.state.markdown[0].data.identifier)
			}
			.raw {}
		}
	}
}

pub fn (cell &'a Cell) editor['a]() ?&'a arc.Arc[Editor] {
	entity := cell.inner.get()
	rlock entity.state {
		return match cell.kind {
			.code { entity.state.code[0].editor() }
			.markdown { entity.state.markdown[0].editor() }
			.raw { none }
		}
	}
}

// Rust's common cell trait lowers to these borrowed accessors and shared rendering helpers.
pub interface RenderableCell {
	cell_type() CellType
	selected() bool
	cell_position() ?CellPosition
	control() ?CellControl
}

pub interface RunnableCell {
	execution_count() ?i32
mut:
	set_execution_count(count i32) &CodeCell
	run(mut app App)
}

// Explicit callback dispatch is the bridge from a rendered GPUI node to its
// mutable entity; it preserves the source closures without capturing raw pointers.
pub fn (cell &Cell) dispatch(action string, mut app App) {
	entity := cell.inner.get()
	lock entity.state {
		match cell.kind {
			.code {
				if action == 'cell-control' {
					entity.state.code[0].click_control(mut app)
				} else if action == 'run' {
					entity.state.code[0].run(mut app)
				}
			}
			.markdown {
				match action {
					'preview_clicked' { entity.state.markdown[0].preview_clicked(mut app) }
					'blurred' { entity.state.markdown[0].blurred(mut app) }
					'run' { entity.state.markdown[0].run(mut app) }
					'reparse' { entity.state.markdown[0].reparse_markdown() }
					else {}
				}
			}
			.raw {}
		}
	}
}
