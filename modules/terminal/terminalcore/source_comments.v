// SPDX-License-Identifier: GPL-3.0-or-later
module terminalcore

// terminal.rs:L78:C001
// /// Process-wide flag set by headless hosts (e.g. the eval CLI) that have no

// terminal.rs:L79:C002
// /// controlling TTY. In such sandboxes PTY allocation and acquiring a

// terminal.rs:L80:C003
// /// controlling terminal fail with `ENOTTY`, so when this is set terminals run

// terminal.rs:L81:C004
// /// their command as a plain subprocess with piped output instead of through a

// terminal.rs:L82:C005
// /// PTY. The normal editor leaves it unset to preserve the interactive PTY

// terminal.rs:L83:C006
// /// experience.

// terminal.rs:L488:C007
// // TODO: Un-pub

// terminal.rs:L613:C008
// /// Clears the terminal screen.

// terminal.rs:L615:C009
// /// Copies selected text to the clipboard.

// terminal.rs:L617:C010
// /// Pastes from the clipboard.

// terminal.rs:L619:C011
// /// Pastes the text from the clipboard.

// terminal.rs:L621:C012
// /// Shows the character palette for special characters.

// terminal.rs:L623:C013
// /// Scrolls up by one line.

// terminal.rs:L625:C014
// /// Scrolls down by one line.

// terminal.rs:L627:C015
// /// Scrolls up by one page.

// terminal.rs:L629:C016
// /// Scrolls down by one page.

// terminal.rs:L631:C017
// /// Scrolls to the top of the terminal buffer.

// terminal.rs:L633:C018
// /// Scrolls to the bottom of the terminal buffer.

// terminal.rs:L635:C019
// /// Toggles vi mode in the terminal.

// terminal.rs:L637:C020
// /// Selects all text in the terminal.

// terminal.rs:L647:C021
// /// Inserts Zed-specific environment variables for terminal sessions.

// terminal.rs:L648:C022
// /// Used by both local terminals and remote terminals (via SSH).

// terminal.rs:L660:C023
// ///Upward flowing events, for changing the title and such

// terminal.rs:L677:C024
// /// File system path, absolute or relative, existing or not.

// terminal.rs:L678:C025
// /// Might have line and column number(s) attached as `file.rs:1:23`

// terminal.rs:L680:C026
// /// Current working directory of the terminal

// terminal.rs:L684:C027
// /// A string inside terminal, potentially useful as a URI that can be opened.

// terminal.rs:L687:C028
// /// HTTP, git, etc. string determined by the `URL_REGEX` regex.

// terminal.rs:L689:C029
// /// File system path, absolute or relative, existing or not.

// terminal.rs:L690:C030
// /// Might have line and column number(s) attached as `file.rs:1:23`

// terminal.rs:L698:C031
// // FocusNextMatch,

// terminal.rs:L705:C032
// // Whether keep selection when copy

// terminal.rs:L707:C033
// // Vi mode events

// terminal.rs:L775:C034
// // Tolerance to prevent f32 precision from losing a row:

// terminal.rs:L776:C035
// // `N * line_height / line_height` can be N-epsilon, which floor()

// terminal.rs:L777:C036
// // would round down, pushing the first line into invisible scrollback.

// terminal.rs:L883:C037
// // https://github.com/alacritty/alacritty/blob/cb3a79dbf6472740daca8440d5166c1d4af5029e/extra/man/alacritty.5.scd?plain=1#L207-L213

// terminal.rs:L897:C038
// // Split the marker across the command so its echo can't satisfy the

// terminal.rs:L898:C039
// // handshake; only the command's output contains the contiguous marker.

// terminal.rs:L925:C040
// /// Configures whether a terminal runs an interactive shell or a tracked task.

// terminal.rs:L926:C041
// ///

// terminal.rs:L927:C042
// /// Task modes must be created with [`TerminalMode::task`] so their completion

// terminal.rs:L928:C043
// /// sender and receiver remain paired.

