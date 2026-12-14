// SPDX-License-Identifier: GPL-3.0-or-later
// Pinned zed_actions derive expansion; see action_metadata.json.
module zedactions

pub struct OpenBrowser implements Owned, IClone {
pub mut:
	url SharedText
}

pub struct OpenZedUrl implements Owned, IClone {
pub mut:
	url SharedText
}

pub struct ChangeKeybinding implements Owned, IClone {
pub mut:
	action string
}

pub struct Extensions implements Owned, IClone {
pub mut:
	// Filters the extensions page down to extensions that are in the specified category.
	category_filter ?ExtensionCategoryFilter
	// Focuses just the extension with the specified ID.
	id ?string
}

pub struct AcpRegistry implements Owned, IClone {
}

pub struct ShowCallStats implements Owned, IClone {
}

pub struct DecreaseBufferFontSize implements Owned, IClone {
pub mut:
	persist bool
}

pub struct IncreaseBufferFontSize implements Owned, IClone {
pub mut:
	persist bool
}

pub struct OpenSettingsAt implements Owned, IClone {
pub mut:
	// A path to a specific setting (e.g. `theme.mode`)
	path string
	// The settings file to select before opening `path`. When omitted, the
	// existing settings file selection is preserved.
	target ?OpenSettingsAtTarget
}

pub struct OpenSettingsPage implements Owned, IClone {
pub mut:
	// A settings page title (e.g. `AI`).
	page string
	// The settings file to select before opening `page`. When omitted, the
	// existing settings file selection is preserved.
	target ?OpenSettingsAtTarget
}

pub struct ResetBufferFontSize implements Owned, IClone {
pub mut:
	persist bool
}

pub struct DecreaseUiFontSize implements Owned, IClone {
pub mut:
	persist bool
}

pub struct IncreaseUiFontSize implements Owned, IClone {
pub mut:
	persist bool
}

pub struct ResetUiFontSize implements Owned, IClone {
pub mut:
	persist bool
}

pub struct ResetAllZoom implements Owned, IClone {
pub mut:
	persist bool
}

pub struct CreateWorktree implements Owned, IClone {
pub mut:
	// When this is None, Zed will randomly generate a worktree name.
	worktree_name ?string
	branch_target NewWorktreeBranchTarget
}

pub struct SwitchWorktree implements Owned, IClone {
pub mut:
	path         string
	display_name string
}

pub struct OpenWorktreeInNewWindow implements Owned, IClone {
pub mut:
	path string
}

pub struct ThemeSelectorToggle implements Owned, IClone {
pub mut:
	// A list of theme names to filter the theme selector down to.
	themes_filter ?[]string
}

pub struct IconThemeSelectorToggle implements Owned, IClone {
pub mut:
	// A list of icon theme names to filter the theme selector down to.
	themes_filter ?[]string
}

pub struct SearchNewSearchInDirectory implements Owned, IClone {
pub mut:
	directory string
}

pub struct BufferSearchDeploy implements Owned, IClone {
pub mut:
	focus                    bool = true
	replace_enabled          bool
	selection_search_enabled bool
}

pub struct SettingsProfileSelectorToggle implements Owned, IClone {
}

pub struct AgentSelectAgent implements Owned, IClone {
pub mut:
	// The id of the agent to select.
	agent string
}

pub struct AgentReviewBranchDiff implements Owned, IClone {
pub mut:
	// The full text of the diff to review.
	diff_text SharedText
	// The base ref that the diff was computed against (e.g. "main").
	base_ref SharedText
}

pub struct AgentConflictContent implements Owned, IClone {
pub mut:
	file_path          string
	conflict_text      string
	ours_branch_name   string
	theirs_branch_name string
}

pub struct AgentResolveConflictsWithAgent implements Owned, IClone {
pub mut:
	// Individual conflicts with their full text.
	conflicts []AgentConflictContent
}

pub struct AgentResolveConflictedFilesWithAgent implements Owned, IClone {
pub mut:
	// File paths with unresolved conflicts (for project-wide resolution).
	conflicted_file_paths []string
}

pub struct AssistantInlineAssist implements Owned, IClone {
pub mut:
	prompt ?string
}

pub struct OpenRecent implements Owned, IClone {
pub mut:
	create_new_window ?bool
}

pub struct OpenRemote implements Owned, IClone {
pub mut:
	from_existing_connection bool
	create_new_window        ?bool
}

pub struct OpenDevContainer implements Owned, IClone {
}

