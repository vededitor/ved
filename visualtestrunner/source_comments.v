// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module visualtestrunner

// visual_test_runner.rs:L1:C001
// // Allow blocking process commands in this binary - it's a synchronous test runner

// visual_test_runner.rs:L4:C002
// //! Visual Test Runner

// visual_test_runner.rs:L5:C003
// //!

// visual_test_runner.rs:L6:C004
// //! This binary runs visual regression tests for Zed's UI. It captures screenshots

// visual_test_runner.rs:L7:C005
// //! of real Zed windows and compares them against baseline images.

// visual_test_runner.rs:L8:C006
// //!

// visual_test_runner.rs:L9:C007
// //! **Note: This tool is macOS-only** because it uses `VisualTestAppContext` which

// visual_test_runner.rs:L10:C008
// //! depends on the macOS Metal renderer for accurate screenshot capture.

// visual_test_runner.rs:L11:C009
// //!

// visual_test_runner.rs:L12:C010
// //! ## How It Works

// visual_test_runner.rs:L13:C011
// //!

// visual_test_runner.rs:L14:C012
// //! This tool uses `VisualTestAppContext` which combines:

// visual_test_runner.rs:L15:C013
// //! - Real Metal/compositor rendering for accurate screenshots

// visual_test_runner.rs:L16:C014
// //! - Deterministic task scheduling via TestDispatcher

// visual_test_runner.rs:L17:C015
// //! - Controllable time via `advance_clock` for testing time-based behaviors

// visual_test_runner.rs:L18:C016
// //!

// visual_test_runner.rs:L19:C017
// //! This approach:

// visual_test_runner.rs:L20:C018
// //! - Does NOT require Screen Recording permission

// visual_test_runner.rs:L21:C019
// //! - Does NOT require the window to be visible on screen

// visual_test_runner.rs:L22:C020
// //! - Captures raw GPUI output without system window chrome

// visual_test_runner.rs:L23:C021
// //! - Is fully deterministic - tooltips, animations, etc. work reliably

// visual_test_runner.rs:L24:C022
// //!

// visual_test_runner.rs:L25:C023
// //! ## Usage

// visual_test_runner.rs:L26:C024
// //!

// visual_test_runner.rs:L27:C025
// //! Run the visual tests:

// visual_test_runner.rs:L28:C026
// //!   cargo run -p zed --bin zed-visual-test-runner --features visual-tests

// visual_test_runner.rs:L29:C027
// //!

// visual_test_runner.rs:L30:C028
// //! Update baseline images (when UI intentionally changes):

// visual_test_runner.rs:L31:C029
// //!   UPDATE_BASELINE=1 cargo run -p zed --bin zed-visual-test-runner --features visual-tests

// visual_test_runner.rs:L32:C030
// //!

// visual_test_runner.rs:L33:C031
// //! ## Environment Variables

// visual_test_runner.rs:L34:C032
// //!

// visual_test_runner.rs:L35:C033
// //!   UPDATE_BASELINE - Set to update baseline images instead of comparing

// visual_test_runner.rs:L36:C034
// //!   VISUAL_TEST_OUTPUT_DIR - Directory to save test output (default: target/visual_tests)

// visual_test_runner.rs:L38:C035
// // Stub main for non-macOS platforms

// visual_test_runner.rs:L47:C036
// // Set ZED_STATELESS early to prevent file system access to real config directories

// visual_test_runner.rs:L48:C037
// // This must be done before any code accesses zed_env_vars::ZED_STATELESS

// visual_test_runner.rs:L49:C038
// // SAFETY: We're at the start of main(), before any threads are spawned

// visual_test_runner.rs:L60:C039
// // Create a temporary directory for test files

// visual_test_runner.rs:L61:C040
// // Canonicalize the path to resolve symlinks (on macOS, /var -> /private/var)

// visual_test_runner.rs:L62:C041
// // which prevents "path does not exist" errors during worktree scanning

// visual_test_runner.rs:L63:C042
// // Use keep() to prevent auto-cleanup - background worktree tasks may still be running

// visual_test_runner.rs:L64:C043
// // when tests complete, so we let the OS clean up temp directories on process exit

