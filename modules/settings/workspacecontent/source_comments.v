// SPDX-License-Identifier: GPL-3.0-or-later
module workspacecontent

// Exact production comments from the pinned source.

// Source line 16
/// Active pane styling settings.

// Source line 18
/// The text rendering mode to use.

// Source line 19
///

// Source line 20
/// Default: platform_default

// Source line 22
/// Whether to render windows using the Display P3 color space (macOS only).

// Source line 23
///

// Source line 24
/// Default: false

// Source line 26
/// Layout mode for the bottom dock

// Source line 27
///

// Source line 28
/// Default: contained

// Source line 30
/// Direction to split horizontally.

// Source line 31
///

// Source line 32
/// Default: "down"

// Source line 34
/// Direction to split vertically.

// Source line 35
///

// Source line 36
/// Default: "right"

// Source line 38
/// Centered layout related settings.

// Source line 40
/// Whether or not to prompt the user to confirm before closing the application.

// Source line 41
///

// Source line 42
/// Default: false

// Source line 44
/// Whether or not to show the call status icon in the status bar.

// Source line 45
///

// Source line 46
/// Default: true

// Source line 48
/// When to automatically save edited buffers.

// Source line 49
///

// Source line 50
/// Default: off

// Source line 52
/// Controls previous session restoration in freshly launched Zed instance.

// Source line 53
/// Values: empty_tab, last_workspace, last_session, launchpad

// Source line 54
/// Default: last_session

// Source line 56
/// The default behavior when opening paths from the CLI without

// Source line 57
/// an explicit `-e` or `-n` flag.

// Source line 58
///

// Source line 59
/// Default: existing_window

// Source line 61
/// The default behavior when opening projects from the UI.

// Source line 62
///

// Source line 63
/// Default: existing_window

// Source line 65
/// Whether to attempt to restore previous file's state when opening it again.

// Source line 66
/// The state is stored per pane.

// Source line 67
/// When disabled, defaults are applied instead of the state restoration.

// Source line 68
///

// Source line 69
/// E.g. for editors, selections, folds and scroll positions are restored, if the same file is closed and, later, opened again in the same pane.

// Source line 70
/// When disabled, a single selection in the very beginning of the file, zero scroll position and no folds state is used as a default.

// Source line 71
///

// Source line 72
/// Default: true

// Source line 74
/// Whether to reveal an already open file in an existing pane instead of opening it in the active pane.

// Source line 75
///

// Source line 76
/// Default: false

// Source line 78
/// The size of the workspace split drop targets on the outer edges.

// Source line 79
/// Given as a fraction that will be multiplied by the smaller dimension of the workspace.

// Source line 80
///

// Source line 81
/// Default: `0.2` (20% of the smaller dimension of the workspace)

// Source line 84
/// Whether to close the window when using 'close active item' on a workspace with no tabs

// Source line 85
///

// Source line 86
/// Default: auto ("on" on macOS, "off" otherwise)

// Source line 88
/// Whether to optimize Zed's interface for assistive technology such as

// Source line 89
/// screen readers.

// Source line 90
///

// Source line 91
/// Default: false

// Source line 93
/// Whether to use the system provided dialogs for Open and Save As.

// Source line 94
/// When set to false, Zed will use the built-in keyboard-first pickers.

// Source line 95
///

// Source line 96
/// Default: true

// Source line 98
/// Whether to use the system provided prompts.

// Source line 99
/// When set to false, Zed will use the built-in prompts.

// Source line 100
/// Note that this setting has no effect on Linux, where Zed will always

// Source line 101
/// use the built-in prompts.

// Source line 102
///

// Source line 103
/// Default: true

// Source line 105
/// Aliases for the command palette. When you type a key in this map,

// Source line 106
/// it will be assumed to equal the value.

// Source line 107
///

// Source line 108
/// Default: {}

// Source line 111
/// Maximum open tabs in a pane. Will not close an unsaved

// Source line 112
/// tab. Set to `None` for unlimited tabs.

// Source line 113
///

// Source line 114
/// Default: none

// Source line 116
/// What to show when opening a new window.

// Source line 117
/// Values: empty_tab, launchpad, readme

// Source line 118
/// Default: launchpad

// Source line 120
/// What to do when the last window is closed