// terminal.rs:L947:C044
// /// Creates a terminal for an interactive shell.

// terminal.rs:L952:C045
// /// Creates an interactive terminal that reports when its shell exits.

// terminal.rs:L957:C046
// /// Creates a running task terminal with an internally paired completion channel.

// terminal.rs:L1106:C047
// // Headless hosts (e.g. the eval CLI) have no controlling TTY, so PTY

// terminal.rs:L1107:C048
// // allocation / acquiring a controlling terminal fails with `ENOTTY`.

// terminal.rs:L1108:C049
// // When set, run the command as a plain subprocess instead.

// terminal.rs:L1129:C050
// // Remove SHLVL so the spawned shell initializes it to 1, matching

// terminal.rs:L1130:C051
// // the behavior of standalone terminal emulators like iTerm2/Kitty/Alacritty.

// terminal.rs:L1133:C052
// // If the parent environment doesn't have a locale set

// terminal.rs:L1134:C053
// // (As is the case when launched from a .app on MacOS),

// terminal.rs:L1135:C054
// // and the Project doesn't have a locale set, then

// terminal.rs:L1136:C055
// // set a fallback for our child environment to use.

// terminal.rs:L1197:C056
// // Note: when remoting, this shell_kind will scrutinize `ssh` or

// terminal.rs:L1198:C057
// // `wsl.exe` as a shell and fall back to posix or powershell based on

// terminal.rs:L1199:C058
// // the compilation target. This is fine right now due to the restricted

// terminal.rs:L1200:C059
// // way we use the return value, but would become incorrect if we

// terminal.rs:L1201:C060
// // supported remoting into windows.

// terminal.rs:L1205:C061
// // Tasks like `cargo build --all` may produce a lot of output, ergo allow maximum scrolling.

// terminal.rs:L1206:C062
// // After the task finishes, we do not allow appending to that terminal, so small tasks output should not

// terminal.rs:L1207:C063
// // cause excessive memory usage over time.

// terminal.rs:L1216:C064
// //Spawn a task so the Alacritty EventLoop (or the subprocess reader) can communicate with us

// terminal.rs:L1217:C065
// //TODO: Remove with a bounded sender which can be dispatched on &self

// terminal.rs:L1219:C066
// //Set up the terminal...

// terminal.rs:L1228:C067
// // When `no_pty` is set (headless hosts), run the task as a plain

// terminal.rs:L1229:C068
// // subprocess and pump its piped output into the same emulator the

// terminal.rs:L1230:C069
// // PTY path would feed.

// terminal.rs:L1271:C070
// // We pass in the foreground thread's signal mask to the child process via pty_options,

// terminal.rs:L1272:C071
// // so terminal construction can run on a background thread without breaking Ctrl-C and other signals

// terminal.rs:L1273:C072
// // otherwise the terminal would inherit the background executor's signal mask which blocks

// terminal.rs:L1274:C073
// // some terminal signals

// terminal.rs:L1281:C074
// //Setup the pty...

// terminal.rs:L1297:C075
// //And connect them together

// terminal.rs:L1322:C076
// //Should never get this high.

// terminal.rs:L1387:C077
// // Simulate enter key press

// terminal.rs:L1388:C078
// // NOTE(PowerShell): using `\r\n` will put PowerShell in a continuation mode (infamous >> character)

// terminal.rs:L1389:C079
// // and generally mess up the rendering.

// terminal.rs:L1392:C080
// // In order to clear the screen at this point, we have two options:

// terminal.rs:L1393:C081
// // 1. We can send a shell-specific command such as "clear" or "cls"

// terminal.rs:L1394:C082
// // 2. We can "echo" a marker message that we will then catch when handling a Wakeup event

// terminal.rs:L1395:C083
// //    and clear the screen using `terminal.clear()` method

// terminal.rs:L1396:C084
// // We cannot issue a `terminal.clear()` command at this point as alacritty is evented

// terminal.rs:L1397:C085
// // and while we have sent the activation script to the pty, it will be executed asynchronously.