// visual_test_runner.rs:L73:C044
// // Create test files in the real filesystem

// visual_test_runner.rs:L78:C045
// // Note: We don't delete temp_path here because background worktree tasks may still

// visual_test_runner.rs:L79:C046
// // be running. The directory will be cleaned up when the process exits or by the OS.

// visual_test_runner.rs:L94:C047
// // All macOS-specific imports grouped together

// visual_test_runner.rs:L126:C048
// // All macOS-specific constants grouped together

// visual_test_runner.rs:L131:C049
// /// Baseline images are stored relative to this file

// visual_test_runner.rs:L134:C050
// /// Embedded test image (Zed app icon) for visual tests.

// visual_test_runner.rs:L137:C051
// /// Threshold for image comparison (0.0 to 1.0)

// visual_test_runner.rs:L138:C052
// /// Images must match at least this percentage to pass

// visual_test_runner.rs:L141:C053
// /// Tooltip show delay - must match TOOLTIP_SHOW_DELAY in gpui/src/elements/div.rs

// visual_test_runner.rs:L150:C054
// // Create the visual test context with deterministic task scheduling

// visual_test_runner.rs:L151:C055
// // Use real Assets so that SVG icons render properly

// visual_test_runner.rs:L157:C056
// // Load embedded fonts (IBM Plex Sans, Lilex, etc.) so UI renders with correct fonts

// visual_test_runner.rs:L162:C057
// // Initialize settings store with real default settings (not test settings)

// visual_test_runner.rs:L163:C058
// // Test settings use Courier font, but we want the real Zed fonts for visual tests

// visual_test_runner.rs:L168:C059
// // Create AppState using the test initialization

// visual_test_runner.rs:L171:C060
// // Set the global app state so settings_ui and other subsystems can find it

// visual_test_runner.rs:L176:C061
// // Initialize all Zed subsystems

// visual_test_runner.rs:L228:C062
// // Load default keymaps so tooltips can show keybindings like "f9" for ToggleBreakpoint

// visual_test_runner.rs:L229:C063
// // We load a minimal set of editor keybindings needed for visual tests

// visual_test_runner.rs:L236:C064
// // Disable agent notifications during visual tests to avoid popup windows

// visual_test_runner.rs:L247:C065
// // Run until all initialization tasks complete

// visual_test_runner.rs:L250:C066
// // Open workspace window

// visual_test_runner.rs:L257:C067
// // Create a project for the workspace

// visual_test_runner.rs:L294:C068
// // Add the test project as a worktree

// visual_test_runner.rs:L304:C069
// // Use block_test to wait for the worktree task

// visual_test_runner.rs:L305:C070
// // block_test runs both foreground and background tasks, which is needed because

// visual_test_runner.rs:L306:C071
// // worktree creation spawns foreground tasks via cx.spawn

// visual_test_runner.rs:L307:C072
// // Allow parking since filesystem operations happen outside the test dispatcher

// visual_test_runner.rs:L315:C073
// // Create and add the project panel

// visual_test_runner.rs:L337:C074
// // Open the project panel

// visual_test_runner.rs:L346:C075
// // Open main.rs in the editor

// visual_test_runner.rs:L383:C076
// // Request a window refresh

// visual_test_runner.rs:L391:C077
// // Track test results

// visual_test_runner.rs:L396:C078
// // Run Test 1: Project Panel (with project panel visible)

// visual_test_runner.rs:L418:C079
// // Run Test 2: Workspace with Editor

// visual_test_runner.rs:L421:C080
// // Close project panel for this test

// visual_test_runner.rs:L450:C081
// // Run Test: ThreadItem branch names visual test

// visual_test_runner.rs:L467:C082
// // Run Test 3: Multi-workspace sidebar visual tests

// visual_test_runner.rs:L484:C083
// // Run Test 4: Error wrapping visual tests

// visual_test_runner.rs:L501:C084
// // Run Test 5: Agent Thread View tests

// visual_test_runner.rs:L521:C085
// // Run Test 6: Breakpoint Hover visual tests

// visual_test_runner.rs:L538:C086
// // Run Test 7: Diff Review Button visual tests