pub struct Rerun implements Owned, IClone {
pub mut:
	// Controls whether the task context is reevaluated prior to execution of a task.
	// If it is not, environment variables such as ZED_COLUMN, ZED_FILE are gonna be the same as in the last execution of a task
	// If it is, these variables will be updated to reflect current state of editor at the time task::Rerun is executed.
	// default: false
	reevaluate_context bool
	// Overrides `allow_concurrent_runs` property of the task being reran.
	// Default: null
	allow_concurrent_runs ?bool
	// Overrides `use_new_terminal` property of the task being reran.
	// Default: null
	use_new_terminal ?bool
	// If present, rerun the task with this ID, otherwise rerun the last task.
	task_id ?string
}

pub struct WslConnectionOptions implements Owned, IClone {
pub mut:
	distro_name string
	user        ?string
}

pub struct WslActionsOpenFolderInWsl implements Owned, IClone {
pub mut:
	create_new_window ?bool
}

pub struct WslActionsOpenWsl implements Owned, IClone {
pub mut:
	create_new_window ?bool
}

pub struct AgentsSidebarToggleThreadSwitcher implements Owned, IClone {
pub mut:
	select_last bool
}

pub struct ZedOpenSettings implements Owned, IClone {
}

pub struct ZedOpenSettingsFile implements Owned, IClone {
}

pub struct ZedOpenProjectSettings implements Owned, IClone {
}

pub struct ZedOpenProjectTasks implements Owned, IClone {
}

pub struct ZedOpenWorktreeSetupTasks implements Owned, IClone {
}

pub struct ZedOpenDefaultKeymap implements Owned, IClone {
}

pub struct ZedOpenKeymapFile implements Owned, IClone {
}

pub struct ZedOpenKeymap implements Owned, IClone {
}

pub struct ZedOpenAccountSettings implements Owned, IClone {
}

pub struct ZedOpenServerSettings implements Owned, IClone {
}

pub struct ZedQuit implements Owned, IClone {
}

pub struct ZedAbout implements Owned, IClone {
}

pub struct ZedOpenDocs implements Owned, IClone {
}

pub struct ZedOpenLicenses implements Owned, IClone {
}

pub struct ZedOpenStatusPage implements Owned, IClone {
}

pub struct ZedGetMerch implements Owned, IClone {
}

pub struct ZedOpenTelemetryLog implements Owned, IClone {
}

pub struct ZedOpenPerformanceProfiler implements Owned, IClone {
}

pub struct ZedOpenOnboarding implements Owned, IClone {
}

pub struct ZedShowUpdateNotification implements Owned, IClone {
}

pub struct EditorMoveUp implements Owned, IClone {
}

pub struct EditorMoveDown implements Owned, IClone {
}

pub struct EditorRevealInFileManager implements Owned, IClone {
}

pub struct DevToggleInspector implements Owned, IClone {
}

pub struct DevToggleFpsOverlay implements Owned, IClone {
}

pub struct DevResetFrameOverlayStats implements Owned, IClone {
}

pub struct DevOpenKeyContextView implements Owned, IClone {
}

pub struct RemoteDebugSimulateDisconnect implements Owned, IClone {
}

pub struct RemoteDebugSimulateTimeout implements Owned, IClone {
}

pub struct RemoteDebugSimulateTimeoutExhausted implements Owned, IClone {
}

pub struct WorkspaceCopyPath implements Owned, IClone {
}

pub struct WorkspaceCopyRelativePath implements Owned, IClone {
}

pub struct WorkspaceOpenWithSystem implements Owned, IClone {
}

pub struct GitCheckoutBranch implements Owned, IClone {
}

pub struct GitSwitch implements Owned, IClone {
}

pub struct GitSelectRepo implements Owned, IClone {
}

pub struct GitCreateRemote implements Owned, IClone {
}

pub struct GitBranch implements Owned, IClone {
}

pub struct GitViewUncommittedChanges implements Owned, IClone {
}

pub struct GitViewUnstagedChanges implements Owned, IClone {
}

pub struct GitViewStagedChanges implements Owned, IClone {
}

pub struct GitViewStash implements Owned, IClone {
}

pub struct GitWorktree implements Owned, IClone {
}

pub struct GitCreatePullRequest implements Owned, IClone {
}

pub struct ToastRunAction implements Owned, IClone {
}

pub struct CommandPaletteToggle implements Owned, IClone {
}

pub struct TextFinderToggle implements Owned, IClone {
}

pub struct ProjectPanelToggle implements Owned, IClone {
}

pub struct ProjectPanelToggleFocus implements Owned, IClone {
}

pub struct FeedbackEmailZed implements Owned, IClone {
}

pub struct FeedbackFileBugReport implements Owned, IClone {
}

