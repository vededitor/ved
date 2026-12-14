// SPDX-License-Identifier: GPL-3.0-or-later
module vimcommand

// Exact source order determines ambiguous command-prefix precedence.
pub fn generate_commands() Commands {
	mut out := Commands{}
	out.values << Command{ prefix: 'w', suffix: 'rite', actions: [node_action(ActionNode{ kind: .save, save_intent: .save })], bang_actions: [node_action(ActionNode{ kind: .save, save_intent: .overwrite })], argument_handler: .save, range_handler: .save, has_filename: true }
	out.values << Command{ prefix: 'e', suffix: 'dit', actions: [external_action('editor::ReloadFile')], bang_actions: [external_action('editor::ReloadFile')], argument_handler: .edit, has_filename: true }
	out.values << Command{ prefix: 'r', suffix: 'ead', actions: [node_action(ActionNode{ kind: .read })], argument_handler: .read, range_handler: .read, has_filename: true }
	out.values << Command{ prefix: 'sp', suffix: 'lit', actions: [external_action('workspace::SplitHorizontal')], argument_handler: .split_horizontal, has_filename: true }
	out.values << Command{ prefix: 'vs', suffix: 'plit', actions: [external_action('workspace::SplitVertical')], argument_handler: .split_vertical, has_filename: true }
	out.values << Command{ prefix: 'tabe', suffix: 'dit', actions: [external_action('workspace::NewFile')], argument_handler: .edit, has_filename: true }
	out.values << Command{ prefix: 'tabnew', suffix: '', actions: [external_action('workspace::NewFile')], argument_handler: .edit, has_filename: true }
	out.values << Command{ prefix: 'q', suffix: 'uit', actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseActiveItem', save_intent: .close })], bang_actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseActiveItem', save_intent: .skip, close_pinned: true })] }
	out.values << Command{ prefix: 'wq', suffix: '', actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseActiveItem', save_intent: .save })], bang_actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseActiveItem', save_intent: .overwrite, close_pinned: true })] }
	out.values << Command{ prefix: 'x', suffix: 'it', actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseActiveItem', save_intent: .save_all })], bang_actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseActiveItem', save_intent: .overwrite, close_pinned: true })] }
	out.values << Command{ prefix: 'exi', suffix: 't', actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseActiveItem', save_intent: .save_all })], bang_actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseActiveItem', save_intent: .overwrite, close_pinned: true })] }
	out.values << Command{ prefix: 'up', suffix: 'date', actions: [node_action(ActionNode{ kind: .external, name: 'workspace::Save', save_intent: .save_all })] }
	out.values << Command{ prefix: 'wa', suffix: 'll', actions: [node_action(ActionNode{ kind: .external, name: 'workspace::SaveAll', save_intent: .save_all })], bang_actions: [node_action(ActionNode{ kind: .external, name: 'workspace::SaveAll', save_intent: .overwrite })] }
	out.values << Command{ prefix: 'qa', suffix: 'll', actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseAllItemsAndPanes', save_intent: .close })], bang_actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseAllItemsAndPanes', save_intent: .skip })] }
	out.values << Command{ prefix: 'quita', suffix: 'll', actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseAllItemsAndPanes', save_intent: .close })], bang_actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseAllItemsAndPanes', save_intent: .skip })] }
	out.values << Command{ prefix: 'xa', suffix: 'll', actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseAllItemsAndPanes', save_intent: .save_all })], bang_actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseAllItemsAndPanes', save_intent: .overwrite })] }
	out.values << Command{ prefix: 'wqa', suffix: 'll', actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseAllItemsAndPanes', save_intent: .save_all })], bang_actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseAllItemsAndPanes', save_intent: .overwrite })] }
	out.values << Command{ prefix: 'cq', suffix: 'uit', actions: [external_action('zed::Quit')] }
	out.values << Command{ prefix: 'bd', suffix: 'elete', actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseItemInAllPanes', save_intent: .close })], bang_actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseItemInAllPanes', save_intent: .skip, close_pinned: true })] }
	out.values << Command{ prefix: 'norm', suffix: 'al', actions: [node_action(ActionNode{ kind: .normal })], argument_handler: .normal, range_handler: .normal }
	out.values << Command{ prefix: 'bn', suffix: 'ext', actions: [external_action('workspace::ActivateNextItem')] }
	out.values << Command{ prefix: 'bN', suffix: 'ext', actions: [external_action('workspace::ActivatePreviousItem')] }
	out.values << Command{ prefix: 'bp', suffix: 'revious', actions: [external_action('workspace::ActivatePreviousItem')] }
	out.values << Command{ prefix: 'bf', suffix: 'irst', actions: [node_action(ActionNode{ kind: .external, name: 'workspace::ActivateItem', number: u64(0) })] }
	out.values << Command{ prefix: 'br', suffix: 'ewind', actions: [node_action(ActionNode{ kind: .external, name: 'workspace::ActivateItem', number: u64(0) })] }
	out.values << Command{ prefix: 'bl', suffix: 'ast', actions: [external_action('workspace::ActivateLastItem')] }
	out.values << Command{ prefix: 'buffers', suffix: '', action_name: 'tab_switcher::ToggleAll' }
	out.values << Command{ prefix: 'ls', suffix: '', action_name: 'tab_switcher::ToggleAll' }
	out.values << Command{ prefix: 'new', suffix: '', actions: [external_action('workspace::NewFileSplitHorizontal')] }
	out.values << Command{ prefix: 'vne', suffix: 'w', actions: [external_action('workspace::NewFileSplitVertical')] }
	out.values << Command{ prefix: 'tabn', suffix: 'ext', actions: [external_action('workspace::ActivateNextItem')] }
	out.values << Command{ prefix: 'tabp', suffix: 'revious', actions: [external_action('workspace::ActivatePreviousItem')] }
	out.values << Command{ prefix: 'tabN', suffix: 'ext', actions: [external_action('workspace::ActivatePreviousItem')] }
	out.values << Command{ prefix: 'tabc', suffix: 'lose', actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseActiveItem', save_intent: .close })] }
	out.values << Command{ prefix: 'tabo', suffix: 'nly', actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseOtherItems', save_intent: .close })], bang_actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseOtherItems', save_intent: .skip })] }
	out.values << Command{ prefix: 'on', suffix: 'ly', actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseInactiveTabsAndPanes', save_intent: .close })], bang_actions: [node_action(ActionNode{ kind: .external, name: 'workspace::CloseInactiveTabsAndPanes', save_intent: .skip })] }
	out.values << Command{ prefix: 'cl', suffix: 'ist', action_name: 'diagnostics::Deploy' }
	out.values << Command{ prefix: 'cc', suffix: '', actions: [external_action('editor::Hover')] }
	out.values << Command{ prefix: 'll', suffix: '', actions: [external_action('editor::Hover')] }
	out.values << Command{ prefix: 'cn', suffix: 'ext', actions: [external_action('editor::GoToDiagnostic')], range_handler: .count }
	out.values << Command{ prefix: 'cp', suffix: 'revious', actions: [external_action('editor::GoToPreviousDiagnostic')], range_handler: .count }
	out.values << Command{ prefix: 'cN', suffix: 'ext', actions: [external_action('editor::GoToPreviousDiagnostic')], range_handler: .count }
	out.values << Command{ prefix: 'lp', suffix: 'revious', actions: [external_action('editor::GoToPreviousDiagnostic')], range_handler: .count }
	out.values << Command{ prefix: 'lN', suffix: 'ext', actions: [external_action('editor::GoToPreviousDiagnostic')], range_handler: .count }
	out.values << Command{ prefix: 'j', suffix: 'oin', actions: [external_action('vim::JoinLines')], range_handler: .select_range }
	out.values << Command{ prefix: 'reflow', suffix: '', actions: [external_action('vim::Rewrap')], argument_handler: .reflow, range_handler: .select_range }
	out.values << Command{ prefix: 'fo', suffix: 'ld', actions: [external_action('editor::FoldSelectedRanges')], range_handler: .act_on_range }
	out.values << Command{ prefix: 'foldo', suffix: 'pen', actions: [external_action('editor::UnfoldLines')], bang_actions: [external_action('editor::UnfoldRecursive')], range_handler: .act_on_range }
	out.values << Command{ prefix: 'foldc', suffix: 'lose', actions: [external_action('editor::Fold')], bang_actions: [external_action('editor::FoldRecursive')], range_handler: .act_on_range }
	out.values << Command{ prefix: 'dif', suffix: 'fupdate', actions: [external_action('editor::ToggleSelectedDiffHunks')], range_handler: .act_on_range }
	out.values << Command{ prefix: 'rev', suffix: 'ert', action_name: 'git::Restore', range_handler: .act_on_range }
	out.values << Command{ prefix: 'd', suffix: 'elete', actions: [external_action('vim::VisualDeleteLine')], range_handler: .select_range }
	out.values << Command{ prefix: 'y', suffix: 'ank', actions: [node_action(ActionNode{ kind: .no_action })], range_handler: .yank }
	out.values << Command{ prefix: 'reg', suffix: 'isters', actions: [external_action('vim::ToggleRegistersView')], bang_actions: [external_action('vim::ToggleRegistersView')] }
	out.values << Command{ prefix: 'di', suffix: 'splay', actions: [external_action('vim::ToggleRegistersView')], bang_actions: [external_action('vim::ToggleRegistersView')] }
	out.values << Command{ prefix: 'marks', suffix: '', actions: [external_action('vim::ToggleMarksView')], bang_actions: [external_action('vim::ToggleMarksView')] }
	out.values << Command{ prefix: 'delm', suffix: 'arks', actions: [node_action(ActionNode{ kind: .argument_required })], bang_actions: [node_action(ActionNode{ kind: .delete_all_marks })], argument_handler: .marks }
	out.values << Command{ prefix: 'sor', suffix: 't', actions: [external_action('editor::SortLinesCaseSensitive')], range_handler: .select_range, default_range: buffer_range_all() }
	out.values << Command{ prefix: 'sort i', suffix: '', actions: [external_action('editor::SortLinesCaseInsensitive')], range_handler: .select_range, default_range: buffer_range_all() }
	out.values << Command{ prefix: 'E', suffix: 'xplore', action_name: 'project_panel::ToggleFocus' }
	out.values << Command{ prefix: 'H', suffix: 'explore', action_name: 'project_panel::ToggleFocus' }
	out.values << Command{ prefix: 'L', suffix: 'explore', action_name: 'project_panel::ToggleFocus' }
	out.values << Command{ prefix: 'S', suffix: 'explore', action_name: 'project_panel::ToggleFocus' }
	out.values << Command{ prefix: 'Ve', suffix: 'xplore', action_name: 'project_panel::ToggleFocus' }
	out.values << Command{ prefix: 'te', suffix: 'rm', action_name: 'terminal_panel::Toggle' }
	out.values << Command{ prefix: 'T', suffix: 'erm', action_name: 'terminal_panel::Toggle' }
	out.values << Command{ prefix: 'C', suffix: 'ollab', action_name: 'collab_panel::ToggleFocus' }
	out.values << Command{ prefix: 'A', suffix: 'I', action_name: 'agent::ToggleFocus' }
	out.values << Command{ prefix: 'G', suffix: 'it', action_name: 'git_panel::ToggleFocus' }
	out.values << Command{ prefix: 'D', suffix: 'ebug', action_name: 'debug_panel::ToggleFocus' }
	out.values << Command{ prefix: 'noh', suffix: 'lsearch', actions: [external_action('search::buffer_search::Dismiss')] }
	out.values << Command{ prefix: '$', suffix: '', actions: [external_action('vim::EndOfDocument')] }
	out.values << Command{ prefix: '%', suffix: '', actions: [external_action('vim::EndOfDocument')] }
	out.values << Command{ prefix: '0', suffix: '', actions: [external_action('vim::StartOfDocument')] }
	out.values << Command{ prefix: 'ex', suffix: '', actions: [external_action('editor::ReloadFile')], bang_actions: [external_action('editor::ReloadFile')] }
	out.values << Command{ prefix: 'cpp', suffix: 'link', actions: [external_action('editor::CopyPermalinkToLine')], range_handler: .act_on_range }
	out.values << Command{ prefix: 'opt', suffix: 'ions', action_name: 'zed::OpenDefaultSettings' }
	out.values << Command{ prefix: 'map', suffix: '', action_name: 'vim::OpenDefaultKeymap' }
	out.values << Command{ prefix: 'h', suffix: 'elp', actions: [external_action('zed::OpenDocs')] }
	return Commands{ values: out.values.clone() }
}

// Host App owns this cache. Immutable borrows replace the source main-thread OnceLock.
pub fn commands(cache &Commands) Commands {
	mut out := Commands{}
	for entry in cache.values { out.values << entry.clone() }
	return Commands{ values: out.values.clone() }
}