// visual_test_runner.rs:L555:C087
// // Run Test 8: ThreadItem icon decorations visual tests

// visual_test_runner.rs:L573:C088
// // Run Test: Sidebar with duplicate project names

// visual_test_runner.rs:L594:C089
// // Run Test 9: Tool Permissions Settings UI visual test

// visual_test_runner.rs:L611:C090
// // Run Test 10: Settings UI sub-page auto-open visual tests

// visual_test_runner.rs:L628:C091
// // Clean up the main workspace's worktree to stop background scanning tasks

// visual_test_runner.rs:L629:C092
// // This prevents "root path could not be canonicalized" errors when main() drops temp_dir

// visual_test_runner.rs:L645:C093
// // Close the main window

// visual_test_runner.rs:L651:C094
// // Run until all cleanup tasks complete

// visual_test_runner.rs:L654:C095
// // Give background tasks time to finish, including scrollbar hide timers (1 second)

// visual_test_runner.rs:L660:C096
// // Print summary

// visual_test_runner.rs:L690:C097
// // Ensure all pending work is done

// visual_test_runner.rs:L693:C098
// // Refresh the window to ensure it's fully rendered

// visual_test_runner.rs:L700:C099
// // Capture the screenshot using direct texture capture

// visual_test_runner.rs:L703:C100
// // Get paths

// visual_test_runner.rs:L709:C101
// // Ensure output directory exists

// visual_test_runner.rs:L712:C102
// // Always save the current screenshot

// visual_test_runner.rs:L717:C103
// // Update the baseline

// visual_test_runner.rs:L726:C104
// // Compare with baseline

// visual_test_runner.rs:L746:C105
// // Save diff image

// visual_test_runner.rs:L761:C106
// // Get the workspace root (where Cargo.toml is)

// visual_test_runner.rs:L808:C107
// // Semi-transparent green for matching pixels

// visual_test_runner.rs:L811:C108
// // Bright red for differing pixels

// visual_test_runner.rs:L839:C109
// // Create src directory

// visual_test_runner.rs:L843:C110
// // Create main.rs

// visual_test_runner.rs:L885:C111
// // Create lib.rs

// visual_test_runner.rs:L907:C112
// // Create utils.rs

// visual_test_runner.rs:L934:C113
// // Create Cargo.toml

// visual_test_runner.rs:L945:C114
// // Create README.md

// visual_test_runner.rs:L977:C115
// // Use the real filesystem instead of FakeFs so we can access actual files on disk

// visual_test_runner.rs:L1008:C116
// /// Runs visual tests for breakpoint hover states in the editor gutter.

// visual_test_runner.rs:L1009:C117
// ///

// visual_test_runner.rs:L1010:C118
// /// This test captures three states:

// visual_test_runner.rs:L1011:C119
// /// 1. Gutter with line numbers, no breakpoint hover (baseline)

// visual_test_runner.rs:L1012:C120
// /// 2. Gutter with breakpoint hover indicator (gray circle)

// visual_test_runner.rs:L1013:C121
// /// 3. Gutter with breakpoint hover AND tooltip

// visual_test_runner.rs:L1020:C122
// // Create a temporary directory with a simple test file

// visual_test_runner.rs:L1027:C123
// // Create a simple file with a few lines

// visual_test_runner.rs:L1038:C124
// // Create a small window - just big enough to show gutter and a few lines

// visual_test_runner.rs:L1045:C125
// // Create project

// visual_test_runner.rs:L1062:C126
// // Open workspace window

// visual_test_runner.rs:L1083:C127
// // Add the project as a worktree

// visual_test_runner.rs:L1100:C128
// // Open the test file

// visual_test_runner.rs:L1125:C129
// // Wait for the editor to fully load

// visual_test_runner.rs:L1131:C130
// // Refresh window

// visual_test_runner.rs:L1138:C131
// // Test 1: Gutter visible with line numbers, no breakpoint hover

// visual_test_runner.rs:L1146:C132
// // Test 2: Breakpoint hover indicator (circle) visible

// visual_test_runner.rs:L1147:C133
// // The gutter is on the left side. We need to position the mouse over the gutter area