// Source line 121
///

// Source line 122
/// Default: auto (nothing on macOS, "app quit" otherwise)

// Source line 124
/// Whether to resize all the panels in a dock when resizing the dock.

// Source line 125
///

// Source line 126
/// Default: ["left"]

// Source line 128
/// Whether to automatically close files that have been deleted on disk.

// Source line 129
///

// Source line 130
/// Default: false

// Source line 132
/// Whether to allow windows to tab together based on the user's tabbing preference (macOS only).

// Source line 133
///

// Source line 134
/// Default: false

// Source line 136
/// Which fullscreen mode the `zed::ToggleFullScreen` action enters (macOS only).

// Source line 137
///

// Source line 138
/// Default: native

// Source line 140
/// Whether to show padding for zoomed panels.

// Source line 141
/// When enabled, zoomed bottom panels will have some top padding,

// Source line 142
/// while zoomed left/right panels will have padding to the right/left (respectively).

// Source line 143
///

// Source line 144
/// Default: true

// Source line 146
/// Whether invoking a panel's `ToggleFocus` action while the panel is

// Source line 147
/// already focused closes the panel, instead of just moving focus back

// Source line 148
/// to the editor. This only applies to a panel's focus-toggle action, not

// Source line 149
/// to its regular visibility-toggle action.

// Source line 150
///

// Source line 151
/// Default: false

// Source line 153
/// Window title template.

// Source line 154
///

// Source line 155
/// Available variables are `${projectName}`, `${fileName}`,

// Source line 156
/// `${filePath}`, `${relativePath}`, `${fileStem}`, `${remoteName}`,

// Source line 157
/// `${remoteHost}`, `${appName}`, `${branch}`,

// Source line 158
/// and `${separator}`.

// Source line 159
/// `${separator}` is omitted when adjacent variables are empty,

// Source line 160
/// but literal text is preserved.

// Source line 161
/// The collaboration indicator, when present, is appended after the

// Source line 162
/// rendered template.

// Source line 163
/// If the template renders to nothing, the default template is used instead.

// Source line 164
///

// Source line 165
/// Default: `${projectName}${separator}${fileName}`

// Source line 167
/// String substituted for `${separator}` in the window title format.

// Source line 168
/// Include any surrounding whitespace in the value.

// Source line 169
///

// Source line 170
/// Default: ` — `

// Source line 172
/// Controls whether Zed or the window manager or compositor draws window decorations on Linux.

// Source line 173
///

// Source line 174
/// Default: client

// Source line 176
/// Whether the focused panel follows the mouse location

// Source line 177
/// Default: false

// Source line 184
/// Whether to show the Git file status on a tab item.

// Source line 185
///

// Source line 186
/// Default: false

// Source line 188
/// Position of the close button in a tab.

// Source line 189
///

// Source line 190
/// Default: right

// Source line 192
/// Whether to show the file icon for a tab.

// Source line 193
///

// Source line 194
/// Default: false

// Source line 196
/// What to do after closing the current tab.

// Source line 197
///

// Source line 198
/// Default: history

// Source line 200
/// Which files containing diagnostic errors/warnings to mark in the tabs.

// Source line 201
/// This setting can take the following three values:

// Source line 202
///

// Source line 203
/// Default: off

// Source line 205
/// When to show the close button on tabs.

// Source line 206
///

// Source line 207
/// Default: hover

// Source line 214
/// Whether to show opened editors as preview tabs.

// Source line 215
/// Preview tabs do not stay open, are reused until explicitly set to be kept open opened (via double-click or editing) and show file names in italic.

// Source line 216
///

// Source line 217
/// Default: true

// Source line 219
/// Whether to open tabs in preview mode when opened from the project panel

// Source line 220
/// with a single click or the `project_panel::Open` action.

// Source line 221
///

// Source line 222
/// Default: true

// Source line 224
/// Whether to open tabs in preview mode when selected from the file finder.

// Source line 225
///

// Source line 226
/// Default: false

// Source line 228
/// Whether to open tabs in preview mode when opened from a multibuffer.

// Source line 229
///

// Source line 230
/// Default: true

// Source line 232
/// Whether to open tabs in preview mode when code navigation is used to open a multibuffer.

// Source line 233
///

// Source line 234
/// Default: false