// terminal.rs:L1398:C086
// // Therefore, we somehow need to wait for the activation script to finish executing before we

// terminal.rs:L1399:C087
// // can proceed with clearing the screen.

// terminal.rs:L1401:C088
// // Simulate enter key press

// terminal.rs:L1414:C089
// //Event loop

// terminal.rs:L1418:C090
// //Process the first event immediately for lowered latency

// terminal.rs:L1500:C091
// /// Separates retained PTY process metadata from resources needed only while

// terminal.rs:L1501:C092
// /// the terminal is live.

// terminal.rs:L1517:C093
// /// Set for non-PTY terminals (see [`HeadlessTerminal`]); owns the spawned

// terminal.rs:L1518:C094
// /// subprocess and the task pumping its output into the grid.

// terminal.rs:L1527:C095
// /// This is only used for mouse mode cell change detection

// terminal.rs:L1529:C096
// /// Window-relative position of the most recent left mouse-down. Used to

// terminal.rs:L1530:C097
// /// apply a drag threshold before starting a selection (see #58970).

// terminal.rs:L1571:C098
// /// Line offset in the retained scrollback buffer.

// terminal.rs:L1587:C099
// /// Runtime state for a task-backed terminal.

// terminal.rs:L1591:C100
// /// Kept private so it can only be paired by [`TerminalMode::task`] with the

// terminal.rs:L1592:C101
// /// sender that reports this task's completion.

// terminal.rs:L1597:C102
// /// A status of the current terminal tab's task.

// terminal.rs:L1600:C103
// /// The task had been started, but got cancelled or somehow otherwise it did not

// terminal.rs:L1601:C104
// /// report its exit code before the terminal event loop was shut down.

// terminal.rs:L1603:C105
// /// The task is started and running currently.

// terminal.rs:L1605:C106
// /// After the start, the task stopped running and reported its error code back.

// terminal.rs:L1626:C107
// /// Minimum pointer movement before a left click begins a selection. This keeps

// terminal.rs:L1627:C108
// /// a click that jitters by a pixel or two (such as the window-focusing click)

// terminal.rs:L1628:C109
// /// from starting a selection and, with `copy_on_select` enabled, clobbering the

// terminal.rs:L1629:C110
// /// clipboard. Mirrors the drag threshold used by gpui's `div` element.

// terminal.rs:L1646:C111
// // ignore default shell program title change as windows always sends those events

// terminal.rs:L1647:C112
// // and it would end up showing the shell executable path in breadcrumbs

// terminal.rs:L1671:C113
// // The terminal only supports pasting strings, not images.

// terminal.rs:L1691:C114
// //NOOP, Handled in render

// terminal.rs:L1702:C115
// // It's important that the color request is processed here to retain relative order

// terminal.rs:L1703:C116
// // with other PTY writes. Otherwise applications might witness out-of-order

// terminal.rs:L1704:C117
// // responses to requests. For example: An application sending `OSC 11 ; ? ST`

// terminal.rs:L1705:C118
// // (color request) followed by `CSI c` (request device attributes) would receive

// terminal.rs:L1706:C119
// // the response to `CSI c` first.

// terminal.rs:L1707:C120
// // Instead of locking, we could store the colors in `self.last_content`. But then

// terminal.rs:L1708:C121
// // we might respond with out of date value if a "set color" sequence is immediately

// terminal.rs:L1709:C122
// // followed by a color request sequence.

// terminal.rs:L1754:C123
// // If there are matches we need to emit a wake up event to

// terminal.rs:L1755:C124
// // invalidate the matches and recalculate their locations

// terminal.rs:L1756:C125
// // in the new terminal layout

// terminal.rs:L1874:C126
// // history_size must be read here since process_hyperlink cannot lock term

// terminal.rs:L1875:C127
// // (sync() already holds the lock when dispatching events)

// terminal.rs:L1981:C128
// /// Normalizes line endings so text captured outside a PTY starts each line at column zero.

// terminal.rs:L1982:C129
// ///