// visual_test_runner.rs:L1148:C134
// // for line 1. The breakpoint indicator appears in the leftmost part of the gutter.

// visual_test_runner.rs:L1149:C135
// //

// visual_test_runner.rs:L1150:C136
// // The breakpoint hover requires multiple steps:

// visual_test_runner.rs:L1151:C137
// // 1. Draw to register mouse listeners

// visual_test_runner.rs:L1152:C138
// // 2. Mouse move to trigger gutter_hovered and create GutterHoverButton

// visual_test_runner.rs:L1153:C139
// // 3. Wait 200ms for is_active to become true

// visual_test_runner.rs:L1154:C140
// // 4. Draw again to render the indicator

// visual_test_runner.rs:L1155:C141
// //

// visual_test_runner.rs:L1156:C142
// // The gutter_position should be in the gutter area to trigger the gutter hover button.

// visual_test_runner.rs:L1157:C143
// // The button_position should be directly over the breakpoint icon button for tooltip hover.

// visual_test_runner.rs:L1158:C144
// // Based on debug output: button is at origin=(3.12, 66.5) with size=(14, 16)

// visual_test_runner.rs:L1160:C145
// // Center of the breakpoint button

// visual_test_runner.rs:L1162:C146
// // Step 1: Initial draw to register mouse listeners

// visual_test_runner.rs:L1168:C147
// // Step 2: Simulate mouse move into gutter area

// visual_test_runner.rs:L1176:C148
// // Step 3: Advance clock past 200ms debounce

// visual_test_runner.rs:L1180:C149
// // Step 4: Draw again to pick up the indicator state change

// visual_test_runner.rs:L1186:C150
// // Step 5: Another mouse move to keep hover state active

// visual_test_runner.rs:L1194:C151
// // Step 6: Final draw

// visual_test_runner.rs:L1207:C152
// // Test 3: Breakpoint hover with tooltip visible

// visual_test_runner.rs:L1208:C153
// // The tooltip delay is 500ms (TOOLTIP_SHOW_DELAY constant)

// visual_test_runner.rs:L1209:C154
// // We need to position the mouse directly over the breakpoint button for the tooltip to show.

// visual_test_runner.rs:L1210:C155
// // The button hitbox is approximately at (3.12, 66.5) with size (14, 16).

// visual_test_runner.rs:L1212:C156
// // Move mouse directly over the button to trigger tooltip hover

// visual_test_runner.rs:L1220:C157
// // Draw to register the button's tooltip hover listener

// visual_test_runner.rs:L1226:C158
// // Move mouse over button again to trigger tooltip scheduling

// visual_test_runner.rs:L1234:C159
// // Advance clock past TOOLTIP_SHOW_DELAY (500ms)

// visual_test_runner.rs:L1238:C160
// // Draw to render the tooltip

// visual_test_runner.rs:L1244:C161
// // Refresh window

// visual_test_runner.rs:L1258:C162
// // Clean up: remove worktrees to stop background scanning

// visual_test_runner.rs:L1274:C163
// // Close the window

// visual_test_runner.rs:L1282:C164
// // Give background tasks time to finish

// visual_test_runner.rs:L1288:C165
// // Return combined result

// visual_test_runner.rs:L1297:C166
// /// Runs visual tests for the settings UI sub-page auto-open feature.

// visual_test_runner.rs:L1298:C167
// ///

// visual_test_runner.rs:L1299:C168
// /// This test verifies that when opening settings via OpenSettingsAt with a path

// visual_test_runner.rs:L1300:C169
// /// that maps to a single SubPageLink, the sub-page is automatically opened.

// visual_test_runner.rs:L1301:C170
// ///

// visual_test_runner.rs:L1302:C171
// /// This test captures two states:

// visual_test_runner.rs:L1303:C172
// /// 1. Settings opened with a path that maps to multiple items (no auto-open)

// visual_test_runner.rs:L1304:C173
// /// 2. Settings opened with a path that maps to a single SubPageLink (auto-opens sub-page)

// visual_test_runner.rs:L1311:C174
// // Create a workspace window for dispatching actions

