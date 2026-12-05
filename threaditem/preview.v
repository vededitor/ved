// SPDX-License-Identifier: GPL-3.0-or-later
module threaditem

fn preview_worktree(name string,full_path string,branch ?string,kind WorktreeKind,highlights []int) ThreadItemWorktreeInfo {
 return ThreadItemWorktreeInfo{worktree_name:name,full_path:full_path,branch_name:branch,kind:kind,highlight_positions:highlights}
}
fn example(title string,item ThreadItem,theme &Theme) Node {
 return Node{kind:.example,text:title,children:[Node{kind:.column,style:Style{width_rem:18,border_px:1,border_color:theme.border_variant,background:theme.surface_background},children:[item.render(theme)]}]}
}
pub fn preview(theme &Theme) Node {
 mut items:=[]Node{}
 items<<example('Default',new_thread_item('ti-1','Linking to the Agent Panel Depending on Settings').icon('AiOpenAi').timestamp('15m'),theme)
 items<<example('Waiting for Confirmation',new_thread_item('ti-2b','Execute shell command in terminal').timestamp('2h').status(.waiting_for_confirmation),theme)
 items<<example('Error',new_thread_item('ti-2c','Failed to connect to language server').timestamp('5h').status(.error),theme)
 items<<example('Running Agent',new_thread_item('ti-3','Add line numbers option to FileEditBlock').icon('AiClaude').timestamp('23h').status(.running),theme)
 items<<example('In Worktree',new_thread_item('ti-4','Add line numbers option to FileEditBlock').icon('AiClaude').timestamp('2w').worktrees([preview_worktree('link-agent-panel','link-agent-panel',none,.linked,[]int{})]),theme)
 items<<example('With Changes',new_thread_item('ti-5','Managing user and project settings interactions').icon('AiClaude').timestamp('1mo').added(10).removed(3),theme)
 items<<example('Worktree + Changes + Timestamp',new_thread_item('ti-5b','Full metadata example').icon('AiClaude').worktrees([preview_worktree('my-project','my-project',none,.linked,[]int{})]).added(42).removed(17).timestamp('3w'),theme)
 items<<example('Worktree + Branch + Changes + Timestamp',new_thread_item('ti-5c','Full metadata with branch').icon('AiClaude').worktrees([preview_worktree('my-project','/worktrees/my-project/zed','feature-branch',.linked,[]int{})]).added(42).removed(17).timestamp('3w'),theme)
 items<<example('Long Branch + Changes (truncation)',new_thread_item('ti-5d','Metadata overflow with long branch name').icon('AiClaude').worktrees([preview_worktree('my-project','/worktrees/my-project/zed','fix-very-long-branch-name-here',.linked,[]int{})]).added(108).removed(53).timestamp('2d'),theme)
 items<<example('Main Worktree (hidden) + Changes + Timestamp',new_thread_item('ti-5e','Main worktree branch with diff stats').icon('ZedAgent').worktrees([preview_worktree('zed','/projects/zed','sidebar-show-branch-name',.main,[]int{})]).added(23).removed(8).timestamp('5m'),theme)
 items<<example('Long Worktree Name (truncation)',new_thread_item('ti-5f','Thread with a very long worktree name').icon('AiClaude').worktrees([preview_worktree('very-long-worktree-name-that-should-truncate','/worktrees/very-long-worktree-name/zed',none,.linked,[]int{})]).timestamp('1h'),theme)
 items<<example('Worktree with Search Highlights',new_thread_item('ti-5g','Filtered thread with highlighted worktree').icon('AiClaude').worktrees([preview_worktree('jade-glen','/worktrees/jade-glen/zed','fix-scrolling',.linked,[0,1,2,3])]).timestamp('3d'),theme)
 items<<example('Multiple Worktrees (no branches)',new_thread_item('ti-5h','Thread spanning multiple worktrees').icon('AiClaude').worktrees([preview_worktree('jade-glen','/worktrees/jade-glen/zed',none,.linked,[]int{}),preview_worktree('fawn-otter','/worktrees/fawn-otter/zed-slides',none,.linked,[]int{})]).timestamp('2h'),theme)
 items<<example('Multiple Worktrees with Branches',new_thread_item('ti-5i','Multi-root with per-worktree branches').icon('ZedAgent').worktrees([preview_worktree('jade-glen','/worktrees/jade-glen/zed','fix',.linked,[]int{}),preview_worktree('fawn-otter','/worktrees/fawn-otter/zed-slides','main',.linked,[]int{})]).timestamp('15m'),theme)
 items<<example('Project Name + Worktree + Branch',new_thread_item('ti-5j','Thread with project context').icon('AiClaude').project_name('my-remote-server').worktrees([preview_worktree('jade-glen','/worktrees/jade-glen/zed','feature-branch',.linked,[]int{})]).timestamp('1d'),theme)
 items<<example('Project Paths + Worktree (archive view)',new_thread_item('ti-5k','Archived thread with folder paths').icon('AiClaude').project_paths(paths(['/projects/zed','/projects/zed-slides'])).worktrees([preview_worktree('jade-glen','/worktrees/jade-glen/zed','feature',.linked,[]int{})]).timestamp('2mo'),theme)
 items<<example('All Metadata',new_thread_item('ti-5l','Thread with every metadata field populated').icon('ZedAgent').project_name('remote-dev').worktrees([preview_worktree('my-worktree','/worktrees/my-worktree/zed','main',.linked,[]int{})]).added(15).removed(4).timestamp('8h'),theme)
 items<<example('Focused Item (Keyboard Selection)',new_thread_item('ti-7','Implement keyboard navigation').icon('AiClaude').timestamp('12h').focused(true),theme)
 items<<example('Action Slot',new_thread_item('ti-9','Hover to see action button').icon('AiClaude').timestamp('6h').hovered(true).action_slot(Node{kind:.icon_button,id:'delete',text:'Trash',size:.small,color:Color{kind:.muted}}),theme)
 return Node{kind:.example_group,children:items}
}