// terminal.rs:L1983:C130
// /// Safe for chunked streams: a CRLF split across calls gains a second CR, which has no effect.

// terminal.rs:L1996:C131
// /// Replaces all display-only output while retaining the terminal entity and its dimensions.

// terminal.rs:L2018:C132
// // The new emulator already has the latest requested size; older resizes can truncate it.

// terminal.rs:L2061:C133
// //To test:

// terminal.rs:L2062:C134
// //- Activate match on terminal (scrolling and selection)

// terminal.rs:L2063:C135
// //- Editor search snapping behavior

// terminal.rs:L2159:C136
// ///Resize the terminal and the PTY.

// terminal.rs:L2166:C137
// // Avoid spamming PTY resizes on pixel-level size changes (e.g. while dragging edges),

// terminal.rs:L2167:C138
// // since those can generate excessive SIGWINCH/reflows and cause visible flicker.

// terminal.rs:L2183:C139
// /// Write the Input payload to the PTY, if applicable.

// terminal.rs:L2184:C140
// /// (This is a no-op for display-only terminals.)

// terminal.rs:L2211:C141
// /// Sends a shell-level marker command and returns a task that completes when

// terminal.rs:L2212:C142
// /// the marker appears in terminal output. Already complete for non-PTY

// terminal.rs:L2213:C143
// /// terminals or those whose child has exited.

// terminal.rs:L2214:C144
// ///

// terminal.rs:L2215:C145
// /// Call at most once per terminal: a second handshake drops the previous

// terminal.rs:L2216:C146
// /// `Sender`, which would write the init command twice.

// terminal.rs:L2273:C147
// /// Write a programmatically-generated command to the PTY as if it had been

// terminal.rs:L2274:C148
// /// typed, without marking the terminal as having received user keyboard

// terminal.rs:L2275:C149
// /// input.

// terminal.rs:L2289:C150
// // Ends the handshake even if the marker was never seen (timeout

// terminal.rs:L2290:C151
// // fallback), so detection stops scanning on every wakeup.

// terminal.rs:L2453:C152
// // Keep default terminal behavior

// terminal.rs:L2476:C153
// ///Paste text into the terminal

// terminal.rs:L2490:C154
// //Note that the ordering of events matters for event processing

// terminal.rs:L2500:C155
// // Because refresh_hovered_word() may result

// terminal.rs:L2501:C156
// // in new events, but will not trigger a repaint

// terminal.rs:L2565:C157
// // A ctrl/cmd press on a link suppressed its button-press report in

// terminal.rs:L2566:C158
// // `mouse_down`. Since the app never saw the press, we must swallow

// terminal.rs:L2567:C159
// // the whole gesture rather than forward later motion/release

// terminal.rs:L2568:C160
// // reports, which would be a press-less (malformed) sequence.

// terminal.rs:L2569:C161
// // `mouse_up` resolves it: release on the same link opens it,

// terminal.rs:L2570:C162
// // otherwise the gesture is dropped.

// terminal.rs:L2591:C163
// // A drag that did not start on a link belongs to the app, so

// terminal.rs:L2592:C164
// // releasing over a link will not open it.

// terminal.rs:L2627:C165
// // Throttle hyperlink searches to avoid excessive processing

// terminal.rs:L2632:C166
// // Only search if mouse moved significantly or enough time passed

// terminal.rs:L2697:C167
// // Ignore tiny pointer movements so that a click that jitters by a

// terminal.rs:L2698:C168
// // pixel or two (e.g. the window-focusing click) does not begin a

// terminal.rs:L2699:C169
// // selection. Mirrors the drag threshold used by gpui's `div`.

// terminal.rs:L2708:C170
// // Alacritty has the same ordering, of first updating the selection

// terminal.rs:L2709:C171
// // then scrolling 15ms later

// terminal.rs:L2713:C172
// // Doesn't make sense to scroll the alt screen

// terminal.rs:L2782:C173
// //This is a release