// visual_test_runner.rs:L1355:C175
// // Test 1: Open settings with a path that maps to multiple items (e.g., "agent")

// visual_test_runner.rs:L1356:C176
// // This should NOT auto-open a sub-page since multiple items match

// visual_test_runner.rs:L1371:C177
// // Find the settings window

// visual_test_runner.rs:L1380:C178
// // Refresh and capture screenshot

// visual_test_runner.rs:L1393:C179
// // Close the settings window

// visual_test_runner.rs:L1400:C180
// // Test 2: Open settings with a path that maps to a single SubPageLink

// visual_test_runner.rs:L1401:C181
// // "edit_predictions.providers" maps to the "Configure Providers" SubPageLink

// visual_test_runner.rs:L1402:C182
// // This should auto-open the sub-page

// visual_test_runner.rs:L1417:C183
// // Find the new settings window

// visual_test_runner.rs:L1426:C184
// // Refresh and capture screenshot

// visual_test_runner.rs:L1439:C185
// // Clean up: close the settings window

// visual_test_runner.rs:L1446:C186
// // Clean up: close the workspace window

// visual_test_runner.rs:L1453:C187
// // Give background tasks time to finish

// visual_test_runner.rs:L1459:C188
// // Return combined result

// visual_test_runner.rs:L1468:C189
// /// Runs visual tests for the diff review button in git diff views.

// visual_test_runner.rs:L1469:C190
// ///

// visual_test_runner.rs:L1470:C191
// /// This test captures three states:

// visual_test_runner.rs:L1471:C192
// /// 1. Diff view with feature flag enabled (button visible)

// visual_test_runner.rs:L1472:C193
// /// 2. Diff view with feature flag disabled (no button)

// visual_test_runner.rs:L1473:C194
// /// 3. Regular editor with feature flag enabled (no button - only shows in diff views)

// visual_test_runner.rs:L1480:C195
// // Create a temporary directory with test files and a real git repo

// visual_test_runner.rs:L1487:C196
// // Initialize a real git repository

// visual_test_runner.rs:L1493:C197
// // Configure git user for commits

// visual_test_runner.rs:L1503:C198
// // Create a test file with original content

// visual_test_runner.rs:L1507:C199
// // Commit the original file

// visual_test_runner.rs:L1517:C200
// // Modify the file to create a diff

// visual_test_runner.rs:L1525:C201
// // Create window for the diff view - sized to show just the editor

// visual_test_runner.rs:L1532:C202
// // Create project

// visual_test_runner.rs:L1549:C203
// // Add the test directory as a worktree

// visual_test_runner.rs:L1562:C204
// // Wait for worktree to be fully scanned and git status to be detected

// visual_test_runner.rs:L1568:C205
// // Test 1: Diff view with feature flag enabled

// visual_test_runner.rs:L1569:C206
// // Enable the feature flag

// visual_test_runner.rs:L1594:C207
// // Create and add the ProjectDiff using the public deploy_at method

// visual_test_runner.rs:L1601:C208
// // Wait for diff to render

// visual_test_runner.rs:L1607:C209
// // Refresh window

// visual_test_runner.rs:L1614:C210
// // Capture Test 1: Diff with flag enabled

// visual_test_runner.rs:L1622:C211
// // Test 2: Diff view with feature flag disabled

// visual_test_runner.rs:L1623:C212
// // Disable the feature flag

// visual_test_runner.rs:L1628:C213
// // Refresh window

// visual_test_runner.rs:L1638:C214
// // Capture Test 2: Diff with flag disabled

// visual_test_runner.rs:L1646:C215
// // Test 3: Regular editor with flag enabled (should NOT show button)

// visual_test_runner.rs:L1647:C216
// // Re-enable the feature flag

// visual_test_runner.rs:L1652:C217
// // Create a new window with just a regular editor

// visual_test_runner.rs:L1673:C218
// // Open a regular file (not a diff view)

// visual_test_runner.rs:L1696:C219
// // Wait for file to open

// visual_test_runner.rs:L1702:C220
// // Refresh window

// visual_test_runner.rs:L1709:C221
// // Capture Test 3: Regular editor with flag enabled (no button)

