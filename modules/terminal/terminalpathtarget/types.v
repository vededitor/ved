// SPDX-License-Identifier: GPL-3.0-or-later
module terminalpathtarget

import sync.arc

pub struct HoveredWord implements IClone {
pub:
	text         string
	id           u64
	start_line   int
	start_column int
	end_line     int
	end_column   int
}

pub struct PathLikeTarget implements IClone {
pub:
	maybe_path        string
	working_directory ?string
	// Native PathBuf encoding is forwarded losslessly when a directory cannot
	// be represented by its display string (Unix bytes or Windows native units).
	native_working_directory ?[]u8
}

pub enum TargetKind {
	path
	worktree
}

// The sibling resolver supplies the complete resolved identity. display_path is
// its PathLike::to_string result, including Rust's lossy native-path conversion.
pub struct OpenTarget implements IClone {
pub:
	kind         TargetKind
	display_path string
	project_path string
	worktree_id  u64
	is_directory bool
	// Lossless native path and complete sibling Entry data are transported by
	// the resolver/editor adapters; tooltip text must never replace these bytes.
	native_path      []u8
	entry_payload    []u8
	position_payload []u8
	line             ?u32
	column           ?u32
}

pub struct HoverTarget implements IClone {
pub:
	tooltip      string
	hovered_word HoveredWord
}

pub struct TargetResult implements Owned, Drop {
mut:
	targets []OpenTarget
}

fn (mut result TargetResult) drop() { result.targets = []OpenTarget{} }

// An Option<OpenTarget> has exactly zero or one payload. Keep its backing storage
// private so an external resolver cannot produce several conflicting targets.
pub fn resolved_target(target OpenTarget) TargetResult {
	return TargetResult{ targets: [target] }
}

pub fn (result &TargetResult) found() bool { return result.targets.len > 0 }

// Return an independent target. The source task result is owning; no public
// reference to its projected array storage escapes this boundary.
pub fn (result &TargetResult) target() !OpenTarget {
	if result.targets.len == 0 { return error('no resolved target') }
	return result.targets[0].clone()
}

pub struct Workspace {
pub:
	id u64
}

pub struct Window {
pub:
	id u64
}

struct TerminalData {
mut:
	hover         []HoverTarget
	notifications int
}

// Typed local Entity<TerminalView> storage. A task receives only a Weak, just as
// cx.spawn's terminal_view argument does; closing the view must not keep it alive.
pub struct TerminalView implements Owned, Drop {
mut:
	data shared TerminalData
}

fn (mut view TerminalView) drop() {
	lock view.data {
		view.data.hover = []HoverTarget{}
	}
}

pub fn new_terminal() arc.Arc[TerminalView] {
	return arc.new(TerminalView{ data: TerminalData{} })
}

pub fn (view &TerminalView) hover() []HoverTarget {
	rlock view.data {
		mut result := []HoverTarget{}
		for item in view.data.hover { result << item.clone() }
		return result
	}
}

pub fn (view &TerminalView) has_hover() bool {
	rlock view.data {
		return view.data.hover.len > 0
	}
}

pub fn (view &TerminalView) notifications() int {
	rlock view.data {
		return view.data.notifications
	}
}

fn (view &TerminalView) set_hover(target &TargetResult, word &HoveredWord) {
	lock view.data {
		if target.found() {
			view.data.hover = [HoverTarget{
				tooltip:      target.targets[0].display_path.clone()
				hovered_word: word.clone()
			}]
		} else {
			view.data.hover = []HoverTarget{}
		}
		view.data.notifications++
	}
}

pub enum PathMatching {
	heuristic
}

pub struct ResolveRequest {
pub:
	workspace arc.Weak[Workspace] @[required]
	matching  PathMatching = .heuristic
	path      PathLikeTarget
}

pub struct OpenRequest {
pub:
	workspace arc.Weak[Workspace] @[required]
	target    OpenTarget
}

// Missing workspace/editor/GPUI modules implement these owned operations. Their
// concrete types must destroy retained captures and cancel unfinished operations.
// No default success implementation substitutes for resolving or opening a path.
pub interface ResolveOperation {
mut:
	await_target() TargetResult
}

pub interface OpenOperation {
mut:
	await_opened() !bool
}

pub interface HoverJoin {
mut:
	await_done()
}

pub interface OpenJoin {
mut:
	await_result() !TargetResult
}

pub interface Host {
	resolve_open_target(request ResolveRequest) ResolveTask
	open_resolved_target(request OpenRequest) OpenFuture
	spawn_hover(work HoverWork) HoverTask
	spawn_open(window &Window, work OpenWork) OpenTask
	detach_and_log_err(task OpenTask)
}

pub struct Services implements Owned, Drop {
mut:
	hosts []Host
}

fn (mut services Services) drop() { services.hosts = []Host{} }

fn (services &'a Services) host['a]() &'a Host { return &services.hosts[0] }

pub struct Context {
pub:
	terminal arc.Weak[TerminalView] @[required]
	services arc.Arc[Services]      @[required]
}

pub fn new_context(terminal &arc.Arc[TerminalView], host Host) Context {
	return Context{
		terminal: terminal.downgrade()
		services: arc.new(Services{ hosts: [host] })
	}
}