// terminal.rs:L2791:C174
// // Shift+click extends the existing selection to this point.

// terminal.rs:L2795:C175
// // With no selection yet, Shift is the escape hatch for

// terminal.rs:L2796:C176
// // selecting text while an app has mouse tracking enabled,

// terminal.rs:L2797:C177
// // so anchor a selection here for the drag to extend.

// terminal.rs:L2876:C178
// //Hyperlinks

// terminal.rs:L2899:C179
// ///Scroll the terminal

// terminal.rs:L2947:C180
// /* Reset scroll state on started */

// terminal.rs:L2952:C181
// /* Calculate the appropriate scroll lines */

// terminal.rs:L2960:C182
// // Whenever we hit the edges, reset our stored scroll to 0

// terminal.rs:L2961:C183
// // so we can respond to changes in direction quickly

// terminal.rs:L2966:C184
// // Cancellation does not commit a scroll, same as a plain end.

// terminal.rs:L2981:C185
// // We can't yet reliably detect the working directory of a shell on the

// terminal.rs:L2982:C186
// // SSH host. Until we can do that, it doesn't make sense to display

// terminal.rs:L2983:C187
// // the working directory on the client and persist that.

// terminal.rs:L2990:C188
// /// Normalizes the command name of the foreground process, if one is known.

// terminal.rs:L3002:C189
// /// Returns the working directory of the process that's connected to the PTY.

// terminal.rs:L3003:C190
// /// That means it returns the working directory of the local shell or program

// terminal.rs:L3004:C191
// /// that's running inside the terminal.

// terminal.rs:L3005:C192
// ///

// terminal.rs:L3006:C193
// /// This does *not* return the working directory of the shell that runs on the

// terminal.rs:L3007:C194
// /// remote host, in case Zed is connected to a remote host.

// terminal.rs:L3048:C195
// // Once the scrollback cap is reached, evictions move retained lines without changing

// terminal.rs:L3049:C196
// // `history_size`, so stored row offsets no longer identify their original lines.

// terminal.rs:L3128:C197
// // First kill the foreground process group (the command running in the shell)

// terminal.rs:L3130:C198
// // Then kill the shell itself so that the terminal exits properly

// terminal.rs:L3131:C199
// // and wait_for_completed_task can complete

// terminal.rs:L3135:C200
// // Non-PTY task terminals own their subprocess directly.

// terminal.rs:L3144:C201
// /// Returns whether this terminal still owns its live PTY sender.

// terminal.rs:L3155:C202
// /// Releases live PTY resources, including the parse buffer used by

// terminal.rs:L3156:C203
// /// [`Terminal::write_output`], while retaining process metadata and buffered

// terminal.rs:L3157:C204
// /// output.

// terminal.rs:L3158:C205
// ///

// terminal.rs:L3159:C206
// /// Calling this method after the resources have already been released is a no-op.

// terminal.rs:L3170:C207
// // The terminal is retained past the command, so drop the parse buffer's

// terminal.rs:L3171:C208
// // reservation; `write_output` builds a new one if it is called again.

// terminal.rs:L3231:C209
// // For interactive shells (no task), we need to differentiate:

// terminal.rs:L3232:C210
// // 1. User-initiated exits (typed "exit", Ctrl+D, etc.) - always close,

// terminal.rs:L3233:C211
// //    even if the shell exits with a non-zero code (e.g. after `false`).

// terminal.rs:L3234:C212
// // 2. Shell spawn failures (bad $SHELL) - don't close, so the user sees

// terminal.rs:L3235:C213
// //    the error. Spawn failures never receive keyboard input.

// terminal.rs:L3270:C214
// // SAFETY: the invocation happens on non `TaskStatus::Running` tasks, once,

// terminal.rs:L3271:C215
// // after either `AlacTermEvent::Exit` or `AlacTermEvent::ChildExit` events that are spawned

// terminal.rs:L3272:C216
// // when Zed task finishes and no more output is made.

// terminal.rs:L3273:C217
// // After the task summary is output once, no more text is appended to the terminal.

