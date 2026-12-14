module workspace

import math

fn dock_snapshot(self &Workspace, position DockPosition) DockData {
	dock := self.dock_at_position(position) or { return DockData{} }
	mut name := ?string(none)
	if panel := dock.active_panel() { name = panel.name.clone() }
	// zoomed_position is kept in sync with individual panel zoom state by Dock.
	return DockData{ open: dock.open, active_panel: name, zoom: self.zoomed_position == ?DockPosition(position) }
}

pub fn (self &Workspace) capture_dock_state() DockStructure {
	return DockStructure{ left: dock_snapshot(self, .left), bottom: dock_snapshot(self, .bottom), right: dock_snapshot(self, .right) }
}

pub fn (mut self Workspace) set_dock_structure(structure DockStructure, mut window Window, mut cx WorkspaceContext) {
	for i, dock in self.docks {
		data := match dock.position {
			.left { structure.left.clone() }
			.bottom { structure.bottom.clone() }
			.right { structure.right.clone() }
		}
		self.docks[i].open = data.open
		self.docks[i].restoring = true
		self.core.pending_dock_states[dock.position] = data.clone()
		if name := data.active_panel {
			for panel in dock.panels {
				if panel.name == name { self.docks[i].active_panel_id = panel.id }
			}
		}
		if data.zoom { self.zoomed_position = dock.position }
		cx.emit('dock.restore_serialized_state', dock.id, {
			'open':   data.open.str()
			'panel':  data.active_panel or { '' }
			'zoom':   data.zoom.str()
			'window': window.id.str()
		})
	}
}

pub fn (mut self Workspace) finish_dock_restoration(mut cx WorkspaceContext) {
	for mut dock in self.docks {
		dock.restoring = false
		cx.emit('dock.finish_restoration', dock.id, {})
	}
	self.core.pending_dock_states.clear()
}

pub fn (self &Workspace) panel_size_state(kind string) ?PanelSizeState {
	for dock in self.docks {
		for panel in dock.panels { if panel.kind == kind { return panel.size_state.clone() } }
	}
	return none
}

fn (self &Workspace) panel_size_scope() ?string {
	if id := self.database_id { return id.value.str() }
	if session := self.session_id { return session.clone() }
	return none
}

pub fn (self &Workspace) persisted_panel_size_state(panel_key string, cx &WorkspaceContext) ?PanelSizeState {
	scope := self.panel_size_scope() or { return none }
	return cx.panel_size_states['${scope}:${panel_key}'] or { return none }
}

pub fn (self &Workspace) persist_panel_size_state(panel_key string, state PanelSizeState, mut cx WorkspaceContext) {
	scope := self.panel_size_scope() or { return }
	key := '${scope}:${panel_key}'
	cx.panel_size_states[key] = state.clone()
	cx.emit('kvp.write_panel_size', self.id, {
		'key':  key
		'size': if size := state.size { size.str() } else { 'null' }
		'flex': if flex := state.flex { flex.str() } else { 'null' }
	})
}

pub fn (mut self Workspace) set_panel_size_state(kind string, state PanelSizeState, mut window Window, mut cx WorkspaceContext) bool {
	for di, dock in self.docks {
		for pi, panel in dock.panels {
			if panel.kind != kind { continue }
			self.docks[di].panels[pi].size_state = state.clone()
			self.persist_panel_size_state(panel.key, state, mut cx)
			cx.emit('dock.set_panel_size', dock.id, {
				'panel':  panel.id.str()
				'window': window.id.str()
			})
			return true
		}
	}
	return false
}

pub fn (mut self Workspace) toggle_dock_panel_flexible_size(dock_id u64, panel_id u64, mut window Window, mut cx WorkspaceContext) {
	for di, dock in self.docks {
		if dock.id != dock_id { continue }
		current_size := self.dock_size(dock.clone())
		mut current_flex := ?f64(none)
		if size := current_size { current_flex = self.dock_flex_for_size(dock.position, size) }
		for pi, panel in dock.panels {
			if panel.id != panel_id { continue }
			self.docks[di].panels[pi].flexible = !panel.flexible
			self.docks[di].panels[pi].size_state.size = current_size
			self.docks[di].panels[pi].size_state.flex = if panel.flexible {
				none
			} else {
				current_flex
			}
			cx.emit('dock.toggle_panel_flexible_size', dock_id, {
				'panel':  panel_id.str()
				'window': window.id.str()
			})
			return
		}
	}
}

pub fn (self &Workspace) dock_size(dock Dock) ?f64 {
	panel := dock.active_panel() or { return none }
	size_state := panel.size_state
	position := dock.position
	if position != .bottom && panel.flexible {
		flex_value := size_state.flex or { self.default_dock_flex(position) or { f64(1) } }
		{
			width := f64(self.bounds.width)
			if width <= 0 { return none }
			flex := math.max(flex_value, 0.001)
			columns := self.center_full_height_column_count()
			if opposite := self.opposite_dock_panel_and_size_state(position) {
				if opposite_flex := opposite.state.flex {
					return math.max(flex / (flex + columns + opposite_flex) * width, 6)
				}
				opposite_fixed := opposite.state.size or { opposite.panel.default_size }
				available := math.max(width - opposite_fixed, 6)
				return math.max(flex / (flex + columns) * available, 6)
			}
			return math.max(flex / (flex + columns) * math.max(width, 6), 6)
		}
	}
	return size_state.size or { panel.default_size }
}

