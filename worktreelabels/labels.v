// Zed crates/git_ui_core/src/worktree_labels.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module worktreelabels

import ui
pub struct WorkspaceMenuWorktreeLabel implements IClone {
pub:
	icon ?string
	primary_name string
	secondary_name ?string
}
pub fn (label &WorkspaceMenuWorktreeLabel) text() string {
	if second := label.secondary_name { return '${label.primary_name}/${second}' }
	return label.primary_name.clone()
}
pub interface LabelHost {
	icon(name &string, frame ui.Rect) ui.Element
	measure(text &string) f64
}
pub fn (label &WorkspaceMenuWorktreeLabel) render(frame ui.Rect, host &LabelHost) ui.Element {
	mut children := []ui.Element{}
	mut x := 0.0
	if icon := label.icon {
		children << host.icon(&icon,ui.rect(0,0,14,frame.height))
		x += 16
	}
	primary_width := host.measure(&label.primary_name)
	children << ui.label('',label.primary_name.clone(),ui.rect(x,0,primary_width,frame.height),ui.TextStyle{})
	if second := label.secondary_name {
		children << ui.label('','/',ui.rect(x+primary_width,0,8,frame.height),ui.TextStyle{color:0x999999})
		children << ui.label('',second,ui.rect(x+primary_width+8,0,frame.width-x-primary_width-8,frame.height),ui.TextStyle{})
	}
	return ui.view('',frame,ui.BoxStyle{transparent:true},children)
}
pub struct RootWorktreeName {
pub:
	folder_name string
	worktree_name ?string
	in_checkout_subfolder bool
}
pub struct RootCheckout {
pub:
	path string
	common_dir string
	is_linked_worktree bool
	is_delta_checkout bool
}
pub struct PathPair {
pub:
	main_path string
	folder_path string
	git_main_path string
}
// Sibling workspace/project snapshot and platform-aware path adapters.
pub interface WorktreeHost {
	root_paths() []string
	repository_snapshots() []RootCheckout
	ordered_path_pairs() []PathPair
	starts_with(path &string, prefix &string) bool
	file_name(path &string) ?string
	delta_checkout_short_name(checkout &RootCheckout) ?string
	linked_worktree_short_name(checkout &RootCheckout) ?string
}
pub fn worktree_menu_labels(roots []RootWorktreeName) []WorkspaceMenuWorktreeLabel {
	mut labels := []WorkspaceMenuWorktreeLabel{}
	multiple := roots.len > 1
	for i in 0 .. roots.len {
		root := &roots[i]
		if name := root.worktree_name {
			if multiple || root.in_checkout_subfolder {
				labels << WorkspaceMenuWorktreeLabel{icon:'GitWorktree',primary_name:root.folder_name.clone(),secondary_name:name}
			} else { labels << WorkspaceMenuWorktreeLabel{icon:'GitWorktree',primary_name:name} }
		} else { labels << WorkspaceMenuWorktreeLabel{primary_name:root.folder_name.clone()} }
	}
	return labels
}
pub fn workspace_menu_worktree_labels(host &WorktreeHost) []WorkspaceMenuWorktreeLabel { return worktree_menu_labels(root_worktree_names(host)) }
pub fn root_worktree_names(host &WorktreeHost) []RootWorktreeName {
	roots := host.root_paths()
	repos := host.repository_snapshots()
	pairs := host.ordered_path_pairs()
	mut result := []RootWorktreeName{}
	for i in 0 .. roots.len {
		root := &roots[i]
		mut delta := false
		for j in 0 .. pairs.len {
			if pairs[j].folder_path == *root && pairs[j].main_path != pairs[j].git_main_path { delta=true; break }
		}
		mut best := -1
		for j in 0 .. repos.len {
			if host.starts_with(root,&repos[j].path) && (best<0 || repos[j].path.len>repos[best].path.len) { best=j }
		}
		if best<0 { result << RootWorktreeName{folder_name:host.file_name(root) or { '' }}; continue }
		c := &repos[best]
		result << root_worktree_name(root,c,delta,host)
	}
	return result
}
fn root_worktree_name(root &string, checkout &RootCheckout, delta bool, host &WorktreeHost) RootWorktreeName {
	folder := host.file_name(root) or { '' }
	if checkout.path != *root && !delta { return RootWorktreeName{folder_name:folder} }
	fallback := host.file_name(&checkout.path) or { folder.clone() }
	name := if delta { host.delta_checkout_short_name(checkout) or { fallback.clone() } } else if checkout.is_linked_worktree { host.linked_worktree_short_name(checkout) or { fallback.clone() } } else { 'main' }
	return RootWorktreeName{folder_name:folder,worktree_name:name,in_checkout_subfolder:checkout.path!=*root}
}
