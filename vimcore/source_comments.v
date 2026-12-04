// SPDX-License-Identifier: GPL-3.0-or-later
module vimcore

// Original production comment ledger; ownership adaptations are beside the V logic.

// Rust source line 1
// Vim support for Zed.

// Rust source line 70
// Number is used to manage vim's count. Pushing a digit

// Rust source line 71
// multiplies the current value by 10 and adds the digit.

// Rust source line 102
// Selects the next object.

// Rust source line 110
// Selects the previous object.

// Rust source line 165
// Switches to normal mode.

// Rust source line 167
// Switches to insert mode.

// Rust source line 169
// Switches to replace mode.

// Rust source line 171
// Switches to visual mode.

// Rust source line 173
// Switches to visual line mode.

// Rust source line 175
// Switches to visual block mode.

// Rust source line 177
// Switches to Helix-style normal mode.

// Rust source line 179
// Clears any pending operators.

// Rust source line 181
// Clears the exchange register.

// Rust source line 183
// Inserts a tab character.

// Rust source line 185
// Inserts a newline.

// Rust source line 187
// Maximizes the current pane.

// Rust source line 189
// Resets all pane sizes to default.

// Rust source line 191
// Resizes the pane to the right.

// Rust source line 193
// Resizes the pane to the left.

// Rust source line 195
// Resizes the pane upward.

// Rust source line 197
// Resizes the pane downward.

// Rust source line 199
// Starts a change operation.

// Rust source line 201
// Starts a delete operation.

// Rust source line 203
// Exchanges text regions.

// Rust source line 205
// Starts a yank operation.

// Rust source line 207
// Starts a replace operation.

// Rust source line 209
// Deletes surrounding characters.

// Rust source line 211
// Sets a mark at the current position.

// Rust source line 213
// Toggles the marks view.

// Rust source line 215
// Starts a forced motion.

// Rust source line 217
// Starts an indent operation.

// Rust source line 219
// Starts an outdent operation.

// Rust source line 221
// Starts an auto-indent operation.

// Rust source line 223
// Starts a rewrap operation.

// Rust source line 225
// Starts a shell command operation.

// Rust source line 227
// Converts to lowercase.

// Rust source line 229
// Converts to uppercase.

// Rust source line 231
// Toggles case.

// Rust source line 233
// Applies ROT13 encoding.

// Rust source line 235
// Applies ROT47 encoding.

// Rust source line 237
// Toggles the registers view.

// Rust source line 239
// Selects a register.

// Rust source line 241
// Starts recording to a register.

// Rust source line 243
// Replays a register.

// Rust source line 245
// Replaces with register contents.

// Rust source line 247
// Toggles comments.

// Rust source line 249
// Toggles block comments.

// Rust source line 251
// Selects (count) next menu item

// Rust source line 253
// Selects (count) previous menu item

// Rust source line 255
// Clears count or toggles project panel focus

// Rust source line 257
// Starts a match operation.

// Rust source line 259
// Adds surrounding characters in Helix mode.

// Rust source line 261
// Replaces surrounding characters in Helix mode.

// Rust source line 263
// Deletes surrounding characters in Helix mode.

// Rust source line 268
// in the workspace namespace so it's not filtered out when vim is disabled.

// Rust source line 272
// Toggles Vim mode on or off.

// Rust source line 274
// Toggles Helix mode on or off.

// Rust source line 279
// Initializes the `vim` crate.

// Rust source line 450
// <count>gt goes to tab <count> (1-based).

// Rust source line 457
// If no count is provided, go to the next tab.

// Rust source line 470
// gT with count goes back that many tabs with wraparound (not the same as gt!).

// Rust source line 484
// No count provided, go to the previous tab.

// Rust source line 510
// The state pertaining to Vim mode.

// Rust source line 540
// Captured by `helix_append` so that escape can restore the pre-append

// Rust source line 541
// selections when nothing was inserted, matching Helix.

// Rust source line 547
// Hack: Vim intercepts events dispatched to a window and updates the view in response.

// Rust source line 548
// This means it needs a VisualContext. The easiest way to satisfy that constraint is

// Rust source line 549
// to make Vim a "View" that is just never actually rendered.

// Rust source line 562
// The namespace for Vim actions.

// Rust source line 573
// Otherwise, we panic with a note that we should never get there due to the

// Rust source line 574
// possible values of VimSettings::get_global(cx).default_mode being either Mode::Normal or Mode::Insert.

// Rust source line 938
// In non-insertion modes, predictions will be hidden and instead a jump will be

// Rust source line 939
// displayed (and performed by `accept_edit_prediction`). This switches to

// Rust source line 940
// insert mode so that the prediction is displayed after the jump.

// Rust source line 1035
// Register an action on the editor.

// Rust source line 1067
// `focused_pane` falls back to the center pane when a dock panel

// Rust source line 1068
// without its own pane (e.g. the Agent panel) has focus. Guard

// Rust source line 1069
// against that so vim search/match commands don't steal focus.