// Source line 236
/// Whether to open tabs in preview mode when code navigation is used to open a single file.

// Source line 237
///

// Source line 238
/// Default: true

// Source line 240
/// Whether to keep tabs in preview mode when code navigation is used to navigate away from them.

// Source line 241
/// If `enable_preview_file_from_code_navigation` or `enable_preview_multibuffer_from_code_navigation` is also true, the new tab may replace the existing one.

// Source line 242
///

// Source line 243
/// Default: false

// Source line 335
/// Size of the border surrounding the active pane.

// Source line 336
/// When set to 0, the active pane doesn't have any border.

// Source line 337
/// The border is drawn inset.

// Source line 338
///

// Source line 339
/// Default: `0.0`

// Source line 341
/// Opacity of inactive panels.

// Source line 342
/// When set to 1.0, the inactive panes have the same opacity as the active one.

// Source line 343
/// If set to 0, the inactive panes content will not be visible at all.

// Source line 344
/// Values are clamped to the [0.0, 1.0] range.

// Source line 345
///

// Source line 346
/// Default: `1.0`

// Source line 366
/// Contained between the left and right docks

// Source line 369
/// Takes up the full width of the window

// Source line 371
/// Extends under the left dock while snapping to the right dock

// Source line 373
/// Extends under the right dock while snapping to the left dock

// Source line 392
/// Use macOS's native fullscreen, which moves the window into its own

// Source line 393
/// Mission Control space.

// Source line 396
/// Resize the window to cover the entire screen, including the menu bar and,

// Source line 397
/// on notched displays, the area around the notch.

// Source line 401
/// Configures what draws Zed's window decorations on Linux.

// Source line 402
/// This setting has no effect on other platforms.

// Source line 418
/// Zed draws its own window decorations/titlebar (client-side decoration).

// Source line 421
/// The window manager or compositor draws the server-side window

// Source line 422
/// decorations (not supported by GNOME Wayland).

// Source line 441
/// Match platform conventions by default, so "on" on macOS and "off" everywhere else

// Source line 444
/// Close the window when there are no tabs

// Source line 446
/// Leave the window open when there are no tabs

// Source line 476
/// Open directories as a new workspace in the current Zed window's sidebar.

// Source line 480
/// Open paths in a new window unless they are subpaths of an existing project.

// Source line 501
/// Open projects in the current Zed window.

// Source line 505
/// Open projects in a new window.

// Source line 526
/// Always start with an empty editor tab

// Source line 529
/// Restore the workspace that was closed last.

// Source line 531
/// Restore all workspaces that were open when quitting Zed.

// Source line 534
/// Show the launchpad with recent projects (no tabs).

// Source line 541
/// Whether or not to show the tab bar in the editor.

// Source line 542
///

// Source line 543
/// Default: true

// Source line 545
/// Whether or not to show the navigation history buttons in the tab bar.

// Source line 546
///

// Source line 547
/// Default: true

// Source line 549
/// Whether or not to show the tab bar buttons.

// Source line 550
///

// Source line 551
/// Default: true

// Source line 553
/// Whether or not to show pinned tabs in a separate row.

// Source line 554
/// When enabled, pinned tabs appear in a top row and unpinned tabs in a bottom row.

// Source line 555
///

// Source line 556
/// Default: false

// Source line 563
/// Whether to show the status bar.

// Source line 564
///

// Source line 565
/// Default: true

// Source line 568
/// Whether to show the name of the active file in the status bar.

// Source line 569
///

// Source line 570
/// Default: false

// Source line 572
/// Whether to display the active language button in the status bar.

// Source line 573
///

// Source line 574
/// Default: true

// Source line 576
/// Whether to show the cursor position button in the status bar.

// Source line 577
///

// Source line 578
/// Default: true

// Source line 580
/// Whether to show active line endings button in the status bar.

// Source line 581
///

// Source line 582
/// Default: false

// Source line 584
/// Whether to show the active encoding button in the status bar.

// Source line 585
///

// Source line 586
/// Default: non_utf8

// Source line 588
/// Whether to show an indicator while multi-stroke input is pending.

// Source line 589
/// If the input has a timeout, a countdown is shown and hovering the indicator pauses it.

// Source line 590
/// Its binding preview popover is disabled when the which-key popup is enabled.

