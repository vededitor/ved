// SPDX-License-Identifier: GPL-3.0-or-later
module zedterminal

// Complete indexed source-comment ledger. Executable V adaptations are in the mapped files.
// [terminal.rs:78]
// /// Process-wide flag set by headless hosts (e.g. the eval CLI) that have no

// [terminal.rs:79]
// /// controlling TTY. In such sandboxes PTY allocation and acquiring a

// [terminal.rs:80]
// /// controlling terminal fail with `ENOTTY`, so when this is set terminals run

// [terminal.rs:81]
// /// their command as a plain subprocess with piped output instead of through a

// [terminal.rs:82]
// /// PTY. The normal editor leaves it unset to preserve the interactive PTY

// [terminal.rs:83]
// /// experience.

// [terminal.rs:488]
// // TODO: Un-pub

// [terminal.rs:613]
// /// Clears the terminal screen.

// [terminal.rs:615]
// /// Copies selected text to the clipboard.

// [terminal.rs:617]
// /// Pastes from the clipboard.

// [terminal.rs:619]
// /// Pastes the text from the clipboard.

// [terminal.rs:621]
// /// Shows the character palette for special characters.

// [terminal.rs:623]
// /// Scrolls up by one line.

// [terminal.rs:625]
// /// Scrolls down by one line.

// [terminal.rs:627]
// /// Scrolls up by one page.

// [terminal.rs:629]
// /// Scrolls down by one page.

// [terminal.rs:631]
// /// Scrolls to the top of the terminal buffer.

// [terminal.rs:633]
// /// Scrolls to the bottom of the terminal buffer.

// [terminal.rs:635]
// /// Toggles vi mode in the terminal.

// [terminal.rs:637]
// /// Selects all text in the terminal.

// [terminal.rs:647]
// /// Inserts Zed-specific environment variables for terminal sessions.

// [terminal.rs:648]
// /// Used by both local terminals and remote terminals (via SSH).

// [terminal.rs:660]
// ///Upward flowing events, for changing the title and such

// [terminal.rs:677]
// /// File system path, absolute or relative, existing or not.

// [terminal.rs:678]
// /// Might have line and column number(s) attached as `file.rs:1:23`

// [terminal.rs:680]
// /// Current working directory of the terminal

// [terminal.rs:684]
// /// A string inside terminal, potentially useful as a URI that can be opened.

// [terminal.rs:687]
// /// HTTP, git, etc. string determined by the `URL_REGEX` regex.

// [terminal.rs:689]
// /// File system path, absolute or relative, existing or not.

// [terminal.rs:690]
// /// Might have line and column number(s) attached as `file.rs:1:23`

// [terminal.rs:698]
// // FocusNextMatch,

// [terminal.rs:705]
// // Whether keep selection when copy

// [terminal.rs:707]
// // Vi mode events

// [terminal.rs:775]
// // Tolerance to prevent f32 precision from losing a row:

// [terminal.rs:776]
// // `N * line_height / line_height` can be N-epsilon, which floor()

// [terminal.rs:777]
// // would round down, pushing the first line into invisible scrollback.

// [terminal.rs:883]
// // https://github.com/alacritty/alacritty/blob/cb3a79dbf6472740daca8440d5166c1d4af5029e/extra/man/alacritty.5.scd?plain=1#L207-L213

// [terminal.rs:897]
// // Split the marker across the command so its echo can't satisfy the

// [terminal.rs:898]
// // handshake; only the command's output contains the contiguous marker.

// [terminal.rs:925]
// /// Configures whether a terminal runs an interactive shell or a tracked task.

// [terminal.rs:926]
// ///

// [terminal.rs:927]
// /// Task modes must be created with [`TerminalMode::task`] so their completion

// [terminal.rs:928]
// /// sender and receiver remain paired.

// [terminal.rs:947]
// /// Creates a terminal for an interactive shell.

// [terminal.rs:952]
// /// Creates an interactive terminal that reports when its shell exits.

// [terminal.rs:957]
// /// Creates a running task terminal with an internally paired completion channel.

// [terminal.rs:1106]
// // Headless hosts (e.g. the eval CLI) have no controlling TTY, so PTY

// [terminal.rs:1107]
// // allocation / acquiring a controlling terminal fails with `ENOTTY`.

// [terminal.rs:1108]
// // When set, run the command as a plain subprocess instead.

// [terminal.rs:1129]
// // Remove SHLVL so the spawned shell initializes it to 1, matching

// [terminal.rs:1130]
// // the behavior of standalone terminal emulators like iTerm2/Kitty/Alacritty.