// visual_test_runner.rs:L1717:C222
// // Test 4: Show the diff review overlay on the regular editor

// visual_test_runner.rs:L1720:C223
// // Get the first editor from the workspace

// visual_test_runner.rs:L1730:C224
// // Wait for overlay to render

// visual_test_runner.rs:L1736:C225
// // Refresh window

// visual_test_runner.rs:L1743:C226
// // Capture Test 4: Regular editor with overlay shown

// visual_test_runner.rs:L1751:C227
// // Test 5: Type text into the diff review prompt and submit it

// visual_test_runner.rs:L1752:C228
// // First, get the prompt editor from the overlay and type some text

// visual_test_runner.rs:L1758:C229
// // Get the prompt editor from the overlay and insert text

// visual_test_runner.rs:L1773:C230
// // Wait for text to be inserted

// visual_test_runner.rs:L1779:C231
// // Refresh window

// visual_test_runner.rs:L1786:C232
// // Capture Test 5: Diff review overlay with typed text

// visual_test_runner.rs:L1794:C233
// // Test 6: Submit a comment to store it locally

// visual_test_runner.rs:L1800:C234
// // Submit the comment that was typed in test 5

// visual_test_runner.rs:L1807:C235
// // Wait for comment to be stored

// visual_test_runner.rs:L1813:C236
// // Refresh window

// visual_test_runner.rs:L1820:C237
// // Capture Test 6: Overlay with one stored comment

// visual_test_runner.rs:L1828:C238
// // Test 7: Add more comments to show multiple comments expanded

// visual_test_runner.rs:L1834:C239
// // Add second comment

// visual_test_runner.rs:L1842:C240
// // Add third comment

// visual_test_runner.rs:L1854:C241
// // Wait for comments to be stored

// visual_test_runner.rs:L1860:C242
// // Refresh window

// visual_test_runner.rs:L1867:C243
// // Capture Test 7: Overlay with multiple comments expanded

// visual_test_runner.rs:L1875:C244
// // Test 8: Collapse the comments section

// visual_test_runner.rs:L1881:C245
// // Toggle collapse using the public method

// visual_test_runner.rs:L1888:C246
// // Wait for UI to update

// visual_test_runner.rs:L1894:C247
// // Refresh window

// visual_test_runner.rs:L1901:C248
// // Capture Test 8: Comments collapsed

// visual_test_runner.rs:L1909:C249
// // Clean up: remove worktrees to stop background scanning

// visual_test_runner.rs:L1925:C250
// // Close windows

// visual_test_runner.rs:L1937:C251
// // Give background tasks time to finish

// visual_test_runner.rs:L1943:C252
// // Return combined result

// visual_test_runner.rs:L1955:C253
// // Combine results: if any test updated a baseline, return BaselineUpdated;

// visual_test_runner.rs:L1956:C254
// // otherwise return Passed. The exhaustive match ensures the compiler

// visual_test_runner.rs:L1957:C255
// // verifies we handle all TestResult variants.

// visual_test_runner.rs:L1967:C256
// /// A stub AgentServer for visual testing that returns a pre-programmed connection.

// visual_test_runner.rs:L2014:C257
// // Create a temporary directory with the test image

// visual_test_runner.rs:L2015:C258
// // Canonicalize to resolve symlinks (on macOS, /var -> /private/var)

// visual_test_runner.rs:L2016:C259
// // Use keep() to prevent auto-cleanup - we'll clean up manually after stopping background tasks

// visual_test_runner.rs:L2025:C260
// // Create a project with the test image

// visual_test_runner.rs:L2042:C261
// // Add the test directory as a worktree

// visual_test_runner.rs:L2058:C262
// // Create the necessary entities for the ReadFileTool

// visual_test_runner.rs:L2061:C263
// // Create the ReadFileTool

// visual_test_runner.rs:L2064:C264
// // Create a test event stream to capture tool output

// visual_test_runner.rs:L2067:C265
// // Run the real ReadFileTool to get the actual image content

// visual_test_runner.rs:L2090:C266
// // Collect the events from the tool execution