// Source line 591
///

// Source line 592
/// Default: true

// Source line 645
/// Disable autosave.

// Source line 647
/// Save after inactivity period of `milliseconds`.

// Source line 649
/// Autosave when focus changes.

// Source line 651
/// Autosave when the active window changes.

// Source line 708
/// The relative width of the left padding of the central pane from the

// Source line 709
/// workspace when the centered layout is used.

// Source line 710
///

// Source line 711
/// Default: 0.2

// Source line 713
// The relative width of the right padding of the central pane from the

// Source line 714
// workspace when the centered layout is used.

// Source line 715
///

// Source line 716
/// Default: 0.2

// Source line 736
/// Show an empty untitled buffer when opening a new window

// Source line 738
/// Show the launchpad with recent projects when opening a new window

// Source line 741
/// Open a root-level README in a preview tab when opening a project with no open items.

// Source line 742
/// Leave the pane empty if no README is found.

// Source line 761
/// Match platform conventions by default, so don't quit on macOS, and quit on other platforms

// Source line 764
/// Quit the application the last window is closed

// Source line 784
/// Use platform default behavior.

// Source line 787
/// Use subpixel (ClearType-style) text rendering.

// Source line 789
/// Use grayscale text rendering.

// Source line 805
/// Whether to automatically open newly created files in the editor.

// Source line 806
///

// Source line 807
/// Default: true

// Source line 809
/// Whether to automatically open files after pasting or duplicating them.

// Source line 810
///

// Source line 811
/// Default: true

// Source line 813
/// Whether to automatically open files dropped from external sources.

// Source line 814
///

// Source line 815
/// Default: true

// Source line 822
/// Whether to show the project panel button in the status bar.

// Source line 823
///

// Source line 824
/// Default: true

// Source line 826
/// Whether to hide gitignore files in the project panel.

// Source line 827
///

// Source line 828
/// Default: false

// Source line 830
/// Customize default width (in pixels) taken by project panel

// Source line 831
///

// Source line 832
/// Default: 240

// Source line 834
/// The position of project panel

// Source line 835
///

// Source line 836
/// Default: right (Agentic layout), left (Classic layout)

// Source line 838
// TODO

// Source line 840
/// Spacing between worktree entries in the project panel.

// Source line 841
///

// Source line 842
/// Default: comfortable

// Source line 844
/// Whether to show file icons in the project panel.

// Source line 845
///

// Source line 846
/// Default: true

// Source line 848
/// What to show for directories in the project panel.

// Source line 849
///

// Source line 850
/// Default: icon

// Source line 852
/// Whether to show the git status in the project panel.

// Source line 853
///

// Source line 854
/// Default: true

// Source line 856
/// Amount of indentation (in pixels) for nested items.

// Source line 857
///

// Source line 858
/// Default: 20

// Source line 860
/// Whether to reveal it in the project panel automatically,

// Source line 861
/// when a corresponding project entry becomes active.

// Source line 862
/// Gitignored entries are never auto revealed.

// Source line 863
///

// Source line 864
/// Default: true

// Source line 866
/// Whether to fold directories automatically

// Source line 867
/// when directory has only one directory inside.

// Source line 868
///

// Source line 869
/// Default: true

// Source line 871
/// Whether to show folder names with bold text in the project panel.

// Source line 872
///

// Source line 873
/// Default: false

// Source line 875
/// Whether the project panel should open on startup.

// Source line 876
///

// Source line 877
/// Default: true

// Source line 879
/// Scrollbar-related settings

// Source line 881
/// Which files containing diagnostic errors/warnings to mark in the project panel.

// Source line 882
///

// Source line 883
/// Default: all

// Source line 885
/// Settings related to indent guides in the project panel.

// Source line 887
/// Whether to hide the root entry when only one folder is open in the window.

// Source line 888
///

// Source line 889
/// Default: false

// Source line 891
/// Whether to hide the hidden entries in the project panel.

// Source line 892
///

// Source line 893
/// Default: false

// Source line 895
/// Whether to stick parent directories at top of the project panel.

// Source line 896
///

// Source line 897
/// Default: true

// Source line 899
/// Whether to enable drag-and-drop operations in the project panel.

// Source line 900
///

// Source line 901
/// Default: true

