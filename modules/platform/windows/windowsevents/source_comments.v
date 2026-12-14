module windowsevents

// Original logic, platform rationale and safety comments from the pinned Rust source.

// Rust source line 35:
// /// Coordinates window draws on the UI thread. Owned by the platform and

// Rust source line 36:
// /// shared with every window (like `WindowsPlatformState::cursor_visible`),

// Rust source line 37:
// /// because the coordination is inherently cross-window: while window A is

// Rust source line 38:
// /// drawing, a re-entrant paint request for window B must be deferred.

// Rust source line 40:
// /// Whether some window is currently inside `draw_window`. Win32 can

// Rust source line 41:
// /// re-enter the window procedure while a draw is in progress (e.g.

// Rust source line 42:
// /// cross-thread `SendMessage` dispatch during message pumping, or modal

// Rust source line 43:
// /// message loops entered by COM calls), and drawing re-entrantly would

// Rust source line 44:
// /// nest GPUI draws. Nested draws are wasted work whose output is

// Rust source line 45:
// /// immediately redrawn, so we defer them instead.

// Rust source line 57:
// // This only covers the `draw_window` span (which extends past the GPUI

// Rust source line 58:
// // draw, through presentation and IME updates). Requests that arrive

// Rust source line 59:
// // re-entrantly during GPUI-initiated draws (e.g. key dispatch or

// Rust source line 60:
// // opening a window draws synchronously) are deferred by GPUI's

// Rust source line 61:
// // `on_request_frame` callback itself, which no-ops in that case.

// Rust source line 90:
// // `DefWindowProc` answers `MA_NOACTIVATE` for a left click on `HTCAPTION`.

// Rust source line 91:
// // The activation is only triggered when `DefWindowProc` handles the following `WM_NCLBUTTONDOWN`.

// Rust source line 92:
// // The GPUI event is dispatched in between, so a click handler runs while `active_window` is still

// Rust source line 93:
// // whichever window was active before the click. If that handler consumes the

// Rust source line 94:
// // press, `DefWindowProc` never sees it, so the window is never activated at all.

// Rust source line 95:
// // So, let's eagerly activate the window.

// Rust source line 115:
// // Treat double click as a second single click, since we track the double clicks ourselves.

// Rust source line 116:
// // If you don't interact with any elements, this will fall through to the windows default

// Rust source line 117:
// // behavior of toggling whether the window is maximized.

// Rust source line 190:
// // center of the window may have moved to another monitor

// Rust source line 192:
// // minimize the window can trigger this event too, in this case,

// Rust source line 193:
// // monitor is invalid, we do nothing.

// Rust source line 195:
// // we will get the same monitor if we only have one

// Rust source line 224:
// // Minimizing and restoring both arrive as `WM_SIZE`; the deferred report

// Rust source line 225:
// // reads `IsIconic` at delivery, so one call covers both directions.

// Rust source line 228:
// // Don't resize the renderer when the window is minimized, but record that it was minimized so

// Rust source line 229:
// // that on restore the swap chain can be recreated via `update_drawable_size_even_if_unchanged`.

// Rust source line 329:
// // Re-enable parent window if this was a modal dialog

// Rust source line 374:
// // Suppress synthetic WM_MOUSEMOVE events that Windows fires when a window

// Rust source line 375:
// // repaints under the cursor (e.g. command palette opening). These are not

// Rust source line 376:
// // real mouse movements and should not move the editor cursor or clobber

// Rust source line 377:
// // selections. A real move always has a different position OR a button held.

// Rust source line 399:
// // The next window's `WM_SETCURSOR` picks its own cursor, so we just clear

// Rust source line 400:
// // the flag for tight `is_cursor_visible()` semantics.

// Rust source line 422:
// // Always return 0 to indicate that the message was handled, so we could properly handle `ModifiersChanged` event.

// Rust source line 426:
// // It's a known bug that you can't trigger `ctrl-shift-0`. See:

// Rust source line 427:
// // https://superuser.com/questions/1455762/ctrl-shift-number-key-combination-has-stopped-working-for-a-few-numbers

// Rust source line 652:
// // logical to physical

// Rust source line 710:
// // The IME context is per-thread, so without this check a change in this

// Rust source line 711:
// // window's text input state could commit an IME composition happening in another window.

// Rust source line 734:
// // Japanese IME may send this message with lparam = 0, which indicates that

// Rust source line 735:
// // there is no composition string.

// Rust source line 772:
// // currently, we don't care other stuff

// Rust source line 819:
// // When the window is activated (gains focus), reset the modifier tracking state.

// Rust source line 820:
// // This fixes the issue where Alt-Tab away and back leaves stale modifier state

// Rust source line 821:
// // (especially the Alt key) because Windows doesn't always send key-up events to

// Rust source line 822:
// // windows that have lost focus.