// visual_test_runner.rs:L2118:C267
// // Create stub connection with the real tool output

// visual_test_runner.rs:L2131:C268
// // Create a window sized for the agent panel

// visual_test_runner.rs:L2158:C269
// // Load the AgentPanel

// visual_test_runner.rs:L2183:C270
// // Inject the stub server and open the stub thread

// visual_test_runner.rs:L2192:C271
// // Get the thread view and send a message

// visual_test_runner.rs:L2206:C272
// // Send the message to trigger the image response

// visual_test_runner.rs:L2218:C273
// // Get the tool call ID for expanding later

// visual_test_runner.rs:L2237:C274
// // Capture the COLLAPSED state

// visual_test_runner.rs:L2245:C275
// // Now expand the tool call so the image is visible

// visual_test_runner.rs:L2258:C276
// // Capture the EXPANDED state

// visual_test_runner.rs:L2266:C277
// // Remove the worktree from the project to stop background scanning tasks

// visual_test_runner.rs:L2267:C278
// // This prevents "root path could not be canonicalized" errors when we clean up

// visual_test_runner.rs:L2283:C279
// // Close the window

// visual_test_runner.rs:L2284:C280
// // Note: This may cause benign "editor::scroll window not found" errors from scrollbar

// visual_test_runner.rs:L2285:C281
// // auto-hide timers that were scheduled before the window was closed. These errors

// visual_test_runner.rs:L2286:C282
// // don't affect test results.

// visual_test_runner.rs:L2292:C283
// // Run until all cleanup tasks complete

// visual_test_runner.rs:L2295:C284
// // Give background tasks time to finish, including scrollbar hide timers (1 second)

// visual_test_runner.rs:L2301:C285
// // Note: We don't delete temp_path here because background worktree tasks may still

// visual_test_runner.rs:L2302:C286
// // be running. The directory will be cleaned up when the process exits.

// visual_test_runner.rs:L2312:C287
// /// Visual test for the Tool Permissions Settings UI page

// visual_test_runner.rs:L2313:C288
// ///

// visual_test_runner.rs:L2314:C289
// /// Takes a screenshot showing the tool config page with matched patterns and verdict.

// visual_test_runner.rs:L2326:C290
// // Set up tool permissions with "hi" as both always_deny and always_allow for terminal

// visual_test_runner.rs:L2347:C291
// // Create a minimal workspace to dispatch the settings action from

// visual_test_runner.rs:L2391:C292
// // Dispatch the OpenSettingsAt action to open settings at the tool_permissions path

// visual_test_runner.rs:L2406:C293
// // Give the settings window time to open and render

// visual_test_runner.rs:L2412:C294
// // Find the settings window - it should be the newest window (last in the list)

// visual_test_runner.rs:L2420:C295
// // Navigate to the tool permissions sub-page using the public API

// visual_test_runner.rs:L2433:C296
// // Give the sub-page time to render

// visual_test_runner.rs:L2439:C297
// // Now navigate into a specific tool (Terminal) to show the tool config page

// visual_test_runner.rs:L2456:C298
// // Give the tool config page time to render

// visual_test_runner.rs:L2462:C299
// // Refresh and redraw so the "Test Your Rules" input is present

// visual_test_runner.rs:L2475:C300
// // Focus the first tab stop in the window (the "Test Your Rules" editor

// visual_test_runner.rs:L2476:C301
// // has tab_index(0) and tab_stop(true)) and type "hi" into it.

// visual_test_runner.rs:L2485:C302
// // Let the UI update with the matched patterns

// visual_test_runner.rs:L2491:C303
// // Refresh and redraw

// visual_test_runner.rs:L2504:C304
// // Save screenshot: Tool config page with "hi" typed and matched patterns visible

// visual_test_runner.rs:L2516:C305
// // Clean up - close the settings window

// visual_test_runner.rs:L2522:C306
// // Close the workspace window

// visual_test_runner.rs:L2530:C307
// // Give background tasks time to finish

// visual_test_runner.rs:L2536:C308
// // Return success - we're just capturing screenshots, not comparing baselines

// visual_test_runner.rs:L2546:C309
// // Create temporary directories to act as worktrees for active workspaces