// [terminal.rs:1133]
// // If the parent environment doesn't have a locale set

// [terminal.rs:1134]
// // (As is the case when launched from a .app on MacOS),

// [terminal.rs:1135]
// // and the Project doesn't have a locale set, then

// [terminal.rs:1136]
// // set a fallback for our child environment to use.

// [terminal.rs:1197]
// // Note: when remoting, this shell_kind will scrutinize `ssh` or

// [terminal.rs:1198]
// // `wsl.exe` as a shell and fall back to posix or powershell based on

// [terminal.rs:1199]
// // the compilation target. This is fine right now due to the restricted

// [terminal.rs:1200]
// // way we use the return value, but would become incorrect if we

// [terminal.rs:1201]
// // supported remoting into windows.

// [terminal.rs:1205]
// // Tasks like `cargo build --all` may produce a lot of output, ergo allow maximum scrolling.

// [terminal.rs:1206]
// // After the task finishes, we do not allow appending to that terminal, so small tasks output should not

// [terminal.rs:1207]
// // cause excessive memory usage over time.

// [terminal.rs:1216]
// //Spawn a task so the Alacritty EventLoop (or the subprocess reader) can communicate with us

// [terminal.rs:1217]
// //TODO: Remove with a bounded sender which can be dispatched on &self

// [terminal.rs:1219]
// //Set up the terminal...

// [terminal.rs:1228]
// // When `no_pty` is set (headless hosts), run the task as a plain

// [terminal.rs:1229]
// // subprocess and pump its piped output into the same emulator the

// [terminal.rs:1230]
// // PTY path would feed.

// [terminal.rs:1271]
// // We pass in the foreground thread's signal mask to the child process via pty_options,

// [terminal.rs:1272]
// // so terminal construction can run on a background thread without breaking Ctrl-C and other signals

// [terminal.rs:1273]
// // otherwise the terminal would inherit the background executor's signal mask which blocks

// [terminal.rs:1274]
// // some terminal signals

// [terminal.rs:1281]
// //Setup the pty...

// [terminal.rs:1297]
// //And connect them together

// [terminal.rs:1322]
// //Should never get this high.

// [terminal.rs:1387]
// // Simulate enter key press

// [terminal.rs:1388]
// // NOTE(PowerShell): using `\r\n` will put PowerShell in a continuation mode (infamous >> character)

// [terminal.rs:1389]
// // and generally mess up the rendering.

// [terminal.rs:1392]
// // In order to clear the screen at this point, we have two options:

// [terminal.rs:1393]
// // 1. We can send a shell-specific command such as "clear" or "cls"

// [terminal.rs:1394]
// // 2. We can "echo" a marker message that we will then catch when handling a Wakeup event

// [terminal.rs:1395]
// //    and clear the screen using `terminal.clear()` method

// [terminal.rs:1396]
// // We cannot issue a `terminal.clear()` command at this point as alacritty is evented

// [terminal.rs:1397]
// // and while we have sent the activation script to the pty, it will be executed asynchronously.

// [terminal.rs:1398]
// // Therefore, we somehow need to wait for the activation script to finish executing before we

// [terminal.rs:1399]
// // can proceed with clearing the screen.

// [terminal.rs:1401]
// // Simulate enter key press

// [terminal.rs:1414]
// //Event loop

// [terminal.rs:1418]
// //Process the first event immediately for lowered latency

// [terminal.rs:1500]
// /// Separates retained PTY process metadata from resources needed only while

// [terminal.rs:1501]
// /// the terminal is live.

// [terminal.rs:1517]
// /// Set for non-PTY terminals (see [`HeadlessTerminal`]); owns the spawned

// [terminal.rs:1518]
// /// subprocess and the task pumping its output into the grid.

// [terminal.rs:1527]
// /// This is only used for mouse mode cell change detection

// [terminal.rs:1529]
// /// Window-relative position of the most recent left mouse-down. Used to

// [terminal.rs:1530]
// /// apply a drag threshold before starting a selection (see #58970).

// [terminal.rs:1571]
// /// Line offset in the retained scrollback buffer.

// [terminal.rs:1587]
// /// Runtime state for a task-backed terminal.

// [terminal.rs:1591]
// /// Kept private so it can only be paired by [`TerminalMode::task`] with the

// [terminal.rs:1592]
// /// sender that reports this task's completion.

// [terminal.rs:1597]
// /// A status of the current terminal tab's task.

// [terminal.rs:1600]
// /// The task had been started, but got cancelled or somehow otherwise it did not