// Rust source line 859:
// // The borrow above must be dropped before calling `.into()`, because

// Rust source line 860:
// // it calls `UiaReturnRawElementProvider` which may send a nested

// Rust source line 861:
// // `WM_GETOBJECT` back into this window procedure.

// Rust source line 893:
// // Get the monitor and its work area at the new DPI

// Rust source line 902:
// // Update the window size to match the new monitor work area

// Rust source line 903:
// // This will trigger WM_SIZE which will handle the size change

// Rust source line 918:
// // SetWindowPos may not send WM_SIZE for maximized windows in some cases,

// Rust source line 919:
// // so we manually update the size to ensure proper rendering

// Rust source line 924:
// // For non-maximized windows, use the suggested RECT from the system

// Rust source line 928:
// // this will emit `WM_SIZE` and `WM_MOVE` right here

// Rust source line 929:
// // even before this function returns

// Rust source line 930:
// // the new size is handled in `WM_SIZE`

// Rust source line 960:
// // Windows can deliver `WM_DISPLAYCHANGE` and `WM_MOVE` while GPUI is

// Rust source line 961:
// // updating a window (e.g. a clipboard read during a draw pumps sent

// Rust source line 962:
// // messages), so report the change after that update completes.

// Rust source line 1004:
// // If the OS draws the title bar, we don't need to handle hit test messages.

// Rust source line 1009:
// // We do not use the OS title bar, so the default `DefWindowProcW` will only register a 1px edge for resizes

// Rust source line 1010:
// // We need to calculate the frame thickness ourselves and do the hit test manually.

// Rust source line 1024:
// // x-axis actually goes from -frame_x to 0

// Rust source line 1030:
// // right and bottom bounds of RECT are exclusive, thus `-1`

// Rust source line 1032:
// // the bounds include the padding frames, so accommodate for both of them

// Rust source line 1100:
// // Since these are handled in handle_nc_mouse_up_msg we must prevent the default window proc

// Rust source line 1232:
// // system settings may emit a window message which wants to take the refcell self.state, so drop it

// Rust source line 1243:
// // lParam is a pointer to a string that indicates the area containing the system parameter

// Rust source line 1244:
// // that was changed.

// Rust source line 1293:
// /// The vsync thread saw the window become presentable or stop being so.

// Rust source line 1294:
// /// Cloaking, e.g. switching virtual desktops, sends the window no message

// Rust source line 1295:
// /// of its own.

// Rust source line 1304:
// // The window procedure can run while GPUI is updating this window (e.g.

// Rust source line 1305:
// // `ShowWindow` from an action handler), so deliver observers after that

// Rust source line 1306:
// // update completes, as activation does. The state is read at delivery so

// Rust source line 1307:
// // a burst of messages collapses to the final value.

// Rust source line 1360:
// // Make sure the first `draw_window` after recovery (whether it comes

// Rust source line 1361:
// // from the forced WM_GPUI_FORCE_UPDATE_WINDOW or a stray WM_PAINT in

// Rust source line 1362:
// // between) is treated as a forced render so it both clears

// Rust source line 1363:
// // `skip_draws` and bypasses the view cache.

// Rust source line 1380:
// // Validate the region so a nested message pump doesn't keep

// Rust source line 1381:
// // re-dispatching WM_PAINT for the still-invalid region in a busy

// Rust source line 1382:
// // loop until the in-progress draw unwinds. The vsync thread

// Rust source line 1383:
// // re-invalidates every window on each vsync (see

// Rust source line 1384:
// // `begin_vsync_thread`), so the deferred frame still gets drawn,

// Rust source line 1385:
// // at most one vsync late.

// Rust source line 1405:
// // Re-enable drawing after a device loss recovery. The forced render

// Rust source line 1406:
// // will rebuild the scene with fresh atlas textures.

// Rust source line 1431:
// // https://www.unicode.org/versions/Unicode16.0.0/core-spec/chapter-3/#G2630

// Rust source line 1434:
// // High surrogate, wait for low surrogate

// Rust source line 1440:
// // Low surrogate, combine with pending high surrogate

// Rust source line 1443:
// // Invalid low surrogate without a preceding high surrogate

// Rust source line 1459:
// /// Clear the hidden flag and restore the cursor immediately

// Rust source line 1702:
// // Workaround for some bug that makes the compiler think keyboard_state is still zeroed out

// Rust source line 1788:
// // Keep the cursor adjacent to the inserted text by only using the suggested position

// Rust source line 1789:
// // if it's adjacent to unconverted text.

// Rust source line 1820:
// // there is some additional non-visible space when talking about window

// Rust source line 1821:
// // borders on Windows:

// Rust source line 1822:
// // - SM_CXSIZEFRAME: The resize handle.

// Rust source line 1823:
// // - SM_CXPADDEDBORDER: Additional border space that isn't part of the resize handle.