// Rust source line 1081
// Called whenever an keystroke is typed so vim can observe all actions

// Rust source line 1082
// and keystrokes accordingly.

// Rust source line 1091
// Don't switch to insert mode if the action is temporary_normal.

// Rust source line 1100
// Keystroke is handled by the vim system, so continue forward

// Rust source line 1129
// Jump overlays use ASCII labels even on non-ASCII keyboard layouts.

// Rust source line 1193
// Since these operations can only be entered with pre-operators,

// Rust source line 1194
// we need to clear the previous operators when pushing,

// Rust source line 1195
// so that the current stack is the most correct

// Rust source line 1250
// Sync editor settings like clip mode

// Rust source line 1270
// Multi-key bindings in Insert mode temporarily insert their pending keys

// Rust source line 1271
// and remove them only after the action runs. Refresh the selection anchors

// Rust source line 1272
// afterward so they re-attach to the remaining text.

// Rust source line 1289
// Adjust selections

// Rust source line 1304
// we cheat with visual block mode and use multiple cursors.

// Rust source line 1305
// the cost of this cheat is we need to convert back to a single

// Rust source line 1306
// cursor whenever vim would.

// Rust source line 1404
// Vim jump labels are transient navigation, so keep the

// Rust source line 1405
// user's normal cursor shape while waiting for the label.

// Rust source line 1408
// Navigation operators -> Block cursor

// Rust source line 1417
// All other operators -> Underline cursor

// Rust source line 1442
// Helix jump labels are commands that need to reach Vim before an active IME.

// Rust source line 1516
// Helix `[`/`]` take a curated, keymap-dispatched selector key

// Rust source line 1517
// rather than a motion over a range, so they keep `operator_id`

// Rust source line 1518
// set (so `vim_operator == helix_next/previous` context must

// Rust source line 1519
// resolve) but must not use the `operator` mode, as that adds

// Rust source line 1520
// `VimControl` and the `vim_mode == operator` context, whose `g

// Rust source line 1521
// ...` bindings would make a single-key follow-up like `g` a

// Rust source line 1522
// multi-key prefix and leave `] g` waiting for more input.

// Rust source line 1523
// Setting the mode to `waiting` carries none of those

// Rust source line 1524
// conflicting bindings and still provides bindings for

// Rust source line 1525
// `escape`/`ctrl-c` to `ClearOperators`.

// Rust source line 1542
// `vim_mode` is replaced by "operator"/"waiting" while an operator is

// Rust source line 1543
// pending, so expose helix-ness separately to allow Helix-specific

// Rust source line 1544
// bindings in those states (e.g. text objects after `mi`/`ma`).

// Rust source line 1553
// If editor gains focus while search bar is still open (not dismissed),

// Rust source line 1554
// the user has explicitly navigated away - clear prior_selections so we

// Rust source line 1555
// don't restore to the old position if they later dismiss the search.

// Rust source line 1585
// When following someone, don't switch vim mode.

// Rust source line 1667
// When doing an action that modifies the buffer, we start recording so that `.`

// Rust source line 1668
// will replay the action.

// Rust source line 1723
// When finishing an action that modifies the buffer, stop recording.

// Rust source line 1724
// as you usually call this within a keystroke handler we also ensure that

// Rust source line 1725
// the current action is recorded.

// Rust source line 1734
// Stops recording actions immediately rather than waiting until after the

// Rust source line 1735
// next action to stop recording.

// Rust source line 1736
//

// Rust source line 1737
// This doesn't include the current action.

// Rust source line 1752
// Explicitly record one action (equivalents to start_recording and stop_recording)

// Rust source line 1780
// update the keymap so that 0 works

// Rust source line 1899
// Vim users expect jump labels to behave like motions, leaving

// Rust source line 1900
// normal mode at the label instead of selecting the word.

// Rust source line 1927
// Jumping forward: extend head to end of target word

// Rust source line 1930
// Jumping backward: extend backward while keeping current extent

// Rust source line 1931
// Use current end as tail to preserve the selection

// Rust source line 2355
// Cursor shape configuration for insert mode.

// Rust source line 2358
// Inherit cursor shape from the editor's base cursor_shape setting.

// Rust source line 2359
// This allows users to set their preferred editor cursor and have

// Rust source line 2360
// it automatically apply to vim insert mode.

// Rust source line 2362
// Use an explicit cursor shape for insert mode.

// Rust source line 2366
// The settings for cursor shape.

// Rust source line 2369
// Cursor shape for the normal mode.

// Rust source line 2370
//

// Rust source line 2371
// Default: block

// Rust source line 2373
// Cursor shape for the replace mode.

// Rust source line 2374
//

// Rust source line 2375
// Default: underline

// Rust source line 2377
// Cursor shape for the visual mode.

// Rust source line 2378
//

// Rust source line 2379
// Default: block

// Rust source line 2381
// Cursor shape for the insert mode.

// Rust source line 2382
//

// Rust source line 2383
// Default: Inherit (follows editor.cursor_shape)