// [terminal.rs:1601]
// /// report its exit code before the terminal event loop was shut down.

// [terminal.rs:1603]
// /// The task is started and running currently.

// [terminal.rs:1605]
// /// After the start, the task stopped running and reported its error code back.

// [terminal.rs:1626]
// /// Minimum pointer movement before a left click begins a selection. This keeps

// [terminal.rs:1627]
// /// a click that jitters by a pixel or two (such as the window-focusing click)

// [terminal.rs:1628]
// /// from starting a selection and, with `copy_on_select` enabled, clobbering the

// [terminal.rs:1629]
// /// clipboard. Mirrors the drag threshold used by gpui's `div` element.

// [terminal.rs:1646]
// // ignore default shell program title change as windows always sends those events

// [terminal.rs:1647]
// // and it would end up showing the shell executable path in breadcrumbs

// [terminal.rs:1671]
// // The terminal only supports pasting strings, not images.

// [terminal.rs:1691]
// //NOOP, Handled in render

// [terminal.rs:1702]
// // It's important that the color request is processed here to retain relative order

// [terminal.rs:1703]
// // with other PTY writes. Otherwise applications might witness out-of-order

// [terminal.rs:1704]
// // responses to requests. For example: An application sending `OSC 11 ; ? ST`

// [terminal.rs:1705]
// // (color request) followed by `CSI c` (request device attributes) would receive

// [terminal.rs:1706]
// // the response to `CSI c` first.

// [terminal.rs:1707]
// // Instead of locking, we could store the colors in `self.last_content`. But then

// [terminal.rs:1708]
// // we might respond with out of date value if a "set color" sequence is immediately

// [terminal.rs:1709]
// // followed by a color request sequence.

// [terminal.rs:1754]
// // If there are matches we need to emit a wake up event to

// [terminal.rs:1755]
// // invalidate the matches and recalculate their locations

// [terminal.rs:1756]
// // in the new terminal layout

// [terminal.rs:1874]
// // history_size must be read here since process_hyperlink cannot lock term

// [terminal.rs:1875]
// // (sync() already holds the lock when dispatching events)

// [terminal.rs:1981]
// /// Normalizes line endings so text captured outside a PTY starts each line at column zero.

// [terminal.rs:1982]
// ///

// [terminal.rs:1983]
// /// Safe for chunked streams: a CRLF split across calls gains a second CR, which has no effect.

// [terminal.rs:1996]
// /// Replaces all display-only output while retaining the terminal entity and its dimensions.

// [terminal.rs:2018]
// // The new emulator already has the latest requested size; older resizes can truncate it.

// [terminal.rs:2061]
// //To test:

// [terminal.rs:2062]
// //- Activate match on terminal (scrolling and selection)

// [terminal.rs:2063]
// //- Editor search snapping behavior

// [terminal.rs:2159]
// ///Resize the terminal and the PTY.

// [terminal.rs:2166]
// // Avoid spamming PTY resizes on pixel-level size changes (e.g. while dragging edges),

// [terminal.rs:2167]
// // since those can generate excessive SIGWINCH/reflows and cause visible flicker.

// [terminal.rs:2183]
// /// Write the Input payload to the PTY, if applicable.

// [terminal.rs:2184]
// /// (This is a no-op for display-only terminals.)

// [terminal.rs:2211]
// /// Sends a shell-level marker command and returns a task that completes when

// [terminal.rs:2212]
// /// the marker appears in terminal output. Already complete for non-PTY

// [terminal.rs:2213]
// /// terminals or those whose child has exited.

// [terminal.rs:2214]
// ///

// [terminal.rs:2215]
// /// Call at most once per terminal: a second handshake drops the previous

// [terminal.rs:2216]
// /// `Sender`, which would write the init command twice.

// [terminal.rs:2273]
// /// Write a programmatically-generated command to the PTY as if it had been

// [terminal.rs:2274]
// /// typed, without marking the terminal as having received user keyboard

// [terminal.rs:2275]
// /// input.

// [terminal.rs:2289]
// // Ends the handshake even if the marker was never seen (timeout

// [terminal.rs:2290]
// // fallback), so detection stops scanning on every wakeup.

// [terminal.rs:2453]
// // Keep default terminal behavior

// [terminal.rs:2476]
// ///Paste text into the terminal

// [terminal.rs:2490]
// //Note that the ordering of events matters for event processing

// [terminal.rs:2500]
// // Because refresh_hovered_word() may result

// [terminal.rs:2501]
// // in new events, but will not trigger a repaint

