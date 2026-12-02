// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Translated from hover_links.rs.
module hoverlinks

import sync.arc

pub enum Bias {
	left
	right
}

pub struct Anchor implements Copy {
pub:
	buffer_id u64
	version   u64
	offset    int
	bias      Bias
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct OffsetRange implements Copy {
pub:
	start int
	end   int
}

pub enum GotoDefinitionKind {
	symbol
	type_definition
}

pub struct InlayHighlight implements Copy {
pub:
	inlay          u64
	inlay_position Anchor
	range          OffsetRange
}

pub enum RangeKind {
	text
	inlay
}

pub struct RangeInEditor implements Copy {
pub:
	kind  RangeKind
	text  AnchorRange
	inlay InlayHighlight
}

pub struct LspPosition implements Copy {
pub:
	line      u32
	character u32
}

pub struct LspLocation implements IClone {
pub:
	uri   string
	start LspPosition
	end   LspPosition
}

pub enum TriggerKind {
	text
	inlay_hint
}

pub struct TriggerPoint implements IClone {
pub:
	kind      TriggerKind
	text      Anchor
	inlay     InlayHighlight
	location  LspLocation
	server_id u64
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub enum ResolvedPathKind {
	project_path
	abs_path
}

pub struct ResolvedPath implements IClone {
pub:
	kind         ResolvedPathKind
	project_path ProjectPath
	abs_path     string
	is_file      bool
}

pub struct ResolvedFileTarget implements IClone {
pub:
	resolved_path ResolvedPath
	row           ?u32
	column        ?u32
}

// These handles retain native GPUI allocation identity. A clone shares the
// allocation; it never manufactures a second numeric owner of that allocation.
pub struct Entity implements Owned, Drop {
	core arc.Arc[EntityCore]
}

struct EntityCore implements Drop {
	host Host
	id   u64
}

pub struct WeakEntity implements Owned, Drop {
	core arc.Weak[EntityCore]
	id   u64
}

pub struct Location implements IClone {
pub:
	buffer Entity
	range  AnchorRange
}

pub struct LocationLink implements IClone {
pub:
	origin ?Location
	target Location
}

pub enum LinkKind {
	url
	file
	text
	lsp_location
}

// LSP locations can refer to a buffer not yet loaded. Inlay hints, code lenses,
// and document links use this path, including file:///foo#9,16 targets.
// hover_links.rs adapted L103-L105
// Navigate to an LSP-given location whose buffer may not be loaded yet.
// Used by inlay-hint hover, code-lens references, and document-link
// targets that point inside a workspace file (e.g. `file:///foo#9,16`).
// end hover_links.rs adapted
pub struct HoverLink implements IClone {
pub:
	kind      LinkKind
	url       string
	file      ResolvedFileTarget
	text      ?LocationLink
	lsp       LspLocation
	server_id u64
}

pub struct NavigationEntry implements IClone {
pub:
	item     Entity
	position Anchor
}

pub struct DefinitionLocations implements Owned {
pub:
	editor    WeakEntity
	position  Anchor
	kind      GotoDefinitionKind
	locations []Location
	origin    ?NavigationEntry
}

pub struct OpenDefinitionLocations implements Owned, Drop {
	data arc.Arc[DefinitionLocations]
}

pub struct Host implements Owned, Drop {
	core arc.Arc[HostCore]
}

struct HostCore implements Drop {
	id  u64
	api NativeApi
}

pub struct NativeTask implements Copy {
pub:
	id u64
}

pub struct TaskLease implements Owned, Drop {
	host Host
	id   u64
mut:
	complete bool
	closed   bool
}

pub struct Snapshot implements IClone {
pub:
	native Entity
}

pub struct BufferSnapshot implements IClone {
pub:
	native        Entity
	buffer        Entity
	text          string
	project_path  ?ProjectPath
	path_suffixes []string
}

pub struct ResolvedAnchor implements Owned {
pub:
	buffer Entity
	anchor Anchor
}

pub struct PointForPosition implements Copy {
pub:
	next_valid DisplayPoint
	valid      bool
}

pub struct DisplayPoint implements Copy {
pub:
	row    u32
	column u32
}

pub struct MousePoint implements Copy {
pub:
	x f32
	y f32
}

pub struct Modifiers implements Copy {
pub:
	shift   bool
	command bool
	control bool
	alt     bool
}

pub struct EditorFacts implements Copy {
pub:
	pending_selection            bool
	pending_rename               bool
	cursor_visible               bool = true
	lsp_data_enabled             bool = true
	results_in_picker            bool
	fallback_find_all_references bool
	selection_head               Anchor
	has_context_menu             bool
}

pub struct ScrollAmount implements Copy {
pub:
	x f32
	y f32
}

pub struct PopoverRange implements Copy {
pub:
	id    u64
	range RangeInEditor
}

pub struct DocumentLink implements IClone {
pub:
	range     AnchorRange
	target    ?string
	server_id u64
}

pub struct DocumentPoll implements IClone {
pub:
	ready bool
	links []DocumentLink
}

pub struct DefinitionPoll implements IClone {
pub:
	ready  bool
	failed bool
	links  []LocationLink
}

pub struct ResolvePoll implements IClone {
pub:
	ready bool
	path  ?ResolvedPath
}

pub struct NavigationPoll implements Copy {
pub:
	ready     bool
	navigated bool
	failed    bool
}

pub struct ParsedFilePosition implements IClone {
pub:
	path   string
	row    ?u32
	column ?u32
}

pub struct UriFacts implements IClone {
pub:
	is_file       bool
	valid_lsp_uri bool
	fragment      ?string
}

pub struct FileCandidate implements IClone {
pub:
	path  string
	range OffsetRange
}

pub struct FoundText implements IClone {
pub:
	range AnchorRange
	text  string
}

pub struct FoundFile implements IClone {
pub:
	range  AnchorRange
	target ResolvedFileTarget
}

pub struct FilePoll implements Owned {
pub:
	ready bool
	found ?FoundFile
}

pub struct HoveredLinkState implements Owned {
pub mut:
	last_trigger_point TriggerPoint
	preferred_kind     GotoDefinitionKind
	symbol_range       ?RangeInEditor
	links              []HoverLink
	task               []HoverTask
}

pub struct Editor implements Owned {
	entity Entity
	host   Host
pub mut:
	hovered_link_state []HoveredLinkState
}

// Detached Rust tasks belong to the foreground executor, so dropping one
// editor does not cancel network/navigation work already detached from it.
pub struct ForegroundExecutor implements Owned {
	host Host
mut:
	click_tasks      []ClickTask
	navigation_tasks []NavigationTask
	deferred_actions []DeferredAction
}

struct NavigationTask implements Owned {
	editor WeakEntity
mut:
	task TaskLease
}

struct DeferredAction implements Owned {
	action OpenDefinitionLocations
	focus  Entity
}

enum HoverStage {
	document_links
	file
	definitions
	complete
}

pub struct HoverTask implements Owned {
	trigger        TriggerPoint
	preferred_kind GotoDefinitionKind
	buffer         Entity
	anchor         Anchor
	project        []Entity
	provider       []Entity
mut:
	stage              HoverStage
	native             []TaskLease
	file_work          []FileSearch
	detected_range     ?AnchorRange
	detected_target    ?string
	detected_server_id u64
	symbol_range       ?RangeInEditor
	links              []HoverLink
	has_result         bool
}

struct ClickTask implements Owned {
	editor    WeakEntity
	buffer    Entity
	anchor    Anchor
	position  Anchor
	workspace []WeakEntity
	kind      GotoDefinitionKind
	origin    ?NavigationEntry
	split     bool
mut:
	task  TaskLease
	links []HoverLink
}

struct FileAttempt implements IClone {
	path   string
	range  OffsetRange
	row    ?u32
	column ?u32
}

enum FilePhase {
	raw
	stripped
	raw_suffixes
	stripped_suffixes
}

pub struct FileSearch implements Owned {
	project    Entity
	buffer     Entity
	snapshot   BufferSnapshot
	filename   FoundText
	candidates []FileCandidate
mut:
	index          int
	phase          FilePhase
	suffix_index   int
	parsed         []ParsedFilePosition
	active_attempt []FileAttempt
	task           []TaskLease
	complete       bool
}