pub fn (self &Workspace) dock_flex_for_size(position DockPosition, size f64) ?f64 {
	if position == .bottom { return none }
	width := f64(self.bounds.width)
	if width <= 0 { return none }
	columns := self.center_full_height_column_count()
	if opposite := self.opposite_dock_panel_and_size_state(position) {
		if opposite_flex := opposite.state.flex {
			clamped := math.max(f64(0), math.min(size, width - 1))
			return math.max(clamped * (columns + opposite_flex) / (width - clamped), 0)
		}
		available := math.max(width - (opposite.state.size or { opposite.panel.default_size }), 6)
		return math.max(size * columns / math.max(available - size, 1), 0)
	}
	return math.max(size * columns / math.max(math.max(width, 6) - size, 1), 0)
}

pub struct OppositeDockPanel implements IClone {
pub:
	panel Panel
	state PanelSizeState
}

pub fn (self &Workspace) opposite_dock_panel_and_size_state(position DockPosition) ?OppositeDockPanel {
	if position == .bottom { return none }
	opposite_position := if position == .left { DockPosition.right } else { DockPosition.left }
	dock := self.dock_at_position(opposite_position) or { return none }
	if !dock.open { return none }
	panel := dock.active_panel() or { return none }
	mut state := panel.size_state.clone()
	if state.flex == none && panel.flexible {
		state.flex = self.default_dock_flex(opposite_position)
	}
	return OppositeDockPanel{ panel: panel, state: state }
}

struct ColumnLayout implements IClone {
mut:
	pane_id    u64
	horizontal bool
	children   []ColumnLayout
}

fn insert_column_split(mut node ColumnLayout, split PaneSplit) {
	if node.children.len == 0 && node.pane_id == split.origin_id {
		old := ColumnLayout{ pane_id: node.pane_id }
		new_node := ColumnLayout{ pane_id: split.pane_id }
		node.pane_id = 0
		node.horizontal = split.direction in [.left, .right]
		node.children = if split.direction in [.left, .up] {
			[new_node.clone(), old.clone()]
		} else {
			[old.clone(), new_node.clone()]
		}
		return
	}
	for mut child in node.children { insert_column_split(mut child, split) }
}

fn column_count(node &ColumnLayout) f64 {
	if node.children.len == 0 { return 1 }
	mut count := f64(0)
	for child in node.children {
		n := column_count(child)
		count = if node.horizontal { count + n } else { math.max(count, n) }
	}
	return math.max(count, 1)
}

pub fn (self &Workspace) center_full_height_column_count() f64 {
	if self.center.pane_ids.len == 0 { return 1 }
	first := if self.center.splits.len > 0 {
		self.center.splits[0].origin_id
	} else {
		self.center.pane_ids[0]
	}
	mut tree := ColumnLayout{ pane_id: first }
	for split in self.center.splits { insert_column_split(mut tree, split) }
	return column_count(tree)
}

pub fn (self &Workspace) default_dock_flex(position DockPosition) ?f64 {
	if position == .bottom { return none }
	return f64(1)
}

pub fn (mut self Workspace) add_panel(panel Panel, mut window Window, mut cx WorkspaceContext) {
	cx.emit('subscribe_panel_focus', self.id, {
		'focus': panel.focus_id.str()
	})
	mut persisted := self.persisted_panel_size_state(panel.key, cx)
	if persisted == none {
		if size := load_legacy_panel_size(panel.key, panel.position, self, mut cx) {
			state := PanelSizeState{ size: size }
			self.persist_panel_size_state(panel.key, state, mut cx)
			persisted = state
		}
	}
	for di, dock in self.docks {
		if dock.position != panel.position { continue }
		mut added := panel.clone()
		if state := persisted { added.size_state = state.clone() }
		self.docks[di].panels << added
		if data := self.core.pending_dock_states[dock.position] {
			if name := data.active_panel {
				if name == panel.name { self.docks[di].active_panel_id = panel.id }
			}
		}
		cx.emit('dock.add_panel', dock.id, {
			'panel':     panel.id.str()
			'workspace': self.id.str()
			'window':    window.id.str()
		})
		break
	}
	cx.events << 'panel_added:${panel.id}'
}

pub fn (mut self Workspace) remove_panel(panel_id u64, mut window Window, mut cx WorkspaceContext) {
	for mut dock in self.docks {
		dock.panels = dock.panels.filter(it.id != panel_id)
		if dock.active_panel_id == panel_id {
			dock.active_panel_id = if dock.panels.len > 0 { dock.panels[0].id } else { u64(0) }
		}
		cx.emit('dock.remove_panel', dock.id, {
			'panel':  panel_id.str()
			'window': window.id.str()
		})
	}
}