// [terminal.rs:2565]
// // A ctrl/cmd press on a link suppressed its button-press report in

// [terminal.rs:2566]
// // `mouse_down`. Since the app never saw the press, we must swallow

// [terminal.rs:2567]
// // the whole gesture rather than forward later motion/release

// [terminal.rs:2568]
// // reports, which would be a press-less (malformed) sequence.

// [terminal.rs:2569]
// // `mouse_up` resolves it: release on the same link opens it,

// [terminal.rs:2570]
// // otherwise the gesture is dropped.

// [terminal.rs:2591]
// // A drag that did not start on a link belongs to the app, so

// [terminal.rs:2592]
// // releasing over a link will not open it.

// [terminal.rs:2627]
// // Throttle hyperlink searches to avoid excessive processing

// [terminal.rs:2632]
// // Only search if mouse moved significantly or enough time passed

// [terminal.rs:2697]
// // Ignore tiny pointer movements so that a click that jitters by a

// [terminal.rs:2698]
// // pixel or two (e.g. the window-focusing click) does not begin a

// [terminal.rs:2699]
// // selection. Mirrors the drag threshold used by gpui's `div`.

// [terminal.rs:2708]
// // Alacritty has the same ordering, of first updating the selection

// [terminal.rs:2709]
// // then scrolling 15ms later

// [terminal.rs:2713]
// // Doesn't make sense to scroll the alt screen

// [terminal.rs:2782]
// //This is a release

// [terminal.rs:2791]
// // Shift+click extends the existing selection to this point.

// [terminal.rs:2795]
// // With no selection yet, Shift is the escape hatch for

// [terminal.rs:2796]
// // selecting text while an app has mouse tracking enabled,

// [terminal.rs:2797]
// // so anchor a selection here for the drag to extend.

// [terminal.rs:2876]
// //Hyperlinks

// [terminal.rs:2899]
// ///Scroll the terminal

// [terminal.rs:2947]
// /* Reset scroll state on started */

// [terminal.rs:2952]
// /* Calculate the appropriate scroll lines */

// [terminal.rs:2960]
// // Whenever we hit the edges, reset our stored scroll to 0

// [terminal.rs:2961]
// // so we can respond to changes in direction quickly

// [terminal.rs:2966]
// // Cancellation does not commit a scroll, same as a plain end.

// [terminal.rs:2981]
// // We can't yet reliably detect the working directory of a shell on the

// [terminal.rs:2982]
// // SSH host. Until we can do that, it doesn't make sense to display

// [terminal.rs:2983]
// // the working directory on the client and persist that.

// [terminal.rs:2990]
// /// Normalizes the command name of the foreground process, if one is known.

// [terminal.rs:3002]
// /// Returns the working directory of the process that's connected to the PTY.

// [terminal.rs:3003]
// /// That means it returns the working directory of the local shell or program

// [terminal.rs:3004]
// /// that's running inside the terminal.

// [terminal.rs:3005]
// ///

// [terminal.rs:3006]
// /// This does *not* return the working directory of the shell that runs on the

// [terminal.rs:3007]
// /// remote host, in case Zed is connected to a remote host.

// [terminal.rs:3048]
// // Once the scrollback cap is reached, evictions move retained lines without changing

// [terminal.rs:3049]
// // `history_size`, so stored row offsets no longer identify their original lines.

// [terminal.rs:3128]
// // First kill the foreground process group (the command running in the shell)

// [terminal.rs:3130]
// // Then kill the shell itself so that the terminal exits properly

// [terminal.rs:3131]
// // and wait_for_completed_task can complete

// [terminal.rs:3135]
// // Non-PTY task terminals own their subprocess directly.

// [terminal.rs:3144]
// /// Returns whether this terminal still owns its live PTY sender.

// [terminal.rs:3155]
// /// Releases live PTY resources, including the parse buffer used by

// [terminal.rs:3156]
// /// [`Terminal::write_output`], while retaining process metadata and buffered

// [terminal.rs:3157]
// /// output.

// [terminal.rs:3158]
// ///

// [terminal.rs:3159]
// /// Calling this method after the resources have already been released is a no-op.

// [terminal.rs:3170]
// // The terminal is retained past the command, so drop the parse buffer's

// [terminal.rs:3171]
// // reservation; `write_output` builds a new one if it is called again.

// [terminal.rs:3231]
// // For interactive shells (no task), we need to differentiate:

// [terminal.rs:3232]
// // 1. User-initiated exits (typed "exit", Ctrl+D, etc.) - always close,