pub struct FeedbackRequestFeature implements Owned, IClone {
}

pub struct ThemeToggleMode implements Owned, IClone {
}

pub struct SearchFocusSearch implements Owned, IClone {
}

pub struct SearchSelectNextMatch implements Owned, IClone {
}

pub struct SearchSelectPreviousMatch implements Owned, IClone {
}

pub struct SearchToggleCaseSensitive implements Owned, IClone {
}

pub struct SearchToggleIncludeIgnored implements Owned, IClone {
}

pub struct BufferSearchDeployReplace implements Owned, IClone {
}

pub struct BufferSearchDismiss implements Owned, IClone {
}

pub struct BufferSearchFocusEditor implements Owned, IClone {
}

pub struct BufferSearchUseSelectionForFind implements Owned, IClone {
}

pub struct AgentOpenSettings implements Owned, IClone {
}

pub struct AgentOpenOnboardingModal implements Owned, IClone {
}

pub struct AgentResetOnboarding implements Owned, IClone {
}

pub struct AgentChat implements Owned, IClone {
}

pub struct AgentToggleModelSelector implements Owned, IClone {
}

pub struct AgentCycleFavoriteModels implements Owned, IClone {
}

pub struct AgentReauthenticateAgent implements Owned, IClone {
}

pub struct AgentLogoutAgent implements Owned, IClone {
}

pub struct AgentAddSelectionToThread implements Owned, IClone {
}

pub struct AgentResetAgentZoom implements Owned, IClone {
}

pub struct AgentPasteRaw implements Owned, IClone {
}

pub struct AgentToggle implements Owned, IClone {
}

pub struct AgentToggleFocus implements Owned, IClone {
}

pub struct AgentFocusAgent implements Owned, IClone {
}

pub struct AgentOpenSkillCreator implements Owned, IClone {
}

pub struct AgentCreateSkillFromUrl implements Owned, IClone {
}

pub struct AgentOpenGlobalAgentsMdRules implements Owned, IClone {
}

pub struct AgentOpenProjectAgentsMdRules implements Owned, IClone {
}

pub struct AgentManageSkills implements Owned, IClone {
}

pub struct OutlineToggleOutline implements Owned, IClone {
}

pub struct ZedPredictOnboardingOpenZedPredictOnboarding implements Owned, IClone {
}

pub struct CallHierarchyShowIncomingCalls implements Owned, IClone {
}

pub struct CallHierarchyShowOutgoingCalls implements Owned, IClone {
}

pub struct CallHierarchyToggleDirection implements Owned, IClone {
}

pub struct DebugPanelToggle implements Owned, IClone {
}

pub struct DebugPanelToggleFocus implements Owned, IClone {
}

pub struct DebuggerToggleEnableBreakpoint implements Owned, IClone {
}

pub struct DebuggerUnsetBreakpoint implements Owned, IClone {
}

pub struct DebuggerOpenProjectDebugTasks implements Owned, IClone {
}

pub struct VimOpenDefaultKeymap implements Owned, IClone {
}

pub struct MarkdownOpenPreview implements Owned, IClone {
}

pub struct MarkdownOpenPreviewToTheSide implements Owned, IClone {
}

pub struct SvgOpenPreview implements Owned, IClone {
}

pub struct SvgOpenPreviewToTheSide implements Owned, IClone {
}

pub struct AgentsSidebarFocusSidebarFilter implements Owned, IClone {
}

pub struct NotebookOpenNotebook implements Owned, IClone {
}

pub struct NotebookRunAll implements Owned, IClone {
}

pub struct NotebookRun implements Owned, IClone {
}

pub struct NotebookRunAndAdvance implements Owned, IClone {
}

pub struct NotebookClearOutputs implements Owned, IClone {
}

pub struct NotebookMoveCellUp implements Owned, IClone {
}

pub struct NotebookMoveCellDown implements Owned, IClone {
}

pub struct NotebookAddMarkdownBlock implements Owned, IClone {
}

pub struct NotebookAddCodeBlock implements Owned, IClone {
}

pub struct NotebookDeleteCell implements Owned, IClone {
}

pub struct NotebookRestartKernel implements Owned, IClone {
}

pub struct NotebookInterruptKernel implements Owned, IClone {
}

pub struct NotebookNotebookMoveDown implements Owned, IClone {
}

pub struct NotebookNotebookMoveUp implements Owned, IClone {
}

pub struct NotebookEnterEditMode implements Owned, IClone {
}

pub struct NotebookEnterCommandMode implements Owned, IClone {
}

pub struct GitPanelToggleFocus implements Owned, IClone {
}