// Source line 903
/// Settings for automatically opening files.

// Source line 905
/// How to order sibling entries in the project panel.

// Source line 906
///

// Source line 907
/// Default: directories_first

// Source line 909
/// Whether to sort file and folder names case-sensitively in the project panel.

// Source line 910
/// This works in combination with `sort_mode`. `sort_mode` controls how files and

// Source line 911
/// directories are grouped, while this setting controls how names are compared.

// Source line 912
///

// Source line 913
/// Default: default

// Source line 915
/// Whether to show error and warning count badges next to file names in the project panel.

// Source line 916
///

// Source line 917
/// Default: false

// Source line 919
/// Whether to show a git status indicator next to file names in the project panel.

// Source line 920
///

// Source line 921
/// Default: false

// Source line 925
/// Controls the width of the git diff hunk indicators in the gutter.

// Source line 941
/// Default is 1500ms.

// Source line 944
/// A custom offset in milliseconds for the tooltip show delay.

// Source line 946
/// Disables the tooltip

// Source line 966
/// Comfortable spacing of entries.

// Source line 969
/// The standard spacing of entries.

// Source line 989
/// Show a folder icon.

// Source line 992
/// Show a disclosure chevron.

// Source line 994
/// Show a disclosure chevron followed by a folder icon.

// Source line 1024
/// Show directories first, then files

// Source line 1027
/// Mix directories and files together

// Source line 1029
/// Show files first, then directories

// Source line 1049
/// Case-insensitive natural sort with lowercase preferred in ties.

// Source line 1050
/// Numbers in file names are compared by value (e.g., `file2` before `file10`).

// Source line 1053
/// Uppercase names are grouped before lowercase names, with case-insensitive

// Source line 1054
/// natural sort within each group. Dot-prefixed names sort before both groups.

// Source line 1056
/// Lowercase names are grouped before uppercase names, with case-insensitive

// Source line 1057
/// natural sort within each group. Dot-prefixed names sort before both groups.

// Source line 1059
/// Pure Unicode codepoint comparison. No case folding, no natural number sorting.

// Source line 1060
/// Uppercase ASCII sorts before lowercase. Accented characters sort after ASCII.

// Source line 1062
/// Files are grouped by their last extension (case-insensitive) in ascending order,

// Source line 1063
/// with extensionless files, including dotfiles such as `.gitignore`, first.

// Source line 1064
/// Dotfiles with a further suffix, such as `.config.json`, keep that extension.

// Source line 1065
/// Within a group, names use the default natural sort.

// Source line 1096
/// When to show the scrollbar in the project panel.

// Source line 1097
///

// Source line 1098
/// Default: inherits editor scrollbar settings

// Source line 1100
/// Whether to allow horizontal scrolling in the project panel.

// Source line 1101
/// When false, the view is locked to the leftmost position and

// Source line 1102
/// long file names are clipped.

// Source line 1103
///

// Source line 1104
/// Default: true

// Source line 1116
/// Controls how semantic tokens from language servers are used for syntax highlighting.

// Source line 1134
/// Do not request semantic tokens from language servers.

// Source line 1137
/// Use LSP semantic tokens together with tree-sitter highlighting.

// Source line 1139
/// Use LSP semantic tokens exclusively, replacing tree-sitter highlighting.

// Source line 1144
/// Returns true if semantic tokens should be requested from language servers.

// Source line 1149
/// Returns true if tree-sitter syntax highlighting should be used.

// Source line 1150
/// In `full` mode, tree-sitter is disabled in favor of LSP semantic tokens.

// Source line 1172
/// Do not request folding ranges from language servers; use tree-sitter and indent-based folding.

// Source line 1175
/// Use LSP folding wherever possible, falling back to tree-sitter and indent-based folding when no results were returned by the server.

// Source line 1180
/// Returns true if LSP folding ranges should be requested from language servers.

// Source line 1202
/// Use tree-sitter queries to compute document symbols for outlines and breadcrumbs (default).

// Source line 1206
/// Use the language server's `textDocument/documentSymbol` LSP response for outlines and

// Source line 1207
/// breadcrumbs. When enabled, tree-sitter is not used for document symbols.

// Source line 1213
/// Returns true if LSP document symbols should be used instead of tree-sitter.