// [terminal.rs:3233]
// //    even if the shell exits with a non-zero code (e.g. after `false`).

// [terminal.rs:3234]
// // 2. Shell spawn failures (bad $SHELL) - don't close, so the user sees

// [terminal.rs:3235]
// //    the error. Spawn failures never receive keyboard input.

// [terminal.rs:3270]
// // SAFETY: the invocation happens on non `TaskStatus::Running` tasks, once,

// [terminal.rs:3271]
// // after either `AlacTermEvent::Exit` or `AlacTermEvent::ChildExit` events that are spawned

// [terminal.rs:3272]
// // when Zed task finishes and no more output is made.

// [terminal.rs:3273]
// // After the task summary is output once, no more text is appended to the terminal.

// [terminal.rs:3355]
// /// Converts bare LFs into CRLFs so output captured from a pipe (rather than a

// [terminal.rs:3356]
// /// PTY) wraps correctly in Alacritty. A PTY's line discipline performs this

// [terminal.rs:3357]
// /// `ONLCR` translation for us; piped output (e.g. `ls` run outside a PTY) only

// [terminal.rs:3358]
// /// emits `\n`, which moves Alacritty's cursor down without returning it to

// [terminal.rs:3359]
// /// column zero and makes the rendered output look misaligned. Alacritty has no

// [terminal.rs:3360]
// /// setting for this, so we insert a `\r` before each `\n` that lacks one.

// [terminal.rs:3373]
// /// Owns a non-PTY task subprocess and the background task pumping its output

// [terminal.rs:3374]
// /// into the terminal emulator. Used by headless hosts (e.g. the eval CLI) where

// [terminal.rs:3375]
// /// PTY allocation fails with `ENOTTY`. Dropping this kills the child.

// [terminal.rs:3389]
// /// Spawns `program`/`args` as a plain subprocess with piped stdout/stderr and

// [terminal.rs:3390]
// /// drives its output into `term`, mirroring what the Alacritty event loop does

// [terminal.rs:3391]
// /// for a PTY but without one. Used when [`HeadlessTerminal`] is enabled.

// [terminal.rs:3421]
// // stdout and stderr are pumped concurrently, each through its own

// [terminal.rs:3422]
// // parser; the shared term mutex serializes grid mutation.

// [terminal.rs:3461]
// // Both pipes are closed, so the child has exited or is about to.

// [terminal.rs:3462]
// // Poll for its status without holding the lock across an await.

// [terminal.rs:3584]
// /// Converts an 8 bit ANSI color to its GPUI equivalent.

// [terminal.rs:3585]
// /// Accepts `usize` for compatibility with the `alacritty::Colors` interface,

// [terminal.rs:3586]
// /// Other than that use case, should only be called with values in the `[0,255]` range

// [terminal.rs:3591]
// // 0-15 are the same as the named colors above

// [terminal.rs:3608]
// // 16-231 are a 6x6x6 RGB color cube, mapped to 0-255 using steps defined by XTerm.

// [terminal.rs:3609]
// // See: https://github.com/xterm-x11/xterm-snapshots/blob/master/256colres.pl

// [terminal.rs:3618]
// // 232-255 are a 24-step grayscale ramp from (8, 8, 8) to (238, 238, 238).

// [terminal.rs:3620]
// // Align index to 0..24

// [terminal.rs:3624]
// // For compatibility with the alacritty::Colors interface

// [terminal.rs:3625]
// // See: https://github.com/alacritty/alacritty/blob/master/alacritty_terminal/src/term/color.rs

// [terminal.rs:3638]
// // 'Dim Background', non-standard color

// [terminal.rs:3644]
// /// Generates the RGB channels in [0, 5] for a given index into the 6x6x6 ANSI color cube.

// [terminal.rs:3645]
// ///

// [terminal.rs:3646]
// /// See: [8 bit ANSI color](https://en.wikipedia.org/wiki/ANSI_escape_code#8-bit).

// [terminal.rs:3647]
// ///

// [terminal.rs:3648]
// /// Wikipedia gives a formula for calculating the index for a given color:

// [terminal.rs:3649]
// ///

// [terminal.rs:3650]
// /// ```text

// [terminal.rs:3651]
// /// index = 16 + 36 × r + 6 × g + b (0 ≤ r, g, b ≤ 5)

// [terminal.rs:3652]
// /// ```

// [terminal.rs:3653]
// ///

// [terminal.rs:3654]
// /// This function does the reverse, calculating the `r`, `g`, and `b` components from a given index.
