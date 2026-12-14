// SPDX-License-Identifier: GPL-3.0-or-later
module notebookui

// Native adapter calls may fail even though the corresponding GPUI constructors
// are infallible. These owning scopes release partial construction on that path.
struct ConstructionInputs implements Drop {
mut:
	live     bool = true
	projects []Handle
	items    []NotebookItem
	hosts    []Host
}

fn (inputs &'a ConstructionInputs) project['a]() &'a Handle { return &inputs.projects[0] }

fn (inputs &'a ConstructionInputs) item['a]() &'a NotebookItem { return &inputs.items[0] }

fn (inputs &'a ConstructionInputs) host['a]() &'a Host { return &inputs.hosts[0] }

fn (mut inputs ConstructionInputs) drop() {
	if !inputs.live { return }
	inputs.live = false
	unsafe {
		inputs.projects.free()
		inputs.items.free()
		inputs.hosts.free()
	}
}

struct Construction implements Drop {
mut:
	live      bool = true
	handles   []Handle
	infos     []ProjectInfo
	notebooks []NotebookData
	order     []string
	loaded    []Cell
	cells     map[string]Cell
}

fn (mut build Construction) drop() {
	if !build.live { return }
	build.live = false
	unsafe {
		build.cells.free()
		build.loaded.free()
		build.order.free()
		build.notebooks.free()
		build.infos.free()
		build.handles.free()
	}
}
