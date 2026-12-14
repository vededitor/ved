// SPDX-License-Identifier: GPL-3.0-or-later
// Concrete destruction preserves actual owner release across async and native boundaries.
module editornavigation

import sync.arc

pub fn (mut value NavigationData) drop() {
	value.scroll_anchor.drop()
}

pub fn (mut value Snapshot) drop() {
	value.native.drop()
	value.buffer.drop()
	value.display.drop()
	value.selections.clear()
	unsafe { value.selections.free() }
	value.selections = []Selection{}
	value.anchor_selections.clear()
	unsafe { value.anchor_selections.free() }
	value.anchor_selections = []AnchorSelection{}
	value.point_selections.clear()
	unsafe { value.point_selections.free() }
	value.point_selections = []Selection{}
	value.offset_selections.clear()
	unsafe { value.offset_selections.free() }
	value.offset_selections = []OffsetSelection{}
	value.singleton.clear()
	unsafe { value.singleton.free() }
	value.singleton = []Native{}
	value.provider.clear()
	unsafe { value.provider.free() }
	value.provider = []Native{}
	value.project.clear()
	unsafe { value.project.free() }
	value.project = []Native{}
	value.workspace.clear()
	unsafe { value.workspace.free() }
	value.workspace = []Native{}
	value.context_menu.clear()
	unsafe { value.context_menu.free() }
	value.context_menu = []Native{}
	value.completion_provider.clear()
	unsafe { value.completion_provider.free() }
	value.completion_provider = []Native{}
	value.scroll_anchor.clear()
	unsafe { value.scroll_anchor.free() }
	value.scroll_anchor = []Native{}
	value.read_highlights.clear()
	unsafe { value.read_highlights.free() }
	value.read_highlights = []AnchorRange{}
	value.write_highlights.clear()
	unsafe { value.write_highlights.free() }
	value.write_highlights = []AnchorRange{}
}

pub fn (mut value NavigationState) drop() {
	value.nav_history.clear()
	unsafe { value.nav_history.free() }
	value.nav_history = []Native{}
	value.reference_sources.clear()
	unsafe { value.reference_sources.free() }
	value.reference_sources = []Anchor{}
	value.lookup.clear()
	unsafe { value.lookup.free() }
	value.lookup = []LookupKey{}
}

pub fn (mut value Editor) drop() {
	value.native.drop()
	value.state.drop()
	value.host.drop()
}

pub fn (mut value BufferPosition) drop() {
	value.buffer.drop()
}

pub fn (mut value Location) drop() {
	value.buffer.drop()
}

pub fn (mut value LocationLink) drop() {
	value.origin.clear()
	unsafe { value.origin.free() }
	value.origin = []AnchorRange{}
	value.target.drop()
}

pub fn (mut value LspLocation) drop() {
	unsafe { value.uri.free() }
	value.uri = ''
}

pub fn (mut value FileTarget) drop() {
	value.path.drop()
	value.native.drop()
}

pub fn (mut value HoverLink) drop() {
	value.text.clear()
	unsafe { value.text.free() }
	value.text = []LocationLink{}
	value.lsp.clear()
	unsafe { value.lsp.free() }
	value.lsp = []LspLocation{}
	unsafe { value.url.free() }
	value.url = ''
	value.file.clear()
	unsafe { value.file.free() }
	value.file = []FileTarget{}
}

pub fn (mut value LocationGroup) drop() {
	value.buffer.drop()
	value.ranges.clear()
	unsafe { value.ranges.free() }
	value.ranges = []PointRange{}
}

pub fn (mut value LookupPart) drop() {
	value.ranges.clear()
	unsafe { value.ranges.free() }
	value.ranges = []PointRange{}
}

pub fn (mut value LookupKey) drop() {
	unsafe { value.title.free() }
	value.title = ''
	value.parts.clear()
	unsafe { value.parts.free() }
	value.parts = []LookupPart{}
}

pub fn (mut value Opened) drop() {
	value.editors.clear()
	unsafe { value.editors.free() }
	value.editors = []arc.Arc[Editor]{}
	value.panes.clear()
	unsafe { value.panes.free() }
	value.panes = []Native{}
}

pub fn (mut value NavigationTask) drop() {
	value.editor.clear()
	unsafe { value.editor.free() }
	value.editor = []arc.Weak[Editor]{}
	value.host.drop()
	value.tasks.clear()
	unsafe { value.tasks.free() }
	value.tasks = []Native{}
	value.children.clear()
	unsafe { value.children.free() }
	value.children = []NavigationTask{}
	value.result_locations.clear()
	unsafe { value.result_locations.free() }
	value.result_locations = []Location{}
	unsafe { value.error_message.free() }
	value.error_message = ''
	value.buffer.clear()
	unsafe { value.buffer.free() }
	value.buffer = []Native{}
	value.project.clear()
	unsafe { value.project.free() }
	value.project = []Native{}
	value.workspace.clear()
	unsafe { value.workspace.free() }
	value.workspace = []Native{}
	for i in 0 .. value.cleanup.len { value.cleanup[i].drop() }
	value.cleanup.clear()
	unsafe { value.cleanup.free() }
	value.cleanup = []arc.Arc[ReferenceCleanup]{}
	value.origin.clear()
	unsafe { value.origin.free() }
	value.origin = []Native{}
	value.links.clear()
	unsafe { value.links.free() }
	value.links = []HoverLink{}
	value.first_link.clear()
	unsafe { value.first_link.free() }
	value.first_link = []HoverLink{}
	value.locations.clear()
	unsafe { value.locations.free() }
	value.locations = []Location{}
	value.groups.clear()
	unsafe { value.groups.free() }
	value.groups = []LocationGroup{}
	value.lsp.clear()
	unsafe { value.lsp.free() }
	value.lsp = []LspLocation{}
	value.files.clear()
	unsafe { value.files.free() }
	value.files = []FileTarget{}
}