// terminal.rs:L3355:C218
// /// Converts bare LFs into CRLFs so output captured from a pipe (rather than a

// terminal.rs:L3356:C219
// /// PTY) wraps correctly in Alacritty. A PTY's line discipline performs this

// terminal.rs:L3357:C220
// /// `ONLCR` translation for us; piped output (e.g. `ls` run outside a PTY) only

// terminal.rs:L3358:C221
// /// emits `\n`, which moves Alacritty's cursor down without returning it to

// terminal.rs:L3359:C222
// /// column zero and makes the rendered output look misaligned. Alacritty has no

// terminal.rs:L3360:C223
// /// setting for this, so we insert a `\r` before each `\n` that lacks one.

// terminal.rs:L3373:C224
// /// Owns a non-PTY task subprocess and the background task pumping its output

// terminal.rs:L3374:C225
// /// into the terminal emulator. Used by headless hosts (e.g. the eval CLI) where

// terminal.rs:L3375:C226
// /// PTY allocation fails with `ENOTTY`. Dropping this kills the child.

// terminal.rs:L3389:C227
// /// Spawns `program`/`args` as a plain subprocess with piped stdout/stderr and

// terminal.rs:L3390:C228
// /// drives its output into `term`, mirroring what the Alacritty event loop does

// terminal.rs:L3391:C229
// /// for a PTY but without one. Used when [`HeadlessTerminal`] is enabled.

// terminal.rs:L3421:C230
// // stdout and stderr are pumped concurrently, each through its own

// terminal.rs:L3422:C231
// // parser; the shared term mutex serializes grid mutation.

// terminal.rs:L3461:C232
// // Both pipes are closed, so the child has exited or is about to.

// terminal.rs:L3462:C233
// // Poll for its status without holding the lock across an await.

// terminal.rs:L3584:C234
// /// Converts an 8 bit ANSI color to its GPUI equivalent.

// terminal.rs:L3585:C235
// /// Accepts `usize` for compatibility with the `alacritty::Colors` interface,

// terminal.rs:L3586:C236
// /// Other than that use case, should only be called with values in the `[0,255]` range

// terminal.rs:L3591:C237
// // 0-15 are the same as the named colors above

// terminal.rs:L3608:C238
// // 16-231 are a 6x6x6 RGB color cube, mapped to 0-255 using steps defined by XTerm.

// terminal.rs:L3609:C239
// // See: https://github.com/xterm-x11/xterm-snapshots/blob/master/256colres.pl

// terminal.rs:L3618:C240
// // 232-255 are a 24-step grayscale ramp from (8, 8, 8) to (238, 238, 238).

// terminal.rs:L3620:C241
// // Align index to 0..24

// terminal.rs:L3624:C242
// // For compatibility with the alacritty::Colors interface

// terminal.rs:L3625:C243
// // See: https://github.com/alacritty/alacritty/blob/master/alacritty_terminal/src/term/color.rs

// terminal.rs:L3638:C244
// // 'Dim Background', non-standard color

// terminal.rs:L3644:C245
// /// Generates the RGB channels in [0, 5] for a given index into the 6x6x6 ANSI color cube.

// terminal.rs:L3645:C246
// ///

// terminal.rs:L3646:C247
// /// See: [8 bit ANSI color](https://en.wikipedia.org/wiki/ANSI_escape_code#8-bit).

// terminal.rs:L3647:C248
// ///

// terminal.rs:L3648:C249
// /// Wikipedia gives a formula for calculating the index for a given color:

// terminal.rs:L3649:C250
// ///

// terminal.rs:L3650:C251
// /// ```text

// terminal.rs:L3651:C252
// /// index = 16 + 36 × r + 6 × g + b (0 ≤ r, g, b ≤ 5)

// terminal.rs:L3652:C253
// /// ```

// terminal.rs:L3653:C254
// ///

// terminal.rs:L3654:C255
// /// This function does the reverse, calculating the `r`, `g`, and `b` components from a given index.