// visual_test_runner.rs:L2556:C310
// // Create both projects upfront so we can build both workspaces during

// visual_test_runner.rs:L2557:C311
// // window creation, before the MultiWorkspace entity exists.

// visual_test_runner.rs:L2558:C312
// // This avoids a re-entrant read panic that occurs when Workspace::new

// visual_test_runner.rs:L2559:C313
// // tries to access the window root (MultiWorkspace) while it's being updated.

// visual_test_runner.rs:L2598:C314
// // Open a MultiWorkspace window with both workspaces created at construction time

// visual_test_runner.rs:L2627:C315
// // Add worktree to workspace 1 (index 0) so it shows as "private-test-remote"

// visual_test_runner.rs:L2646:C316
// // Add worktree to workspace 2 (index 1) so it shows as "zed"

// visual_test_runner.rs:L2665:C317
// // Switch to workspace 1 so it's highlighted as active (index 0)

// visual_test_runner.rs:L2675:C318
// // Create the sidebar outside the MultiWorkspace update to avoid a

// visual_test_runner.rs:L2676:C319
// // re-entrant read panic (Sidebar::new reads the MultiWorkspace).

// visual_test_runner.rs:L2692:C320
// // Save test threads to the ThreadStore for each workspace

// visual_test_runner.rs:L2770:C321
// // Open the sidebar

// visual_test_runner.rs:L2777:C322
// // Let rendering settle

// visual_test_runner.rs:L2783:C323
// // Refresh the window

// visual_test_runner.rs:L2790:C324
// // Capture: sidebar open with active workspaces and recent projects

// visual_test_runner.rs:L2798:C325
// // Clean up worktrees

// visual_test_runner.rs:L2816:C326
// // Close the window

// visual_test_runner.rs:L3331:C327
// /// Helper to create a project, add a worktree at the given path, and return the project.

// visual_test_runner.rs:L3419:C328
// // Create the sidebar outside the MultiWorkspace update to avoid a

// visual_test_runner.rs:L3420:C329
// // re-entrant read panic (Sidebar::new reads the MultiWorkspace).

// visual_test_runner.rs:L3438:C330
// // Open the sidebar

// visual_test_runner.rs:L3445:C331
// // Let rendering settle

// visual_test_runner.rs:L3451:C332
// // Refresh the window

// visual_test_runner.rs:L3504:C333
// // Create directory structure where every leaf directory is named "zed" but

// visual_test_runner.rs:L3505:C334
// // lives at a distinct path. This lets us test that the sidebar correctly

// visual_test_runner.rs:L3506:C335
// // disambiguates projects whose names would otherwise collide.

// visual_test_runner.rs:L3507:C336
// //

// visual_test_runner.rs:L3508:C337
// //   code/zed/       — project1 (single worktree)

// visual_test_runner.rs:L3509:C338
// //   code/foo/zed/   — project2 (single worktree)

// visual_test_runner.rs:L3510:C339
// //   code/bar/zed/   — project3, first worktree

// visual_test_runner.rs:L3511:C340
// //   code/baz/zed/   — project3, second worktree

// visual_test_runner.rs:L3512:C341
// //

// visual_test_runner.rs:L3513:C342
// // No two projects share a worktree path, so ProjectGroupBuilder will

// visual_test_runner.rs:L3514:C343
// // place each in its own group.

// visual_test_runner.rs:L3530:C344
// // Two single-worktree projects whose leaf name is "zed"

// visual_test_runner.rs:L3553:C345
// // Three projects, third has two worktrees (all leaf names "zed")

// visual_test_runner.rs:L3554:C346
// //

// visual_test_runner.rs:L3555:C347
// // project1: code/zed

// visual_test_runner.rs:L3556:C348
// // project2: code/foo/zed

// visual_test_runner.rs:L3557:C349
// // project3: code/bar/zed + code/baz/zed

// visual_test_runner.rs:L3558:C350
// //

// visual_test_runner.rs:L3559:C351
// // Each project has a unique set of worktree paths, so they form

// visual_test_runner.rs:L3560:C352
// // separate groups. The sidebar must disambiguate all three.