pub fn (mut value DeferredNavigation) drop() {
	value.host.drop()
	value.workspace.drop()
	value.source_pane.drop()
	value.buffer.drop()
	value.ranges.clear()
	unsafe { value.ranges.free() }
	value.ranges = []PointRange{}
	value.origin.clear()
	unsafe { value.origin.free() }
	value.origin = []Native{}
}

pub fn (mut value NativeBatch) drop() {
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []Native{}
}

pub fn (mut value LocationBatch) drop() {
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []Location{}
}

pub fn (mut value LinkBatch) drop() {
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []HoverLink{}
}

pub fn (mut value GroupBatch) drop() {
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []LocationGroup{}
}

pub fn (mut value ColorCallback) drop() {
	value.resource.drop()
}

pub fn (mut value TaskList) drop() {
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []NavigationTask{}
}

pub fn (mut value ReferenceCleanup) drop() {
	value.run() or {}
	value.editor.drop()
	value.completed.drop()
}

pub fn (mut value MovementRequest) drop() {
	value.display.drop()
	value.layout.clear()
	unsafe { value.layout.free() }
	value.layout = []Native{}
}

pub fn (mut value Call) drop() {
	value.objects.clear()
	unsafe { value.objects.free() }
	value.objects = []Native{}
	value.anchors.clear()
	unsafe { value.anchors.free() }
	value.anchors = []Anchor{}
	value.anchor_ranges.clear()
	unsafe { value.anchor_ranges.free() }
	value.anchor_ranges = []AnchorRange{}
	value.points.clear()
	unsafe { value.points.free() }
	value.points = []Point{}
	value.point_ranges.clear()
	unsafe { value.point_ranges.free() }
	value.point_ranges = []PointRange{}
	value.offsets.clear()
	unsafe { value.offsets.free() }
	value.offsets = []u64{}
	value.selections.clear()
	unsafe { value.selections.free() }
	value.selections = []Selection{}
	unsafe { value.text.free() }
	value.text = ''
	unsafe { value.type_key.free() }
	value.type_key = ''
	value.editors.clear()
	unsafe { value.editors.free() }
	value.editors = []arc.Arc[Editor]{}
	value.navigation.clear()
	unsafe { value.navigation.free() }
	value.navigation = []NavigationData{}
	value.links.clear()
	unsafe { value.links.free() }
	value.links = []LocationLink{}
	value.origins.clear()
	unsafe { value.origins.free() }
	value.origins = []Native{}
	value.targets.clear()
	unsafe { value.targets.free() }
	value.targets = []Native{}
	value.color.clear()
	unsafe { value.color.free() }
	value.color = []ColorCallback{}
}

pub fn (mut value Reply) drop() {
	value.points.clear()
	unsafe { value.points.free() }
	value.points = []Point{}
	value.anchors.clear()
	unsafe { value.anchors.free() }
	value.anchors = []Anchor{}
	value.anchor_ranges.clear()
	unsafe { value.anchor_ranges.free() }
	value.anchor_ranges = []AnchorRange{}
	value.fragments.clear()
	unsafe { value.fragments.free() }
	value.fragments = []RangeFragment{}
	value.native.clear()
	unsafe { value.native.free() }
	value.native = []Native{}
	value.positions.clear()
	unsafe { value.positions.free() }
	value.positions = []BufferPosition{}
	value.snapshots.clear()
	unsafe { value.snapshots.free() }
	value.snapshots = []Snapshot{}
	value.editors.clear()
	unsafe { value.editors.free() }
	value.editors = []arc.Arc[Editor]{}
	unsafe { value.text.free() }
	value.text = ''
}

pub fn (mut value PollReply) drop() {
	value.native.clear()
	unsafe { value.native.free() }
	value.native = []Native{}
	value.links.clear()
	unsafe { value.links.free() }
	value.links = []LocationLink{}
	value.locations.clear()
	unsafe { value.locations.free() }
	value.locations = []Location{}
	value.outlines.clear()
	unsafe { value.outlines.free() }
	value.outlines = []OutlineItem{}
	value.files.clear()
	unsafe { value.files.free() }
	value.files = []FileTarget{}
	value.url.clear()
	unsafe { value.url.free() }
	value.url = []string{}
	unsafe { value.error_message.free() }
	value.error_message = ''
}

pub fn (mut value Backend) drop() {
	value.resource.drop()
}
