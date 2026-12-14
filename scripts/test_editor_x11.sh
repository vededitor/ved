#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
command -v xdotool >/dev/null
command -v xclip >/dev/null
mkdir -p build/editor-ui
test_directory="$(mktemp -d "$PWD/build/editor-ui/x11.XXXXXX")"
editor_pid=""
cleanup() {
    result=$?
    if [[ "$result" -ne 0 && -f "$test_directory/app.log" ]]; then
        cp "$test_directory/app.log" build/editor-ui/x11-failure.log
        cat "$test_directory/app.log" >&2
    fi
    if [[ -n "$editor_pid" ]]; then kill "$editor_pid" 2>/dev/null || true; fi
    rm -rf "$test_directory"
}
trap cleanup EXIT
test_file="$test_directory/roundtrip.txt"
peer_file="$test_directory/peer.txt"
project_directory="$test_directory/project espace-é"
mkdir -p "$project_directory/src"
if command -v git >/dev/null; then git -C "$project_directory" init -q; fi
printf 'original\n' > "$test_file"
printf 'peer tab\n' > "$peer_file"
printf 'nested file\n' > "$project_directory/src/nested.txt"
printf 'fn note() {}\n' > "$project_directory/src/zcomment.v"
if env -u DISPLAY ./build/zed-editor "$test_file" > "$test_directory/no-display.log" 2>&1; then
    printf 'Expected a window launch to fail without DISPLAY.\n' >&2
    exit 1
fi
if ! grep -Fq -- '--render output.png' "$test_directory/no-display.log"; then
    cat "$test_directory/no-display.log" >&2
    exit 1
fi
bash scripts/check_editor_log.sh "$test_directory/no-display.log"
env -u DISPLAY ./build/zed-editor --render "$test_directory/no-display.png" "$project_directory" "$test_file" 2>&1 | tee "$test_directory/render.log"
bash scripts/check_editor_log.sh "$test_directory/render.log"
python3 - "$test_directory/no-display.png" <<'PY'
import pathlib, sys
assert pathlib.Path(sys.argv[1]).read_bytes().startswith(b'\x89PNG\r\n\x1a\n')
PY
# Bind the non-ASCII characters this test types before the editor reads the keymap.
cc -o "$test_directory/bind-keysyms" scripts/x11_bind_keysyms.c -lX11
cc -o "$test_directory/wait-resize" scripts/x11_wait_resize.c -lX11
cc -o "$test_directory/wait-tab-scroll" scripts/x11_wait_tab_scroll.c -lX11
mapfile -t code_points < <(python3 -c 'import sys
text = open(sys.argv[1], encoding="utf-8").read()
print("\n".join(f"{ord(c):x}" for c in sorted({c for c in text if ord(c) > 0x7f})))' "$0")
"$test_directory/bind-keysyms" "${code_points[@]}"
./build/zed-editor "$test_file:1:2" "$peer_file" "$project_directory" > "$test_directory/app.log" 2>&1 &
editor_pid=$!
window_id=""
for attempt in $(seq 1 100); do
    window_id="$(xdotool search --onlyvisible --pid "$editor_pid" --name 'Zed V' 2>/dev/null | head -1 || true)"
    if [[ -n "$window_id" ]]; then break; fi
    if ! kill -0 "$editor_pid" 2>/dev/null; then cat "$test_directory/app.log"; exit 1; fi
    sleep 0.05
done
if [[ -z "$window_id" ]]; then printf 'Editor window did not open.\n' >&2; exit 1; fi
wait_for_tab() {
    local title attempt
    for attempt in $(seq 1 100); do
        title="$(xdotool getwindowname "$window_id")"
        if [[ "$title" == *"$1"* ]]; then return; fi
        sleep 0.05
    done
    printf 'Expected tab %s, got %s (line %s)\n' "$1" "$title" "${BASH_LINENO[0]}" >&2
    return 1
}
# Queue the whole gesture on one X connection. Client-side sleeps can stretch
# beyond the 400 ms multi-click interval when the test runner is busy.
click_sequence() {
    xdotool mousemove --window "$window_id" "$1" "$2"
    python3 - "$3" <<'PYCLICK'
import ctypes as c
import sys

x11 = c.CDLL('libX11.so.6')
xtest = c.CDLL('libXtst.so.6')
x11.XOpenDisplay.restype = c.c_void_p
x11.XCloseDisplay.argtypes = [c.c_void_p]
xtest.XTestFakeButtonEvent.argtypes = [c.c_void_p, c.c_uint, c.c_int, c.c_ulong]
display = x11.XOpenDisplay(None)
if not display:
    sys.exit('Cannot open X11 display for click sequence')
try:
    for _ in range(int(sys.argv[1])):
        for pressed in (1, 0):
            if not xtest.XTestFakeButtonEvent(display, 1, pressed, 0):
                sys.exit('Failed to queue X11 button event')
finally:
    x11.XCloseDisplay(display)
PYCLICK
}
wait_for_clipboard() {
    local contents attempt
    for attempt in $(seq 1 25); do
        if contents="$(timeout 1s xclip -selection clipboard -out 2>/dev/null)" &&
            [[ "$contents" == "$1" ]]; then return; fi
        sleep 0.05
    done
    printf 'Expected clipboard %s, got %s\n' "$1" "$contents" >&2
    return 1
}
# Compare the stream directly so command substitution cannot strip line breaks.
wait_for_clipboard_bytes() {
    local attempt
    for attempt in $(seq 1 25); do
        if timeout 1s xclip -selection clipboard -out 2>/dev/null | cmp -s - <(printf '%s' "$1"); then
            return
        fi
        sleep 0.05
    done
    printf 'Expected exact clipboard bytes %q (line %s)\n' "$1" "${BASH_LINENO[0]}" >&2
    return 1
}
paste_clipboard() {
    # A copy shortcut cancels a pending paste. Wait for xclip to serve both
    # the readiness check and the editor before sending another shortcut.
    local owner
    printf '%s' "$1" | timeout 5s xclip -selection clipboard -in -quiet -loops 2 &
    owner=$!
    wait_for_clipboard_bytes "$1"
    shift
    xdotool key --clearmodifiers "$@"
    wait "$owner"
}
# Capture the first successful read that matches the expected pattern.
wait_for_clipboard_match() {
    local pattern="$1" contents attempt
    for attempt in $(seq 1 25); do
        if contents="$(timeout 1s xclip -selection clipboard -out 2>/dev/null)" &&
            [[ "$contents" =~ $pattern ]]; then
            printf '%s' "$contents"
            return
        fi
        sleep 0.05
    done
    printf 'Expected clipboard matching %s, got %s (line %s)\n' "$pattern" "$contents" "${BASH_LINENO[0]}" >&2
    return 1
}
wait_for_drag_selection() {
    local prefix="$1" contents attempt
    for attempt in $(seq 1 25); do
        if contents="$(timeout 1s xclip -selection clipboard -out 2>/dev/null)" &&
            [[ "$contents" == "$prefix"* && ${#contents} -gt ${#prefix} ]]; then
            printf '%s' "$contents"
            return
        fi
        sleep 0.05
    done
    printf 'Expected a selection extending %s, got %s\n' "$prefix" "$contents" >&2
    return 1
}
check_line_paste() {
    paste_clipboard "$1" ctrl+l ctrl+v
    xdotool key --clearmodifiers ctrl+a ctrl+c Escape
    wait_for_clipboard "$2"
}
wait_for_file_bytes() {
    local path="$1" expected="$2." attempt contents
    for attempt in $(seq 1 25); do
        contents="$(cat "$path" && printf '.')"
        if [[ "$contents" == "$expected" ]]; then return; fi
        sleep 0.05
    done
    printf 'Unexpected bytes in %s\n' "$path" >&2
    return 1
}
resize_window() {
    xdotool windowsize "$window_id" "$1" "$2"
    "$test_directory/wait-resize" "$window_id" "$1" "$2"
}
xdotool windowfocus --sync "$window_id"
wait_for_tab peer.txt
# A file argument starts in the document. The first Ctrl+Shift+E focuses the
# project; the second hides it and returns to the document.
xdotool key --clearmodifiers ctrl+shift+e ctrl+shift+e Return
wait_for_tab 'peer.txt *'
xdotool key --clearmodifiers ctrl+1
wait_for_tab roundtrip.txt
xdotool key --clearmodifiers ctrl+9
wait_for_tab 'peer.txt *'
xdotool key --clearmodifiers ctrl+z ctrl+shift+e
xdotool mousemove --window "$window_id" 235 126 mousedown 1 mousemove --window "$window_id" 335 161 mouseup 1
xdotool mousemove --window "$window_id" 285 79 click 3
xdotool key --clearmodifiers End Return
wait_for_clipboard 'src'
xdotool mousemove --window "$window_id" 335 161 mousedown 1 mousemove --window "$window_id" 235 126 mouseup 1
xdotool mousemove --window "$window_id" 38 79 click 1
xdotool mousemove --window "$window_id" 52 103 click 1
wait_for_tab nested.txt
xdotool key --clearmodifiers ctrl+1
wait_for_tab roundtrip.txt
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Switch Tab'
xdotool key --clearmodifiers Return
xdotool type --clearmodifiers --delay 15 'nested.txt'
xdotool key --clearmodifiers shift+Return
wait_for_tab nested.txt
printf 'X11 application: Shift+Enter switches to a regular tab from Switch Tab\n'
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 './zcomment.v:1:4'
xdotool key --clearmodifiers Return
wait_for_tab zcomment.v
xdotool key --clearmodifiers ctrl+w
wait_for_tab nested.txt
xdotool key --clearmodifiers ctrl+shift+e F5 ctrl+1 ctrl+9
wait_for_tab nested.txt
xdotool key --clearmodifiers ctrl+shift+e Down Return
wait_for_tab zcomment.v
xdotool key --clearmodifiers ctrl+w
wait_for_tab nested.txt
xdotool key --clearmodifiers ctrl+shift+e F5 ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Reveal Active File in Project'
xdotool key --clearmodifiers Return Down Return
wait_for_tab zcomment.v
xdotool key --clearmodifiers ctrl+w
wait_for_tab nested.txt
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Copy Path'
xdotool key --clearmodifiers Return
wait_for_clipboard "$project_directory/src/nested.txt"
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Copy Relative Path'
xdotool key --clearmodifiers Return
wait_for_clipboard 'src/nested.txt'
for reference in 'src/nested.txt:1:4' 'src/nested.txt#L1C4' './src/nested.txt:1:4' './src/nested.txt#L1C4' \
    'src/nested.txt:1:4: error: unknown name' '"src/nested.txt":1:4' '"./src/nested.txt#L1C4"' \
    'src/nested.txt(1,4): error: unknown name' './src/nested.txt(1:4)' \
    '  --> src/nested.txt:1:4' '::: src/nested.txt:1:4' \
    '    at run (src/nested.txt:1:4)' 'at ./src/nested.txt:1:4' \
    'run@src/nested.txt:1:4' '@./src/nested.txt:1:4'; do
    check_line_paste "$reference" '1:4'
done
check_line_paste $'\033[1;34msrc/nested.txt:12:3\033[0m: error: missing' '12:3'
check_line_paste $'\033]8;;file:///tmp/other\a src/nested.txt:9:2\033]8;;\a' '9:2'
check_line_paste 'In file included from src/nested.txt:12:3,' '12:3'
check_line_paste '                 from src/nested.txt:7:' '7'
check_line_paste '[ERROR] src/nested.txt:[12,3] cannot find symbol' '12:3'
check_line_paste '[12:34:56] 1>src/nested.txt(12,3): error: missing' '12:3'
check_line_paste 'at app.Main.run(src/nested.txt:12)' '12'
check_line_paste 'Breakpoint 1: where = app`main + 12 at src/nested.txt:2:5, address = 0x100000334' '2:5'
check_line_paste '1.1: where = app`main at src/nested.txt:7, address = app[0x123], unresolved, hit count = 0' '7'
check_line_paste 'Line 3 of "src/nested.txt" starts at address 0x768 <main> and ends at 0x76c <main+4>.' '3'
check_line_paste 'Line 2 of "src/nested.txt" is at address 0x768 <main> but contains no code.' '2'
check_line_paste 'Breakpoint 1 at 0x768: file src/nested.txt, line 2.' '2'
check_line_paste '1.1                         y   0x0000000000000768 in run at src/nested.txt:1' '1'
check_line_paste '1.2                         y-  0x0000000000000788 in run at src/nested.txt:7' '7'
check_line_paste '1       breakpoint     keep y   0x0000000000000768 in main at src/nested.txt:2' '2'
check_line_paste 'Thread 2 "worker" hit Breakpoint 1, run () at src/nested.txt:42' '42'
check_line_paste '#0  main () at src/nested.txt:42' '42'
check_line_paste '* frame #0: app`main at src/nested.txt:12:3' '12:3'
check_line_paste 'frame #1: run at other at src/nested.txt:7' 'frame #1: run at other at src/nested.txt:7'
check_line_paste '#0 src/nested.txt(7): run()' '7'
check_line_paste '  thrown in src/nested.txt on line 12' '12'
check_line_paste 'PHP Warning:  undefined variable in src/nested.txt on line 9' '9'
check_line_paste '   at App.Run() in src/nested.txt:line 42' '42'
check_line_paste 'run@src/nested.txt:7' '7'
check_line_paste '  File "src/nested.txt", line 1, in run' '1'
check_line_paste '  src/nested.txt:42 +0x1af' '42'
check_line_paste "  from src/nested.txt:7:in 'run'" '7'
xdotool mousemove --window "$window_id" 38 79 click 3
xdotool key --clearmodifiers End Up Return
wait_for_clipboard "$project_directory/src"
xdotool mousemove --window "$window_id" 38 79 click 3
xdotool key --clearmodifiers End Return
wait_for_clipboard 'src'
printf 'outside the selected folder\n' > "$project_directory/scope-outside.txt"
xdotool mousemove --window "$window_id" 38 79 click 3
xdotool key --clearmodifiers Down Down Down Down Down Down Down Return
xdotool type --clearmodifiers --delay 15 'scope-outside'
xdotool key --clearmodifiers Return
wait_for_tab nested.txt
xdotool key --clearmodifiers ctrl+a
xdotool type --clearmodifiers --delay 15 './nested.txt'
xdotool key --clearmodifiers ctrl+alt+shift+c
wait_for_clipboard 'nested.txt'
xdotool key --clearmodifiers Return
wait_for_tab nested.txt
rm -- "$project_directory/scope-outside.txt"
printf 'X11 application: Find File in Folder scopes results and relative paths\n'
xdotool key --clearmodifiers ctrl+p
xdotool type --clearmodifiers --delay 15 './src'
xdotool key --clearmodifiers ctrl+alt+shift+c
wait_for_clipboard 'src'
xdotool key --clearmodifiers Return
xdotool type --clearmodifiers --delay 15 './'
xdotool key --clearmodifiers ctrl+alt+shift+c
wait_for_clipboard '.'
xdotool key --clearmodifiers ctrl+a
xdotool type --clearmodifiers --delay 15 '..'
xdotool key --clearmodifiers Return
xdotool type --clearmodifiers --delay 15 'src/'
xdotool key --clearmodifiers ctrl+alt+shift+c
wait_for_clipboard 'src'
xdotool key --clearmodifiers Return
xdotool type --clearmodifiers --delay 15 './zcomment.v'
xdotool key --clearmodifiers Return
wait_for_tab zcomment.v
xdotool key --clearmodifiers ctrl+w
wait_for_tab nested.txt
printf 'X11 application: Find File switches to a typed folder\n'
xdotool key --clearmodifiers ctrl+p
xdotool type --clearmodifiers --delay 15 'src/'
xdotool key --clearmodifiers Return BackSpace BackSpace
xdotool type --clearmodifiers --delay 15 './src/nested.txt'
xdotool key --clearmodifiers ctrl+alt+shift+c
wait_for_clipboard 'src/nested.txt'
xdotool key --clearmodifiers ctrl+a BackSpace alt+Left
xdotool type --clearmodifiers --delay 15 './nested.txt'
xdotool key --clearmodifiers ctrl+alt+shift+c
wait_for_clipboard 'nested.txt'
xdotool key --clearmodifiers ctrl+a BackSpace alt+Right
xdotool type --clearmodifiers --delay 15 './src/nested.txt'
xdotool key --clearmodifiers ctrl+alt+shift+c
wait_for_clipboard 'src/nested.txt'
xdotool key --clearmodifiers Escape
printf 'X11 application: Find File Backspace stops at the project folder and Alt+Left/Right revisit folders\n'
mkdir "$project_directory/transient"
xdotool key --clearmodifiers ctrl+p
xdotool type --clearmodifiers --delay 15 'transient/'
xdotool key --clearmodifiers Return
xdotool type --clearmodifiers --delay 15 '../src/'
xdotool key --clearmodifiers Return
xdotool type --clearmodifiers --delay 15 './nested.txt'
xdotool key --clearmodifiers ctrl+alt+shift+c
wait_for_clipboard 'nested.txt'
rmdir "$project_directory/transient"
xdotool key --clearmodifiers ctrl+a BackSpace alt+Left
xdotool type --clearmodifiers --delay 15 './src/nested.txt'
xdotool key --clearmodifiers ctrl+alt+shift+c
wait_for_clipboard 'src/nested.txt'
xdotool key --clearmodifiers Escape
printf 'X11 application: Find File skips a deleted folder in history\n'
xdotool key --clearmodifiers ctrl+p
xdotool type --clearmodifiers --delay 15 'src/'
xdotool key --clearmodifiers Return alt+Home
xdotool type --clearmodifiers --delay 15 './src/zcomment.v'
xdotool key --clearmodifiers ctrl+alt+shift+c
wait_for_clipboard 'src/zcomment.v'
xdotool key --clearmodifiers ctrl+a BackSpace alt+Left
xdotool type --clearmodifiers --delay 15 './zcomment.v'
xdotool key --clearmodifiers ctrl+alt+shift+c
wait_for_clipboard 'zcomment.v'
xdotool key --clearmodifiers Escape
printf 'X11 application: Alt+Home returns Find File to the project and Back revisits the subfolder\n'
xdotool key --clearmodifiers ctrl+p
xdotool type --clearmodifiers --delay 15 'scope-refresh'
printf 'created during search\n' > "$project_directory/scope-refresh.txt"
# Xvfb's F5 is keycode 71. By name, xdotool also presses Alt on this keymap.
xdotool key --clearmodifiers 71 ctrl+alt+shift+c
wait_for_clipboard 'scope-refresh.txt'
printf 'new first match\n' > "$project_directory/scope-refresh"
xdotool key --clearmodifiers 71 ctrl+alt+c
wait_for_clipboard "$project_directory/scope-refresh.txt"
xdotool key --clearmodifiers Up ctrl+alt+shift+c
wait_for_clipboard 'scope-refresh'
rm -- "$project_directory/scope-refresh"
xdotool key --clearmodifiers 71
xdotool click 5
xdotool key --clearmodifiers Return Down ctrl+alt+shift+c
wait_for_clipboard 'scope-refresh.txt'
xdotool key --clearmodifiers Escape
rm -- "$project_directory/scope-refresh.txt"
printf 'X11 application: F5 refreshes Find File without retyping the query\n'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Copy File Location'
xdotool key --clearmodifiers Return
wait_for_clipboard 'src/nested.txt:1'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Copy File Name'
xdotool key --clearmodifiers Return
wait_for_clipboard 'nested.txt'
xdotool key --clearmodifiers ctrl+w
wait_for_tab peer.txt
xdotool key --clearmodifiers ctrl+shift+t
wait_for_tab nested.txt
xdotool key --clearmodifiers ctrl+w
wait_for_tab peer.txt
printf 'found by automatic refresh\n' > "$project_directory/src/a-added.txt"
for attempt in $(seq 1 30); do
    xdotool mousemove --window "$window_id" 52 103 click 1
    # The first click can open the old first row before the sidebar refreshes.
    # Resolve and close that tab before another click can hide it.
    for ((poll = 0; poll < 100; poll++)); do
        title="$(xdotool getwindowname "$window_id")"
        if [[ "$title" != *'peer.txt'* ]]; then break; fi
        sleep 0.05
    done
    if [[ "$title" == *'a-added.txt'* ]]; then break; fi
    if [[ "$title" != *'nested.txt'* ]]; then
        printf 'Unexpected tab during sidebar refresh: %s\n' "$title" >&2
        exit 1
    fi
    xdotool key --clearmodifiers ctrl+w
    wait_for_tab peer.txt
    sleep 0.05
done
wait_for_tab a-added.txt
xdotool key --clearmodifiers ctrl+w
wait_for_tab peer.txt
xdotool mousemove --window "$window_id" 38 79 click 3
xdotool mousemove --window "$window_id" 55 94 click 1
xdotool type --clearmodifiers --delay 15 'zz-created.txt'
xdotool key --clearmodifiers Return
wait_for_tab zz-created.txt
[[ -f "$project_directory/src/zz-created.txt" && ! -s "$project_directory/src/zz-created.txt" ]]
xdotool key --clearmodifiers ctrl+shift+e F2
paste_clipboard 'zz-renamed.txt' ctrl+v
xdotool key --clearmodifiers Return
wait_for_tab zz-renamed.txt
[[ -f "$project_directory/src/zz-renamed.txt" && ! -e "$project_directory/src/zz-created.txt" ]]
xdotool mousemove --window "$window_id" 38 175 click 3
xdotool key --clearmodifiers Down Down Down Return
xdotool type --clearmodifiers --delay 15 'moved.txt'
xdotool key --clearmodifiers Return
wait_for_tab moved.txt
[[ -f "$project_directory/moved.txt" && ! -e "$project_directory/src/zz-renamed.txt" ]]
xdotool key --clearmodifiers ctrl+w
wait_for_tab peer.txt
direct_notes="$test_directory/direct notes.txt"
printf 'first\nsecond\nthird\nlast\n' > "$direct_notes"
batch_first="$project_directory/src/zz-batch-a.txt"
batch_skipped="$project_directory/src/zz-batch-skip.txt"
printf 'first marked file\n' > "$batch_first"
printf 'skipped marked file\n' > "$batch_skipped"
# Paste into a typed folder, keeping the first location for each file.
xdotool key --clearmodifiers ctrl+p
xdotool type --clearmodifiers --delay 15 'src/'
xdotool key --clearmodifiers Return
paste_clipboard $'zz-batch-skip.txt:1:4\r\n\r\n./zz-batch-a.txt:1-2\r\n./zz-batch-skip.txt:1:2' ctrl+shift+v
xdotool key --clearmodifiers ctrl+shift+r
wait_for_clipboard_bytes $'zz-batch-skip.txt\nzz-batch-a.txt'
# A bad second line must neither append the valid first file nor move selection.
xdotool key --clearmodifiers End
paste_clipboard $'./nested.txt:1:3\n./missing.txt' ctrl+shift+v
xdotool key --clearmodifiers ctrl+alt+shift+c
wait_for_clipboard_bytes 'zz-batch-a.txt'
xdotool key --clearmodifiers ctrl+shift+l
wait_for_clipboard_bytes $'zz-batch-skip.txt:1:4\nzz-batch-a.txt:1-2'
printf 'X11 application: Find File preserves marked locations and selection after an invalid paste\n'
xdotool key --clearmodifiers ctrl+shift+c
wait_for_clipboard_bytes "$batch_skipped"$'\n'"$batch_first"
xdotool key --clearmodifiers ctrl+shift+u
batch_links="$(python3 - "$batch_skipped" "$batch_first" <<'PYLINK'
from pathlib import Path
import sys
print(Path(sys.argv[1]).as_uri() + '#L1C4')
print(Path(sys.argv[2]).as_uri() + '#L1-L2')
PYLINK
)"
wait_for_clipboard_bytes "$batch_links"
# Start a fresh picker so the locations must come from the copied links.
xdotool key --clearmodifiers Escape Escape ctrl+p
xdotool type --clearmodifiers --delay 15 'src/'
xdotool key --clearmodifiers Return ctrl+shift+v ctrl+shift+l
wait_for_clipboard_bytes $'zz-batch-skip.txt:1:4\nzz-batch-a.txt:1-2'
printf 'X11 application: Find File round-trips marked locations through file links in a typed folder\n'
paste_clipboard '../moved.txt:1:1' ctrl+shift+v
xdotool key --clearmodifiers ctrl+shift+l
wait_for_clipboard_bytes $'zz-batch-skip.txt:1:4\nzz-batch-a.txt:1-2\n'"$project_directory/moved.txt:1:1"
# Relative copy must fail for the entire list. Paste into a new picker to
# observe the clipboard after the shortcut, avoiding a stale read before it.
xdotool key --clearmodifiers ctrl+shift+r Escape Escape ctrl+p
xdotool type --clearmodifiers --delay 15 'src/'
xdotool key --clearmodifiers Return ctrl+shift+v Escape alt+Home shift+Tab ctrl+shift+l
wait_for_clipboard_bytes $'src/zz-batch-skip.txt:1:4\nsrc/zz-batch-a.txt:1-2\nmoved.txt:1:1'
xdotool key --clearmodifiers ctrl+shift+r
wait_for_clipboard_bytes $'src/zz-batch-skip.txt\nsrc/zz-batch-a.txt\nmoved.txt'
printf 'X11 application: Find File preserves the clipboard on out-of-folder relative copy and retries at the project root\n'
# The first two marks become unavailable after review. The third still opens.
rm -- "$batch_skipped" "$batch_first"
ln -s -- "$direct_notes" "$batch_first"
xdotool key --clearmodifiers Return
wait_for_tab moved.txt
xdotool key --clearmodifiers ctrl+shift+l
wait_for_clipboard_bytes $'src/zz-batch-skip.txt:1:4\nsrc/zz-batch-a.txt:1-2'
rm -- "$batch_first"
printf 'abc restored column\n' > "$batch_skipped"
printf 'restored first\nrestored second\nunselected\n' > "$batch_first"
xdotool key --clearmodifiers Return
wait_for_tab zz-batch-a.txt
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard_bytes $'restored first\nrestored second\n'
xdotool key --clearmodifiers ctrl+w
wait_for_tab zz-batch-skip.txt
xdotool key --clearmodifiers shift+End ctrl+c
wait_for_clipboard_bytes ' restored column'
xdotool key --clearmodifiers ctrl+w
wait_for_tab moved.txt
xdotool key --clearmodifiers ctrl+w
wait_for_tab peer.txt
printf 'X11 application: Find File retries missing and redirected marks at their saved locations\n'
xdotool key --clearmodifiers ctrl+p
xdotool type --clearmodifiers --delay 15 'zz-batch-a'
xdotool key --clearmodifiers Tab ctrl+a
xdotool type --clearmodifiers --delay 15 'zz-batch-skip'
xdotool key --clearmodifiers Tab ctrl+a
xdotool type --clearmodifiers --delay 15 "file://localhost$test_directory/direct%20notes.txt#L2-L3"
xdotool key --clearmodifiers Tab ctrl+a
xdotool type --clearmodifiers --delay 15 'no such file'
xdotool key --clearmodifiers shift+Tab ctrl+alt+shift+c
wait_for_clipboard 'src/zz-batch-a.txt'
xdotool key --clearmodifiers alt+Down Up ctrl+alt+shift+c
wait_for_clipboard 'src/zz-batch-skip.txt'
xdotool key --clearmodifiers alt+End Home ctrl+alt+shift+c
wait_for_clipboard 'src/zz-batch-a.txt'
xdotool key --clearmodifiers End alt+Home ctrl+alt+shift+c
wait_for_clipboard 'src/zz-batch-skip.txt'
xdotool key --clearmodifiers alt+Page_Down Home ctrl+alt+shift+c
wait_for_clipboard 'src/zz-batch-a.txt'
xdotool key --clearmodifiers End alt+Page_Up ctrl+alt+shift+c
wait_for_clipboard 'src/zz-batch-skip.txt'
xdotool key --clearmodifiers Tab Return
wait_for_tab 'direct notes.txt'
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard $'second\nthird'
xdotool key --clearmodifiers ctrl+w
wait_for_tab zz-batch-a.txt
xdotool key --clearmodifiers ctrl+w
wait_for_tab peer.txt
printf 'X11 application: Alt+Down reorders marked Find File results and Tab removes a mark\n'
# Wait for the mark before retargeting its alias. Both destinations still exist.
batch_alias="$project_directory/batch link.txt"
ln -s -- "$batch_first" "$batch_alias"
xdotool key --clearmodifiers ctrl+p
xdotool type --clearmodifiers --delay 15 '"./batch link.txt":1:3'
xdotool key --clearmodifiers Tab shift+Tab ctrl+shift+l
wait_for_clipboard_bytes 'src/zz-batch-a.txt:1:3'
ln -sfn -- "$direct_notes" "$batch_alias"
xdotool key --clearmodifiers shift+Return
wait_for_tab zz-batch-a.txt
# Consuming the last mark returns to the original query with its new target.
xdotool key --clearmodifiers ctrl+alt+c
wait_for_clipboard_bytes "$direct_notes"
xdotool key --clearmodifiers Return
wait_for_tab 'direct notes.txt'
xdotool key --clearmodifiers shift+End ctrl+c
wait_for_clipboard_bytes 'rst'
xdotool key --clearmodifiers ctrl+w
wait_for_tab zz-batch-a.txt
xdotool key --clearmodifiers shift+End ctrl+c
wait_for_clipboard_bytes 'stored first'
xdotool key --clearmodifiers ctrl+w
wait_for_tab peer.txt
printf 'X11 application: Shift+Enter opens the saved mark and refreshes a retargeted link at the same column\n'
# Clear both marks after the link changes again, without retyping the range.
xdotool key --clearmodifiers ctrl+p
xdotool type --clearmodifiers --delay 15 '"./batch link.txt":1-2'
xdotool key --clearmodifiers Tab
paste_clipboard './src/zz-batch-skip.txt' ctrl+shift+v
xdotool key --clearmodifiers ctrl+shift+c
wait_for_clipboard_bytes "$direct_notes"$'\n'"$batch_skipped"
ln -sfn -- "$batch_first" "$batch_alias"
xdotool key --clearmodifiers shift+Escape ctrl+alt+shift+c
wait_for_clipboard_bytes 'src/zz-batch-a.txt'
xdotool key --clearmodifiers Return
wait_for_tab zz-batch-a.txt
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard_bytes $'restored first\nrestored second\n'
xdotool key --clearmodifiers ctrl+w
wait_for_tab peer.txt
rm -- "$batch_alias" "$batch_first" "$batch_skipped"
printf 'X11 application: Shift+Escape clears marked files and restores the range on the new link destination\n'
xdotool key --clearmodifiers ctrl+p
xdotool type --clearmodifiers --delay 15 'src/nstd:1:4'
xdotool key --clearmodifiers shift+Return
wait_for_tab nested.txt
xdotool key --clearmodifiers ctrl+a
xdotool type --clearmodifiers --delay 15 "$direct_notes"
xdotool key --clearmodifiers Return
wait_for_tab 'direct notes.txt'
xdotool key --clearmodifiers ctrl+w
wait_for_tab nested.txt
printf 'X11 application: Shift+Enter keeps Find File open for the next query\n'
xdotool key --clearmodifiers shift+End ctrl+c
wait_for_clipboard 'ted file'
printf 'X11 application: Find File opens a fuzzy result at its requested column\n'
xdotool key --clearmodifiers ctrl+w
wait_for_tab peer.txt
xdotool key --clearmodifiers ctrl+p
xdotool type --clearmodifiers --delay 15 "file://localhost$test_directory/direct%20notes.txt#L2-L3"
xdotool key --clearmodifiers Return
wait_for_tab 'direct notes.txt'
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard $'second\nthird'
printf 'X11 application: Find File opens a local link outside the project and selects its range\n'
xdotool key --clearmodifiers ctrl+w
wait_for_tab peer.txt
xdotool key --clearmodifiers ctrl+p
xdotool type --clearmodifiers --delay 15 '"../direct notes.txt":2-3'
xdotool key --clearmodifiers ctrl+alt+c
wait_for_clipboard "$(realpath -- "$direct_notes")"
printf 'X11 application: Find File copies highlighted and marked paths\n'
xdotool key --clearmodifiers Return
wait_for_tab 'direct notes.txt'
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard $'second\nthird'
printf 'X11 application: Find File opens a quoted path and selects its range\n'
xdotool key --clearmodifiers ctrl+w
wait_for_tab peer.txt
xdotool key --clearmodifiers ctrl+p Return
wait_for_tab nested.txt
printf 'X11 application: empty Find File reopens the newest recent file within the project\n'
xdotool key --clearmodifiers ctrl+w
wait_for_tab peer.txt
xdotool key --clearmodifiers ctrl+shift+f
xdotool type --clearmodifiers --delay 15 'NESTED FILE'
xdotool key --clearmodifiers --delay 100 ctrl+shift+w Return
wait_for_tab nested.txt
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard 'nested file'
click_sequence 322 118 2
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard 'nested'
sleep 0.45
click_sequence 322 118 3
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard_bytes $'nested file\n'
xdotool key --clearmodifiers ctrl+a
xdotool type --clearmodifiers --delay 15 'local change'
wait_for_tab 'nested.txt *'
printf 'refreshed\n' > "$project_directory/src/nested.txt"
xdotool key --clearmodifiers ctrl+shift+r Escape ctrl+a ctrl+c
wait_for_clipboard 'local change'
xdotool key --clearmodifiers ctrl+shift+r r ctrl+a ctrl+c
wait_for_clipboard 'refreshed'
xdotool key --clearmodifiers ctrl+w
wait_for_tab peer.txt
xdotool key --clearmodifiers ctrl+p
xdotool type --clearmodifiers --delay 15 'src/zcmmt.v'
xdotool key --clearmodifiers Return
wait_for_tab zcomment.v
xdotool key --clearmodifiers ctrl+slash ctrl+a ctrl+c
wait_for_clipboard '// fn note() {}'
xdotool key --clearmodifiers ctrl+slash ctrl+a ctrl+c
wait_for_clipboard 'fn note() {}'
xdotool key --clearmodifiers ctrl+w
wait_for_tab peer.txt
xdotool key --clearmodifiers ctrl+Tab
wait_for_tab roundtrip.txt
xdotool key --clearmodifiers ctrl+shift+l c
wait_for_tab 'roundtrip.txt *'
xdotool key --clearmodifiers ctrl+s
python3 - "$test_file" <<'PY'
import pathlib, sys, time
path = pathlib.Path(sys.argv[1])
for _ in range(100):
    if path.read_bytes() == b'original\r\n':
        break
    time.sleep(0.05)
else:
    raise AssertionError('Save did not write CRLF')
PY
xdotool key --clearmodifiers ctrl+z ctrl+s
xdotool key --clearmodifiers shift+Right ctrl+c
wait_for_clipboard 'r'
xdotool key --clearmodifiers ctrl+l
xdotool type --clearmodifiers --delay 15 '1:4'
xdotool key --clearmodifiers Return shift+Right ctrl+c
wait_for_clipboard 'g'
paste_clipboard $'\r\n  1:5\t\r\n' ctrl+l ctrl+v
xdotool key --clearmodifiers ctrl+a ctrl+c
wait_for_clipboard '1:5'
xdotool key --clearmodifiers Return shift+Right ctrl+c
wait_for_clipboard 'i'
paste_clipboard "$test_file:1:6" ctrl+l ctrl+v
xdotool key --clearmodifiers ctrl+a ctrl+c
wait_for_clipboard '1:6'
xdotool key --clearmodifiers Return shift+Right ctrl+c
wait_for_clipboard 'n'
xdotool key --clearmodifiers Home ctrl+l
xdotool type --clearmodifiers --delay 15 ':4'
xdotool key Caps_Lock Num_Lock shift+Return Num_Lock Caps_Lock
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard 'ori'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Select All'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'original'
xdotool key --clearmodifiers ctrl+a Tab ctrl+a ctrl+c
wait_for_clipboard $'\toriginal'
xdotool key --clearmodifiers shift+Tab ctrl+a ctrl+c
wait_for_clipboard 'original'
xdotool key --clearmodifiers ctrl+a
xdotool type --clearmodifiers --delay 15 'cat scatter CAT'
xdotool key --clearmodifiers ctrl+Home ctrl+h
xdotool type --clearmodifiers --delay 15 'cat'
xdotool key --clearmodifiers ctrl+shift+w Return
xdotool type --clearmodifiers --delay 15 'dog'
xdotool key --clearmodifiers ctrl+Return Escape ctrl+a ctrl+c
wait_for_clipboard 'dog scatter dog'
xdotool key --clearmodifiers ctrl+a
xdotool type --clearmodifiers --delay 15 'first second'
xdotool key --clearmodifiers ctrl+shift+Left ctrl+c
wait_for_clipboard 'second'
xdotool key --clearmodifiers ctrl+Left ctrl+BackSpace ctrl+a ctrl+c
wait_for_clipboard 'second'
xdotool key --clearmodifiers ctrl+a
xdotool type --clearmodifiers --delay 15 'top'
xdotool key --clearmodifiers Return
xdotool type --clearmodifiers --delay 15 'bottom'
xdotool key --clearmodifiers alt+Up alt+shift+Down ctrl+a ctrl+c
wait_for_clipboard $'bottom\nbottom\ntop'
xdotool key --clearmodifiers ctrl+Home ctrl+j ctrl+a ctrl+c
wait_for_clipboard $'bottom bottom\ntop'
xdotool key --clearmodifiers ctrl+Home ctrl+shift+k ctrl+a ctrl+c
wait_for_clipboard 'top'
xdotool key --clearmodifiers ctrl+a BackSpace parenleft Return a ctrl+a ctrl+c
wait_for_clipboard $'(\n\ta\n)'
xdotool key --clearmodifiers ctrl+Home ctrl+shift+backslash shift+Right ctrl+c
wait_for_clipboard ')'
xdotool key --clearmodifiers ctrl+a
long_word="$(printf '%0200d' 0 | tr 0 x)"
xdotool type --clearmodifiers "start $long_word"
xdotool key --clearmodifiers ctrl+Home ctrl+alt+z Down Home shift+Right ctrl+c
wait_for_clipboard 'x'
xdotool key --clearmodifiers ctrl+alt+z
xdotool key --clearmodifiers ctrl+a
xdotool type --clearmodifiers --delay 15 'edited through X11'
xdotool key --clearmodifiers Return
paste_clipboard 'Привет 👩‍💻' ctrl+v
xdotool key --clearmodifiers ctrl+s
for attempt in $(seq 1 100); do
    if python3 - "$test_file" <<'PY'
import pathlib, sys
sys.exit(0 if pathlib.Path(sys.argv[1]).read_text() == 'edited through X11\nПривет 👩‍💻' else 1)
PY
    then break; fi
    sleep 0.05
done
python3 - "$test_file" <<'PY'
import pathlib, sys
assert pathlib.Path(sys.argv[1]).read_text() == 'edited through X11\nПривет 👩‍💻'
PY
xdotool key --clearmodifiers ctrl+a ctrl+c
wait_for_clipboard $'edited through X11\nПривет 👩‍💻'
xdotool key --clearmodifiers ctrl+End
xdotool type --clearmodifiers --delay 10 '!'
xdotool key --clearmodifiers ctrl+s
for attempt in $(seq 1 100); do
    if python3 - "$test_file" <<'PY'
import pathlib, sys
sys.exit(0 if pathlib.Path(sys.argv[1]).read_text() == 'edited through X11\nПривет 👩‍💻!' else 1)
PY
    then break; fi
    sleep 0.05
done
python3 - "$test_file" <<'PY'
import pathlib, sys
assert pathlib.Path(sys.argv[1]).read_text() == 'edited through X11\nПривет 👩‍💻!'
PY
xdotool key --clearmodifiers ctrl+z ctrl+s
for attempt in $(seq 1 100); do
    if python3 - "$test_file" <<'PY'
import pathlib, sys
sys.exit(0 if pathlib.Path(sys.argv[1]).read_text() == 'edited through X11\nПривет 👩‍💻' else 1)
PY
    then break; fi
    sleep 0.05
done
python3 - "$test_file" <<'PY'
import pathlib, sys
assert pathlib.Path(sys.argv[1]).read_text() == 'edited through X11\nПривет 👩‍💻'
PY
printf 'external refresh\n' > "$test_file"
for attempt in $(seq 1 40); do
    xdotool key --clearmodifiers ctrl+a ctrl+c
    clipboard="$(timeout 1s xclip -selection clipboard -out 2>/dev/null)" || clipboard=''
    if [[ "$clipboard" == 'external refresh' ]]; then break; fi
    sleep 0.05
done
[[ "$clipboard" == 'external refresh' ]]
xdotool key --clearmodifiers ctrl+z
wait_for_tab 'roundtrip.txt *'
xdotool key --clearmodifiers ctrl+shift+r r
resize_window 760 500
xdotool key --clearmodifiers ctrl+shift+Tab
wait_for_tab peer.txt
xdotool key --clearmodifiers ctrl+w
wait_for_tab roundtrip.txt
[[ "$(cat "$peer_file")" == 'peer tab' ]]
save_all_named="$test_directory/save-all-named.txt"
save_all_scratch="$test_directory/save-all-scratch.txt"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$save_all_named"
xdotool key --clearmodifiers Return
wait_for_tab save-all-named.txt
xdotool type --clearmodifiers --delay 15 'named edit'
xdotool key --clearmodifiers ctrl+n
xdotool type --clearmodifiers --delay 15 'untitled edit'
xdotool key --clearmodifiers ctrl+alt+s
for attempt in $(seq 1 100); do
    if [[ -f "$save_all_named" ]]; then break; fi
    sleep 0.05
done
[[ "$(cat "$save_all_named")" == 'named edit' ]]
xdotool type --clearmodifiers --delay 15 "$save_all_scratch"
xdotool key --clearmodifiers Return
wait_for_tab save-all-scratch.txt
[[ "$(cat "$save_all_scratch")" == 'untitled edit' ]]
xdotool mousemove --window "$window_id" 270 48 click 3
xdotool key --clearmodifiers End Return
wait_for_clipboard "$save_all_named"
wait_for_tab save-all-scratch.txt
xdotool mousemove --window "$window_id" 270 48 click 3
xdotool key --clearmodifiers Down Down Return
wait_for_tab save-all-named.txt
xdotool key --clearmodifiers ctrl+shift+t
wait_for_tab save-all-scratch.txt
xdotool mousemove --window "$window_id" 270 48 click 3
xdotool key --clearmodifiers Down Return
wait_for_tab save-all-named.txt
xdotool key --clearmodifiers ctrl+shift+t
wait_for_tab roundtrip.txt
xdotool key --clearmodifiers ctrl+shift+t
wait_for_tab save-all-scratch.txt
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Move Tab Left'
xdotool key --clearmodifiers Return ctrl+Tab
wait_for_tab save-all-named.txt
xdotool mousemove --window "$window_id" 270 48 click 3
xdotool key --clearmodifiers End Up Up Return ctrl+Tab
wait_for_tab save-all-scratch.txt
xdotool mousemove --window "$window_id" 270 48 mousedown 1
xdotool mousemove --window "$window_id" 540 48 mouseup 1
wait_for_tab save-all-named.txt
xdotool key --clearmodifiers ctrl+shift+Tab
wait_for_tab save-all-scratch.txt
xdotool mousemove --window "$window_id" 746 48 click 1
xdotool type --clearmodifiers --delay 15 'save-all-named'
xdotool key --clearmodifiers Return
wait_for_tab save-all-named.txt
# With three tabs and two visible slots, scrolling once hides the dragged
# tab. Wait for the rendered change in each direction before dropping it.
"$test_directory/wait-tab-scroll" "$window_id" 2
xdotool mousemove --window "$window_id" 540 48 mousedown 1
xdotool mousemove --window "$window_id" 690 48
"$test_directory/wait-tab-scroll" "$window_id" 0
xdotool mousemove --window "$window_id" 270 48 mouseup 1
xdotool key --clearmodifiers ctrl+Tab
wait_for_tab roundtrip.txt
xdotool key --clearmodifiers ctrl+shift+Tab
wait_for_tab save-all-named.txt
"$test_directory/wait-tab-scroll" "$window_id" 1
xdotool mousemove --window "$window_id" 270 48 mousedown 1
xdotool mousemove --window "$window_id" 716 48
"$test_directory/wait-tab-scroll" "$window_id" 0
xdotool mousemove --window "$window_id" 540 48 mouseup 1
wait_for_tab save-all-named.txt
xdotool mousemove --window "$window_id" 540 48 click 2
wait_for_tab save-all-scratch.txt
xdotool key --clearmodifiers ctrl+shift+t
wait_for_tab save-all-named.txt
xdotool mousemove --window "$window_id" 540 48 click 3
xdotool key --clearmodifiers Down Down Down Return
wait_for_tab save-all-named.txt
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Recently Closed Tabs'
xdotool key --clearmodifiers Return
xdotool type --clearmodifiers --delay 15 'save-all-scratch'
xdotool key --clearmodifiers Return
wait_for_tab save-all-scratch.txt
xdotool key --clearmodifiers ctrl+shift+t
wait_for_tab roundtrip.txt
xdotool mousemove --window "$window_id" 270 48 click 3
xdotool key --clearmodifiers Down Down Down Down Return
wait_for_tab Untitled
xdotool type --clearmodifiers --delay 15 'alpha beta'
xdotool key --clearmodifiers --repeat 20 --delay 5 ctrl+equal
click_sequence 372 124 2
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard alpha
xdotool key --clearmodifiers ctrl+0
click_sequence 386 124 2
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard beta
xdotool key --clearmodifiers ctrl+End Return
xdotool type --clearmodifiers --delay 15 'second'
xdotool mousemove --window "$window_id" 272 124 mousedown 1
xdotool mousemove --window "$window_id" 272 146 mouseup 1
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard $'alpha beta\nsecond'
xdotool key --clearmodifiers ctrl+Home ctrl+i ctrl+c
wait_for_clipboard 'alpha beta'
xdotool key --clearmodifiers ctrl+i ctrl+c
wait_for_clipboard $'alpha beta\nsecond'
xdotool key --clearmodifiers ctrl+Home ctrl+c
wait_for_clipboard_bytes $'alpha beta\n'
xdotool key --clearmodifiers ctrl+x ctrl+a ctrl+c
wait_for_clipboard second
# The next cut must publish its own copy of the same text.
printf 'last line cut sentinel' | xclip -selection clipboard -in
xdotool key --clearmodifiers ctrl+z ctrl+End ctrl+x
wait_for_clipboard_bytes second
xdotool key --clearmodifiers ctrl+a ctrl+c
wait_for_clipboard_bytes 'alpha beta'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'alpha beta\nsecond'
xdotool key --clearmodifiers ctrl+End ctrl+c
wait_for_clipboard second
xdotool key --clearmodifiers ctrl+Home Right Right ctrl+alt+v ctrl+a ctrl+c
wait_for_clipboard $'second\nalpha beta\nsecond'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'alpha beta\nsecond'
xdotool key --clearmodifiers ctrl+Home
xdotool type --clearmodifiers --delay 15 'zulu'
xdotool key --clearmodifiers Return ctrl+Home ctrl+i ctrl+i ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Sort Lines'
xdotool key --clearmodifiers Return ctrl+a ctrl+c
wait_for_clipboard $'alpha beta\nzulu\nsecond'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'zulu\nalpha beta\nsecond'
xdotool key --clearmodifiers ctrl+End Return
xdotool type --clearmodifiers --delay 15 'alpha beta'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Remove Duplicate Lines'
xdotool key --clearmodifiers Return ctrl+a ctrl+c
wait_for_clipboard $'zulu\nalpha beta\nsecond'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'zulu\nalpha beta\nsecond\nalpha beta'
xdotool key --clearmodifiers ctrl+Home End
xdotool type --clearmodifiers --delay 15 '  '
xdotool key --clearmodifiers Down End
xdotool type --clearmodifiers --delay 15 '  '
xdotool key --clearmodifiers ctrl+Home ctrl+i ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Trim Trailing Whitespace'
xdotool key --clearmodifiers Return ctrl+a ctrl+c
wait_for_clipboard $'zulu\nalpha beta  \nsecond\nalpha beta'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'zulu  \nalpha beta  \nsecond\nalpha beta'
xdotool key --clearmodifiers ctrl+Home Down Home
xdotool type --clearmodifiers --delay 15 '  '
xdotool key --clearmodifiers ctrl+Return
# One character is one undo step even if typing stalls between key events.
xdotool key --clearmodifiers b ctrl+a ctrl+c
wait_for_clipboard $'zulu  \n  alpha beta  \n  b\nsecond\nalpha beta'
xdotool key --clearmodifiers ctrl+z ctrl+z ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Newline Above'
xdotool key --clearmodifiers Return
xdotool type --clearmodifiers --delay 15 'above'
xdotool key --clearmodifiers ctrl+a ctrl+c
wait_for_clipboard $'zulu  \n  above\n  alpha beta  \nsecond\nalpha beta'
xdotool key --clearmodifiers ctrl+Home Right Right ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Delete to End of Line'
xdotool key --clearmodifiers Return ctrl+a ctrl+c
wait_for_clipboard $'zu\n  above\n  alpha beta  \nsecond\nalpha beta'
xdotool key --clearmodifiers ctrl+z ctrl+Home Down End Home ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Delete to Beginning of Line'
xdotool key --clearmodifiers Return ctrl+a ctrl+c
wait_for_clipboard $'zulu  \nabove\n  alpha beta  \nsecond\nalpha beta'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'zulu  \n  above\n  alpha beta  \nsecond\nalpha beta'
xdotool key --clearmodifiers ctrl+Home Right Right ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Transpose Characters'
xdotool key --clearmodifiers Return ctrl+a ctrl+c
wait_for_clipboard $'zluu  \n  above\n  alpha beta  \nsecond\nalpha beta'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'zulu  \n  above\n  alpha beta  \nsecond\nalpha beta'
xdotool key --clearmodifiers ctrl+Home shift+Right shift+Right ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Duplicate Selection'
xdotool key --clearmodifiers Return ctrl+a ctrl+c
wait_for_clipboard $'zuzulu  \n  above\n  alpha beta  \nsecond\nalpha beta'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'zulu  \n  above\n  alpha beta  \nsecond\nalpha beta'
xdotool key --clearmodifiers ctrl+Home Right Right Right shift+Left ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Cut to End of Line'
xdotool key --clearmodifiers Return
wait_for_clipboard 'lu  '
xdotool key --clearmodifiers ctrl+a ctrl+c
wait_for_clipboard $'zu\n  above\n  alpha beta  \nsecond\nalpha beta'
xdotool key --clearmodifiers ctrl+z ctrl+c
wait_for_clipboard 'l'
xdotool key --clearmodifiers ctrl+Home End ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Cut to End of Line'
xdotool key --clearmodifiers Return
wait_for_clipboard_bytes $'\n'
xdotool key --clearmodifiers ctrl+a ctrl+c
wait_for_clipboard $'zulu    above\n  alpha beta  \nsecond\nalpha beta'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'zulu  \n  above\n  alpha beta  \nsecond\nalpha beta'
xdotool key --clearmodifiers ctrl+Home ctrl+i ctrl+i ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Reverse Lines'
xdotool key --clearmodifiers Return ctrl+a ctrl+c
wait_for_clipboard $'  above\nzulu  \n  alpha beta  \nsecond\nalpha beta'
xdotool key --clearmodifiers ctrl+z ctrl+Home ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Sort Lines by Length'
xdotool key --clearmodifiers Return ctrl+a ctrl+c
wait_for_clipboard $'zulu  \nsecond\n  above\nalpha beta\n  alpha beta  '
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'zulu  \n  above\n  alpha beta  \nsecond\nalpha beta'
xdotool key --clearmodifiers ctrl+End Return
xdotool type --clearmodifiers --delay 15 'ALPHA BETA'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Sort Lines (Ignore Case)'
xdotool key --clearmodifiers Return ctrl+a ctrl+c
wait_for_clipboard $'  above\n  alpha beta  \nalpha beta\nALPHA BETA\nsecond\nzulu  '
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Remove Duplicate Lines (Ignore Case)'
xdotool key --clearmodifiers Return ctrl+a ctrl+c
wait_for_clipboard $'  above\n  alpha beta  \nalpha beta\nsecond\nzulu  '
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'  above\n  alpha beta  \nalpha beta\nALPHA BETA\nsecond\nzulu  '
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'zulu  \n  above\n  alpha beta  \nsecond\nalpha beta\nALPHA BETA'
xdotool key --clearmodifiers ctrl+End Return Tab Tab
xdotool type --clearmodifiers --delay 15 'converted'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Convert Indentation to Spaces'
xdotool key --clearmodifiers Return ctrl+a ctrl+c
wait_for_clipboard $'zulu  \n  above\n  alpha beta  \nsecond\nalpha beta\nALPHA BETA\n        converted'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Convert Indentation to Tabs'
xdotool key --clearmodifiers Return ctrl+a ctrl+c
wait_for_clipboard $'zulu  \n  above\n  alpha beta  \nsecond\nalpha beta\nALPHA BETA\n\t\tconverted'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'zulu  \n  above\n  alpha beta  \nsecond\nalpha beta\nALPHA BETA\n        converted'
xdotool key --clearmodifiers ctrl+End Home shift+End ctrl+c
wait_for_clipboard 'converted'
xdotool key --clearmodifiers ctrl+End Home shift+Home ctrl+c
wait_for_clipboard '        '
xdotool key --clearmodifiers ctrl+a
xdotool type --clearmodifiers --delay 15 'first'
xdotool key --clearmodifiers Return Return
xdotool type --clearmodifiers --delay 15 'second'
xdotool key --clearmodifiers Return Return
xdotool type --clearmodifiers --delay 15 'last'
xdotool key --clearmodifiers ctrl+Home ctrl+Down ctrl+shift+Down ctrl+c
wait_for_clipboard $'\nsecond'
xdotool key --clearmodifiers ctrl+a ctrl+c
wait_for_clipboard $'first\n\nsecond\n\nlast'
xdotool key --clearmodifiers ctrl+End ctrl+Up ctrl+shift+Up ctrl+c
wait_for_clipboard $'\nsecond'
xdotool key --clearmodifiers ctrl+a
xdotool type --clearmodifiers --delay 15 'camelCase__tail'
xdotool key --clearmodifiers ctrl+Home ctrl+alt+Right ctrl+alt+shift+Right ctrl+c
wait_for_clipboard 'Case'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Delete to Next Subword End'
xdotool key --clearmodifiers Return ctrl+a ctrl+c
wait_for_clipboard 'camel__tail'
xdotool key --clearmodifiers ctrl+z ctrl+End ctrl+alt+Left ctrl+alt+shift+Left ctrl+c
wait_for_clipboard '__'
xdotool key --clearmodifiers ctrl+a
xdotool type --clearmodifiers --delay 15 'prefix ([value]) suffix'
xdotool key --clearmodifiers ctrl+Home ctrl+Right Right Right Right ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Select Inside Delimiters'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'value'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Select Inside Delimiters'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard '[value]'
xdotool key --clearmodifiers ctrl+Home ctrl+Right Right Right Right ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Jump to Enclosing Bracket'
xdotool key --clearmodifiers Return shift+Right ctrl+c
wait_for_clipboard '['
xdotool key --clearmodifiers Left ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Jump to Enclosing Bracket'
xdotool key --clearmodifiers Return shift+Right ctrl+c
wait_for_clipboard '('
xdotool key --clearmodifiers ctrl+Home ctrl+Right Right Right Right ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Select Enclosing Brackets'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard '[value]'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Select Enclosing Brackets'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard '([value])'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Remove Enclosing Brackets'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard '[value]'
xdotool key --clearmodifiers ctrl+a ctrl+c
wait_for_clipboard 'prefix [value] suffix'
xdotool key --clearmodifiers ctrl+z ctrl+c
wait_for_clipboard '([value])'
xdotool key --clearmodifiers ctrl+a
xdotool type --clearmodifiers --delay 15 'prefix (["value"]) suffix'
xdotool key --clearmodifiers ctrl+Home
xdotool key --clearmodifiers --repeat 11 Right
for expected in '"value"' '["value"]' '(["value"])'; do
    xdotool key --clearmodifiers ctrl+shift+p
    xdotool type --clearmodifiers --delay 15 'Select Around Delimiters'
    xdotool key --clearmodifiers Return ctrl+c
    wait_for_clipboard "$expected"
done
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Undo Selection'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard '["value"]'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Redo Selection'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard '(["value"])'
xdotool key --clearmodifiers ctrl+a
xdotool type --clearmodifiers --delay 15 'value'
xdotool key --clearmodifiers ctrl+a quotedbl ctrl+c
wait_for_clipboard 'value'
xdotool key --clearmodifiers ctrl+a ctrl+c
wait_for_clipboard '"value"'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Remove Enclosing Delimiters'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'value'
xdotool key --clearmodifiers ctrl+z ctrl+c
wait_for_clipboard '"value"'
xdotool key --clearmodifiers ctrl+z ctrl+c
wait_for_clipboard 'value'
xdotool key --clearmodifiers ctrl+a
xdotool type --clearmodifiers --delay 15 'alpha beta alpha'
xdotool key --clearmodifiers ctrl+Home ctrl+shift+Right ctrl+e ctrl+g
xdotool type --clearmodifiers --delay 15 'changed'
xdotool key --clearmodifiers ctrl+a ctrl+c
wait_for_clipboard 'alpha beta changed'
xdotool key --clearmodifiers ctrl+Home ctrl+Right Right Right ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Select Word'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'beta'
xdotool key --clearmodifiers ctrl+a
xdotool type --clearmodifiers --delay 15 'apple lemon apple'
xdotool key --clearmodifiers ctrl+Home ctrl+f ctrl+a
xdotool type --clearmodifiers --delay 15 'lemon'
xdotool key --clearmodifiers Return ctrl+Home ctrl+alt+g ctrl+alt+g
xdotool type --clearmodifiers --delay 15 'picked'
xdotool key --clearmodifiers ctrl+a ctrl+c
wait_for_clipboard 'apple lemon picked'
xdotool key --clearmodifiers ctrl+g ctrl+c
wait_for_clipboard 'lemon'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Convert to Uppercase'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'LEMON'
xdotool key --clearmodifiers ctrl+Home ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Convert to Uppercase'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'APPLE'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Convert to Lowercase'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'apple'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard 'APPLE LEMON picked'
xdotool key --clearmodifiers ctrl+a
xdotool type --clearmodifiers --delay 15 'HTTPServer2Name'
xdotool key --clearmodifiers ctrl+Home ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Convert to Snake Case'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'http_server_2_name'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Convert to Pascal Case'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'HttpServer2Name'
xdotool key --clearmodifiers ctrl+z ctrl+c
wait_for_clipboard 'http_server_2_name'
xdotool key --clearmodifiers ctrl+a
xdotool type --clearmodifiers --delay 15 'MiXeD case'
xdotool key --clearmodifiers ctrl+a ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Convert to Opposite Case'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'mIxEd CASE'
xdotool key --clearmodifiers ctrl+z ctrl+c
wait_for_clipboard 'MiXeD case'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Toggle Case'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'mixed case'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Toggle Case'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'MIXED CASE'
xdotool key --clearmodifiers ctrl+z ctrl+z ctrl+c
wait_for_clipboard 'MiXeD case'
xdotool key --clearmodifiers ctrl+a
xdotool type --clearmodifiers --delay 15 '2026 "HELLO" WORLD'
xdotool key --clearmodifiers ctrl+a ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Convert to Title Case'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard '2026 "Hello" World'
xdotool key --clearmodifiers ctrl+z ctrl+c
wait_for_clipboard '2026 "HELLO" WORLD'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Convert to Sentence Case'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard '2026 "Hello" world'
xdotool key --clearmodifiers ctrl+z ctrl+c
wait_for_clipboard '2026 "HELLO" WORLD'
block_file="$test_directory/block.v"
printf 'value := 42\n' > "$block_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$block_file"
xdotool key --clearmodifiers Return
wait_for_tab block.v
xdotool key --clearmodifiers ctrl+Home shift+End ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Toggle Block Comment'
xdotool key --clearmodifiers Return ctrl+a ctrl+c
wait_for_clipboard '/* value := 42 */'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Toggle Block Comment'
xdotool key --clearmodifiers Return ctrl+a ctrl+c
wait_for_clipboard 'value := 42'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard '/* value := 42 */'
xdotool key --clearmodifiers ctrl+shift+z ctrl+Home End ctrl+bracketright ctrl+a ctrl+c
wait_for_clipboard $'\tvalue := 42'
xdotool key --clearmodifiers ctrl+Home End ctrl+bracketleft ctrl+a ctrl+c
wait_for_clipboard 'value := 42'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'\tvalue := 42'
xdotool key --clearmodifiers ctrl+shift+z
join_file="$test_directory/join-comments.rs"
printf '/// first\n  /// second\n' > "$join_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$join_file"
xdotool key --clearmodifiers Return
wait_for_tab join-comments.rs
xdotool key --clearmodifiers ctrl+Home ctrl+j ctrl+a ctrl+c
wait_for_clipboard '/// first second'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'/// first\n  /// second'
xdotool key --clearmodifiers ctrl+Home ctrl+shift+j ctrl+a ctrl+c
wait_for_clipboard '/// firstsecond'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'/// first\n  /// second'
xdotool key --clearmodifiers ctrl+Home ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Join Lines Without Spaces'
xdotool key --clearmodifiers Return ctrl+a ctrl+c
wait_for_clipboard '/// firstsecond'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'/// first\n  /// second'
xdotool key --clearmodifiers ctrl+End ctrl+shift+Home ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Copy File Location'
xdotool key --clearmodifiers Return
wait_for_clipboard "$join_file:1-2"
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Copy Caret Location'
xdotool key --clearmodifiers Return
wait_for_clipboard "$join_file:1:1"
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard $'/// first\n  /// second'
matching_file="$test_directory/match-indent.v"
printf 'before\n    here\n' > "$matching_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$matching_file"
xdotool key --clearmodifiers Return
wait_for_tab match-indent.v
xdotool key --clearmodifiers ctrl+Home Down End Home shift+End ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Paste with Matching Indentation'
paste_clipboard $'      café\r\n\t\tmore\r\n  \t\r\n      tail' Return
wait_for_tab 'match-indent.v *'
xdotool key --clearmodifiers ctrl+a ctrl+c
wait_for_clipboard $'before\n    café\n      more\n\n    tail'
xdotool key --clearmodifiers ctrl+z ctrl+c
wait_for_clipboard 'here'
xdotool key --clearmodifiers ctrl+Home Down End Home BackSpace ctrl+a ctrl+c
wait_for_clipboard $'before\nhere'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'before\n    here'
read_only_file="$test_directory/read-only.txt"
printf 'first\nsecond\n' > "$read_only_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$read_only_file"
xdotool key --clearmodifiers Return
wait_for_tab read-only.txt
xdotool key --clearmodifiers ctrl+End
paste_clipboard 'local edit' ctrl+v
wait_for_tab 'read-only.txt *'
# Leave the local edit on the undo stack and a newline on the redo stack.
xdotool key --clearmodifiers Return ctrl+z ctrl+a ctrl+c
wait_for_clipboard_bytes $'first\nsecond\nlocal edit'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Toggle Read-Only Mode'
xdotool key --clearmodifiers Return
xdotool key --clearmodifiers ctrl+Home shift+End ctrl+c
wait_for_clipboard_bytes 'first'
# Read the clipboard through the editor after Cut. Appending a period makes
# the prompt copy distinguishable from the original selection.
xdotool key --clearmodifiers ctrl+a ctrl+x ctrl+o ctrl+v period ctrl+a ctrl+c Escape
wait_for_clipboard_bytes 'first.'
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard_bytes $'first\nsecond\nlocal edit'
# Switch between two live selections before undoing the scratch edit.
xdotool key --clearmodifiers ctrl+Home Down Home shift+Right shift+Right ctrl+n
wait_for_tab Untitled
paste_clipboard 'editable scratch' ctrl+v
xdotool key --clearmodifiers ctrl+Home shift+Right shift+Right ctrl+c
wait_for_clipboard_bytes 'ed'
xdotool key --clearmodifiers ctrl+shift+Tab
wait_for_tab 'read-only.txt *'
xdotool key --clearmodifiers Delete ctrl+c
wait_for_clipboard_bytes 'se'
xdotool key --clearmodifiers ctrl+Tab
wait_for_tab Untitled
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard_bytes 'ed'
xdotool key --clearmodifiers ctrl+z ctrl+w
wait_for_tab 'read-only.txt *'
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard_bytes 'se'
printf 'X11 application: read-only mode and selections stay with their tabs\n'
# Copying a collapsed selection returns the whole line. Check a partial
# selection and the full buffer independently after each blocked operation.
for blocked_key in ctrl+v a Delete BackSpace ctrl+z ctrl+shift+z; do
    xdotool key --clearmodifiers ctrl+Home Down Home shift+Right shift+Right "$blocked_key" ctrl+c
    wait_for_clipboard_bytes 'se'
    xdotool key --clearmodifiers ctrl+a ctrl+c
    wait_for_clipboard_bytes $'first\nsecond\nlocal edit'
done
# In read-only mode Copy is the first enabled row. Clicking disabled Cut
# must keep the menu open and preserve the selection under the pointer.
xdotool key --clearmodifiers ctrl+Home shift+End
xdotool mousemove --window "$window_id" 300 118 click 3
xdotool mousemove --window "$window_id" 312 136 click 1
xdotool key --clearmodifiers Return
wait_for_clipboard_bytes 'first'
# Clicking disabled Paste must also leave Copy active. Down skips Paste
# and reaches Select All, so the next copy includes the unsaved edit.
xdotool mousemove --window "$window_id" 300 118 click 3
xdotool mousemove --window "$window_id" 312 192 click 1
xdotool key --clearmodifiers Down Return ctrl+c
wait_for_clipboard_bytes $'first\nsecond\nlocal edit'
printf 'X11 application: the read-only context menu skips Cut and Paste and keeps Copy and Select All available\n'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Toggle Read-Only Mode'
xdotool key --clearmodifiers Return ctrl+shift+z ctrl+a ctrl+c
wait_for_clipboard_bytes $'first\nsecond\nlocal edit\n'
xdotool key --clearmodifiers ctrl+z ctrl+z ctrl+a ctrl+c
wait_for_clipboard_bytes $'first\nsecond\n'
printf 'X11 application: read-only edits preserve selections, text, and undo and redo history\n'
uuid_file="$test_directory/uuid-insert.txt"
printf 'replace me\n' > "$uuid_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$uuid_file"
xdotool key --clearmodifiers Return
wait_for_tab uuid-insert.txt
for version in 4 7; do
    xdotool key --clearmodifiers ctrl+Home shift+End ctrl+shift+p
    xdotool type --clearmodifiers --delay 15 "Insert UUID v$version"
    xdotool key --clearmodifiers Return ctrl+a ctrl+c
    uuid_pattern="^[0-9a-f]{8}-[0-9a-f]{4}-${version}[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$"
    wait_for_clipboard_match "$uuid_pattern" >/dev/null
    xdotool key --clearmodifiers ctrl+z ctrl+c
    wait_for_clipboard 'replace me'
done
base64_file="$test_directory/base64.txt"
printf 'café\n8J+RqeKAjfCfkrs=\n' > "$base64_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$base64_file"
xdotool key --clearmodifiers Return
wait_for_tab base64.txt
xdotool key --clearmodifiers ctrl+Home ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Convert to Base64'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'Y2Fmw6k='
xdotool key --clearmodifiers ctrl+z ctrl+End Up End ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Convert from Base64'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard '👩‍💻'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'café\n8J+RqeKAjfCfkrs='
archive_file="$test_directory/archive café.tar.gz"
printf 'archive\n' > "$archive_file"
xdotool key --clearmodifiers ctrl+o
# Xvfb's default keymap can drop the accented character during synthetic
# typing. Paste the exact UTF-8 path before checking the filename command.
paste_clipboard "$archive_file" ctrl+v
xdotool key --clearmodifiers Return
wait_for_tab 'archive café.tar.gz'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Copy File Name Without Extension'
xdotool key --clearmodifiers Return
wait_for_clipboard 'archive café.tar'
hidden_file="$test_directory/.env"
printf 'text\n' > "$hidden_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$hidden_file"
xdotool key --clearmodifiers Return
wait_for_tab .env
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Copy File Name Without Extension'
xdotool key --clearmodifiers Return
wait_for_clipboard '.env'
final_newline_file="$test_directory/final-newline.txt"
newline_before=$'first\r\ncafé \t\r\n \t\r\n\r\n'
printf '%s' "$newline_before" > "$final_newline_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$final_newline_file"
xdotool key --clearmodifiers Return
wait_for_tab final-newline.txt
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Ensure Final Newline'
xdotool key --clearmodifiers Return ctrl+s
wait_for_file_bytes "$final_newline_file" $'first\r\ncafé\r\n'
xdotool key --clearmodifiers ctrl+z ctrl+s
wait_for_file_bytes "$final_newline_file" "$newline_before"
viewport_file="$test_directory/viewport.txt"
for line in $(seq 1 60); do printf 'row %02d\n' "$line"; done > "$viewport_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$viewport_file"
xdotool key --clearmodifiers Return
wait_for_tab viewport.txt
xdotool key --clearmodifiers ctrl+l
xdotool type --clearmodifiers --delay 15 '30:7'
xdotool key --clearmodifiers Return shift+Home ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Scroll Caret to Top'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'row 30'
xdotool mousemove --window "$window_id" 272 119 click 1
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard_bytes $'row 30\n'
gutter_file="$test_directory/gutter.txt"
printf 'abc\ndef\n' > "$gutter_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$gutter_file"
xdotool key --clearmodifiers Return
wait_for_tab gutter.txt
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Toggle Line Numbers'
xdotool key --clearmodifiers Return
xdotool mousemove --window "$window_id" 249 119 click 1
xdotool type --clearmodifiers 'X'
xdotool key --clearmodifiers ctrl+a ctrl+c
wait_for_clipboard $'Xabc\ndef'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'abc\ndef'
blank_lines_file="$test_directory/blank-lines.txt"
with_blank_lines=$'first\r\n\t \r\ncafé\r\n\r\nlast\r\n\r\n'
printf '%s' "$with_blank_lines" > "$blank_lines_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$blank_lines_file"
xdotool key --clearmodifiers Return
wait_for_tab blank-lines.txt
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Remove Blank Lines'
xdotool key --clearmodifiers Return ctrl+s
wait_for_file_bytes "$blank_lines_file" $'first\r\ncafé\r\nlast\r\n'
xdotool key --clearmodifiers ctrl+z ctrl+s
wait_for_file_bytes "$blank_lines_file" "$with_blank_lines"
bookmarks_file="$test_directory/bookmarks.txt"
printf 'one\ntwo\nthree\nfour\n' > "$bookmarks_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$bookmarks_file"
xdotool key --clearmodifiers Return
wait_for_tab bookmarks.txt
xdotool key --clearmodifiers ctrl+Home Down ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Toggle Bookmark'
xdotool key --clearmodifiers Return ctrl+End Up ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Toggle Bookmark'
xdotool key --clearmodifiers Return ctrl+Home Return ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Go to Next Bookmark'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'two'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Go to Previous Bookmark'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'four'
xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
wait_for_clipboard $'one\ntwo\nthree\nfour'
bookmark_list_file="$test_directory/picker-bookmarks.txt"
printf 'another file\nviolet\n' > "$bookmark_list_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$bookmark_list_file"
xdotool key --clearmodifiers Return
wait_for_tab picker-bookmarks.txt
xdotool key --clearmodifiers ctrl+Home Down ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Toggle Bookmark'
xdotool key --clearmodifiers Return ctrl+Tab ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'View Bookmarks'
xdotool key --clearmodifiers Return
xdotool type --clearmodifiers --delay 15 'violet'
xdotool key --clearmodifiers Return ctrl+c
wait_for_tab picker-bookmarks.txt
wait_for_clipboard 'violet'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Edit Bookmark Label'
xdotool key --clearmodifiers Return
paste_clipboard 'release-checkpoint' ctrl+v
xdotool key --clearmodifiers Return ctrl+Tab ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'View Bookmarks'
xdotool key --clearmodifiers Return
xdotool type --clearmodifiers --delay 15 'release-checkpoint'
xdotool key --clearmodifiers Return ctrl+c
wait_for_tab picker-bookmarks.txt
wait_for_clipboard 'violet'
xdotool key --clearmodifiers ctrl+l
xdotool type --clearmodifiers --delay 15 '1'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'another file'
xdotool key --clearmodifiers ctrl+alt+bracketleft ctrl+c
wait_for_clipboard 'violet'
xdotool key --clearmodifiers ctrl+alt+bracketright ctrl+c
wait_for_clipboard 'another file'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Save Location'
xdotool key --clearmodifiers Return Down ctrl+c
wait_for_clipboard 'violet'
xdotool key --clearmodifiers ctrl+alt+bracketleft ctrl+c
wait_for_clipboard 'another file'
xdotool key --clearmodifiers ctrl+alt+bracketright ctrl+c
wait_for_clipboard 'violet'
recent_file="$test_directory/opened-again.txt"
printf 'old contents\n' > "$recent_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$recent_file"
xdotool key --clearmodifiers Return
wait_for_tab opened-again.txt
xdotool key --clearmodifiers ctrl+w
wait_for_tab picker-bookmarks.txt
printf 'current contents\n' > "$recent_file"
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Recently Opened Files'
xdotool key --clearmodifiers Return
xdotool type --clearmodifiers --delay 15 'opened-again'
xdotool key --clearmodifiers Return ctrl+c
wait_for_tab opened-again.txt
wait_for_clipboard 'current contents'
landing_file="$test_directory/navigation-landing.txt"
printf 'landing contents\n' > "$landing_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$landing_file"
xdotool key --clearmodifiers Return
wait_for_tab navigation-landing.txt
xdotool key --clearmodifiers ctrl+shift+Tab
wait_for_tab opened-again.txt
xdotool key --clearmodifiers ctrl+w
wait_for_tab navigation-landing.txt
printf 'updated on disk\n' > "$recent_file"
xdotool key --clearmodifiers ctrl+alt+bracketleft ctrl+c
wait_for_tab opened-again.txt
wait_for_clipboard 'updated on disk'
xdotool key --clearmodifiers ctrl+alt+bracketright ctrl+c
wait_for_tab navigation-landing.txt
wait_for_clipboard 'landing contents'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Clear Navigation History'
xdotool key --clearmodifiers Return Escape ctrl+alt+bracketleft
wait_for_tab opened-again.txt
xdotool key --clearmodifiers ctrl+alt+bracketright
wait_for_tab navigation-landing.txt
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Clear Navigation History'
printf 'history-clear-check' | xclip -selection clipboard
xdotool key --clearmodifiers Return y ctrl+alt+bracketleft ctrl+c
wait_for_tab navigation-landing.txt
wait_for_clipboard 'landing contents'
xdotool key --clearmodifiers ctrl+alt+p ctrl+c
wait_for_tab opened-again.txt
wait_for_clipboard 'updated on disk'
xdotool key --clearmodifiers ctrl+alt+p ctrl+c
wait_for_tab navigation-landing.txt
wait_for_clipboard 'landing contents'
symbol_file="$test_directory/file-symbols.v"
printf 'fn first_target() {}\n// fn phantom() {}\nfn second_target() {}\nfn use_target() { second_target() }\n' > "$symbol_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$symbol_file"
xdotool key --clearmodifiers Return
wait_for_tab file-symbols.v
xdotool key --clearmodifiers ctrl+Home ctrl+shift+o
xdotool type --clearmodifiers --delay 15 'second'
xdotool key --clearmodifiers Return shift+End ctrl+c
wait_for_clipboard 'second_target() {}'
xdotool key --clearmodifiers ctrl+alt+bracketleft ctrl+c
wait_for_clipboard 'fn first_target() {}'
for expected in 'fn first_target() {}' 'fn second_target() {}'; do
    xdotool key --clearmodifiers ctrl+shift+p
    xdotool type --clearmodifiers --delay 15 'Go to Next Symbol'
    xdotool key --clearmodifiers Return ctrl+c
    wait_for_clipboard "$expected"
done
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Go to Previous Symbol'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'fn first_target() {}'
xdotool key --clearmodifiers ctrl+Home
xdotool type --clearmodifiers --delay 15 'first '
xdotool key --clearmodifiers ctrl+l
xdotool type --clearmodifiers --delay 15 '3:1'
xdotool key --clearmodifiers Return
xdotool type --clearmodifiers --delay 15 'second '
xdotool key --clearmodifiers ctrl+Home Down
for expected in 'second fn second_target() {}' 'first fn first_target() {}'; do
    xdotool key --clearmodifiers ctrl+shift+p
    xdotool type --clearmodifiers --delay 15 'Go to Previous Change'
    xdotool key --clearmodifiers Return ctrl+c
    wait_for_clipboard "$expected"
done
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Go to Next Change'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'second fn second_target() {}'
xdotool key --clearmodifiers ctrl+z ctrl+z
xdotool key --clearmodifiers ctrl+l
xdotool type --clearmodifiers --delay 15 '4:20'
xdotool key --clearmodifiers Return ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Go to Symbol Under Caret'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard 'fn second_target() {}'
xdotool key --clearmodifiers ctrl+alt+bracketleft ctrl+c
wait_for_clipboard 'fn use_target() { second_target() }'
selection_source="$test_directory/selected-reference.txt"
selection_target="$test_directory/guide notes.txt"
printf '"guide notes.txt:2:2"\nguide notes.txt:2-3\nSee (file://localhost%s/guide%%20notes.txt#L2-L3).\n' "$test_directory" > "$selection_source"
printf 'heading\nsecond line\nthird line\nlast line\n' > "$selection_target"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$selection_source"
xdotool key --clearmodifiers Return
wait_for_tab selected-reference.txt
xdotool key --clearmodifiers ctrl+Home shift+End ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Open Selected File'
xdotool key --clearmodifiers Return shift+End ctrl+c
wait_for_tab 'guide notes.txt'
wait_for_clipboard 'econd line'
xdotool key --clearmodifiers ctrl+alt+bracketleft ctrl+c
wait_for_tab selected-reference.txt
wait_for_clipboard '"guide notes.txt:2:2"'
xdotool key --clearmodifiers ctrl+Home Down Home shift+End ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Open Selected File'
xdotool key --clearmodifiers Return ctrl+c
wait_for_tab 'guide notes.txt'
wait_for_clipboard $'second line\nthird line'
xdotool key --clearmodifiers ctrl+alt+bracketleft
wait_for_tab selected-reference.txt
xdotool key --clearmodifiers ctrl+l
xdotool type --clearmodifiers --delay 15 '1:10'
xdotool key --clearmodifiers Return ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Open File at Caret'
xdotool key --clearmodifiers Return shift+End ctrl+c
wait_for_tab 'guide notes.txt'
wait_for_clipboard 'econd line'
xdotool key --clearmodifiers ctrl+alt+bracketleft
wait_for_tab selected-reference.txt
xdotool key --clearmodifiers ctrl+l
xdotool type --clearmodifiers --delay 15 '3:15'
xdotool key --clearmodifiers Return ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Open File at Caret'
xdotool key --clearmodifiers Return ctrl+c
wait_for_tab 'guide notes.txt'
wait_for_clipboard $'second line\nthird line'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Copy Local File Link'
xdotool key --clearmodifiers Return
wait_for_clipboard "file://$test_directory/guide%20notes.txt#L2-L3"
xdotool key --clearmodifiers ctrl+alt+bracketleft
wait_for_tab selected-reference.txt
xdotool key --clearmodifiers ctrl+o ctrl+v Return ctrl+c
wait_for_tab 'guide notes.txt'
wait_for_clipboard $'second line\nthird line'
menu_file="$test_directory/text-menu.txt"
printf 'café text\n' > "$menu_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$menu_file"
xdotool key --clearmodifiers Return
wait_for_tab text-menu.txt
xdotool key --clearmodifiers ctrl+Home shift+End
xdotool mousemove --window "$window_id" 322 118 click 3
xdotool mousemove --window "$window_id" 334 136 click 1
wait_for_tab 'text-menu.txt *'
wait_for_clipboard 'café text'
xdotool key --clearmodifiers ctrl+s
wait_for_file_bytes "$menu_file" $'\n'
xdotool key --clearmodifiers Menu Down Down Return
wait_for_tab 'text-menu.txt *'
xdotool key --clearmodifiers ctrl+s
wait_for_file_bytes "$menu_file" $'café text\n'
printf 'clipboard sentinel' | xclip -selection clipboard -in
# Send the physical F10 keycode because xdotool's keysym lookup can add Alt.
f10_keycode="$(python3 - <<'PY'
import ctypes

x11 = ctypes.CDLL('libX11.so.6')
x11.XOpenDisplay.argtypes = [ctypes.c_char_p]
x11.XOpenDisplay.restype = ctypes.c_void_p
x11.XKeysymToKeycode.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
x11.XKeysymToKeycode.restype = ctypes.c_ubyte
x11.XCloseDisplay.argtypes = [ctypes.c_void_p]
display = x11.XOpenDisplay(None)
assert display, 'Cannot open the X11 display'
keycode = x11.XKeysymToKeycode(display, 0xffc7)
x11.XCloseDisplay(display)
assert keycode, 'F10 is missing from the X11 keymap'
print(keycode)
PY
)"
xdotool key --clearmodifiers ctrl+Home shift+End "ctrl+shift+$f10_keycode" Down Return
wait_for_clipboard 'café text'
drag_directory="$test_directory/drag-open"
mkdir "$drag_directory"
drag_file="$drag_directory/text-drag.txt"
drag_original=$'café move\nsecond\n'
drag_selection='café move'
printf '%s' "$drag_original" > "$drag_file"
xdotool key --clearmodifiers ctrl+shift+e ctrl+o
xdotool type --clearmodifiers --delay 15 "$drag_file"
xdotool key --clearmodifiers Return
wait_for_tab text-drag.txt
xdotool key --clearmodifiers ctrl+0 ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Toggle Read-Only Mode'
xdotool key --clearmodifiers Return
# Start inside the selection, just like the writable drags below. Read-only
# drags select through the end of line two instead of moving or copying text.
for drag_mode in move copy; do
    xdotool key --clearmodifiers ctrl+Home shift+End ctrl+c
    wait_for_clipboard_bytes 'café move'
    xdotool mousemove --window "$window_id" 322 118 mousedown 1
    if [[ "$drag_mode" == copy ]]; then xdotool keydown Control_L; fi
    xdotool mousemove --window "$window_id" 500 146 mouseup 1
    if [[ "$drag_mode" == copy ]]; then xdotool keyup Control_L; fi
    xdotool key --clearmodifiers ctrl+c
    wait_for_clipboard_match $'^[^\n]+\nsecond$' >/dev/null
    xdotool key --clearmodifiers ctrl+a ctrl+c
    wait_for_clipboard_bytes $'café move\nsecond\n'
done
printf 'X11 application: read-only drag and Ctrl-drag select across lines without editing text\n'
xdotool key --clearmodifiers ctrl+shift+p
xdotool type --clearmodifiers --delay 15 'Toggle Read-Only Mode'
xdotool key --clearmodifiers Return
# Below the six-pixel threshold a click collapses the selection, so Copy
# includes the line break. A drag within the source keeps the selection.
for distance in 5 6; do
    xdotool key --clearmodifiers ctrl+Home shift+End
    # Move away first so X11 cannot group the presses as a double-click.
    xdotool mousemove --window "$window_id" 500 146 mousemove --window "$window_id" 322 118
    xdotool mousedown 1 mousemove_relative -- "$distance" 0 mouseup 1
    xdotool key --clearmodifiers ctrl+c
    if [[ "$distance" == 5 ]]; then
        wait_for_clipboard_bytes $'café move\n'
    else
        wait_for_clipboard_bytes 'café move'
    fi
    xdotool key --clearmodifiers ctrl+a ctrl+c
    wait_for_clipboard_bytes $'café move\nsecond\n'
done
printf 'X11 application: five pixels collapse the selection and six start a text drag\n'
# Leave one edit available to Redo. Each canceled drag must preserve it
# along with the selected text, even after the mouse button is released.
xdotool key --clearmodifiers ctrl+End x ctrl+z
for cancel_drag in escape escape_copy tab_bar tab_bar_copy source_start source source_end \
    resize resize_copy focus focus_copy; do
    xdotool key --clearmodifiers ctrl+Home shift+End
    xdotool mousemove --window "$window_id" 322 118 mousedown 1
    if [[ "$cancel_drag" == *_copy ]]; then xdotool keydown Control_L; fi
    xdotool mousemove --window "$window_id" 300 146
    case "$cancel_drag" in
        escape|escape_copy) xdotool key Escape ;;
        tab_bar|tab_bar_copy) xdotool mousemove --window "$window_id" 300 48 ;;
        source_start) xdotool mousemove --window "$window_id" 300 118 ;;
        source) xdotool mousemove --window "$window_id" 314 118 ;;
        source_end) xdotool mousemove --window "$window_id" 500 118 ;;
        # Resize with the button held over a valid target, then restore
        # the original dimensions during the Ctrl-drag.
        resize) resize_window 800 520 ;;
        resize_copy) resize_window 760 500 ;;
        # X11 window ID 0 (None) removes keyboard focus without moving
        # the pointer away from the valid drop target.
        focus|focus_copy) xdotool windowfocus --sync 0 ;;
    esac
    xdotool mouseup 1
    if [[ "$cancel_drag" == focus* ]]; then xdotool windowfocus --sync "$window_id"; fi
    if [[ "$cancel_drag" == *_copy ]]; then xdotool keyup Control_L; fi
    xdotool key --clearmodifiers ctrl+c
    wait_for_clipboard_bytes "$drag_selection"
    xdotool key --clearmodifiers ctrl+a ctrl+c
    wait_for_clipboard_bytes "$drag_original"
    xdotool key --clearmodifiers ctrl+shift+z ctrl+a ctrl+c
    wait_for_clipboard_bytes "${drag_original}x"
    xdotool key --clearmodifiers ctrl+z
done
printf 'X11 application: canceled moves and copies preserve the selection, text, and pending Redo\n'
check_drag_history() {
    local dropped_text="$1" extend="$2" extended_drop="$3" extended_source="$4" step
    wait_for_tab "${drag_file##*/} *"
    # The source and copy have identical text. Extend from the active end
    # to verify which occurrence is selected and which way it faces.
    for step in drop redo; do
        if [[ "$step" == redo ]]; then xdotool key --clearmodifiers ctrl+shift+z; fi
        xdotool key --clearmodifiers ctrl+s ctrl+c
        wait_for_file_bytes "$drag_file" "$dropped_text"
        wait_for_clipboard_bytes "$drag_selection"
        xdotool key --clearmodifiers "$extend" ctrl+c
        wait_for_clipboard_bytes "$extended_drop"
        xdotool key --clearmodifiers ctrl+z ctrl+s ctrl+c
        wait_for_file_bytes "$drag_file" "$drag_original"
        wait_for_clipboard_bytes "$drag_selection"
        xdotool key --clearmodifiers shift+Right ctrl+c
        wait_for_clipboard_bytes "$extended_source"
    done
}
xdotool key --clearmodifiers ctrl+Home shift+End
xdotool mousemove --window "$window_id" 322 118 mousedown 1 mousemove --window "$window_id" 300 146 mouseup 1
check_drag_history $'\ncafé movesecond\n' shift+Right 'café moves' $'café move\n'
# Select backwards so the copied caret should land at the start of line two.
xdotool key --clearmodifiers ctrl+Home End shift+Home
xdotool mousemove --window "$window_id" 322 118 mousedown 1 keydown Control_L
xdotool mousemove --window "$window_id" 300 146 mouseup 1 keyup Control_L
check_drag_history $'café move\ncafé movesecond\n' shift+Left $'\ncafé move' 'afé move'
printf 'X11 application: Undo and Redo restore the position and direction of moved and copied selections\n'
# Ctrl permits the same three drops that are ignored for moves. At the
# edges only the extended selection distinguishes the two copies.
for target_x in 300 314 500; do
    xdotool key --clearmodifiers ctrl+Home shift+End
    xdotool mousemove --window "$window_id" 340 118 mousedown 1 keydown Control_L
    xdotool mousemove --window "$window_id" "$target_x" 118 mouseup 1 keyup Control_L
    case "$target_x" in
        300) check_drag_history $'café movecafé move\nsecond\n' shift+Right 'café movec' $'café move\n' ;;
        314) check_drag_history $'ccafé moveafé move\nsecond\n' shift+Right 'café movea' $'café move\n' ;;
        500) check_drag_history $'café movecafé move\nsecond\n' shift+Right $'café move\n' $'café move\n' ;;
    esac
done
printf 'X11 application: Ctrl-drag copies inside the selection and at both edges\n'
# Drop before the source and change Ctrl after the last mouse motion.
# The button release must decide whether to move or copy the selection.
drag_selection='second'
xdotool key --clearmodifiers ctrl+Home Down shift+End
xdotool mousemove --window "$window_id" 322 146 mousedown 1 keydown Control_L
xdotool mousemove --window "$window_id" 300 118 keyup Control_L mouseup 1
check_drag_history $'secondcafé move\n\n' shift+Right 'secondc' $'second\n'
xdotool key --clearmodifiers ctrl+Home Down shift+End
xdotool mousemove --window "$window_id" 322 146 mousedown 1
xdotool mousemove --window "$window_id" 300 118 keydown Control_L mouseup 1 keyup Control_L
check_drag_history $'secondcafé move\nsecond\n' shift+Right 'secondc' $'second\n'
printf 'X11 application: Ctrl at mouse release chooses move or copy when dropping before the source\n'
# A single glyph puts the selected line break just inside the next cell.
# Clipboard selections use LF while the saved document must retain CRLF.
drag_file="$test_directory/drag-break.txt"
drag_original=$'a\r\nsecond\r\nlast\r\n'
drag_selection=$'\n'
printf '%s' "$drag_original" > "$drag_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$drag_file"
xdotool key --clearmodifiers Return
wait_for_tab drag-break.txt
# Switch tabs while holding the mouse over a valid drop target in both
# documents. Releasing must leave each tab's own selection intact.
check_tab_switch_drag() {
    local drag_mode="$1" release_tab="$2"
    xdotool key --clearmodifiers ctrl+Home Down shift+End ctrl+shift+Tab
    wait_for_tab text-drag.txt
    xdotool key --clearmodifiers ctrl+Home shift+End
    xdotool mousemove --window "$window_id" 322 118 mousedown 1
    if [[ "$drag_mode" == copy ]]; then xdotool keydown Control_L; fi
    xdotool mousemove --window "$window_id" 300 170
    if [[ "$drag_mode" == copy ]]; then
        xdotool key Tab
    else
        xdotool key ctrl+Tab
    fi
    wait_for_tab drag-break.txt
    if [[ "$release_tab" == source ]]; then
        # Reactivating the unchanged source and moving again must not
        # revive the drag, even though its original selection still matches.
        xdotool key --clearmodifiers ctrl+shift+Tab
        wait_for_tab text-drag.txt
        xdotool mousemove --window "$window_id" 314 146
    fi
    xdotool mouseup 1
    if [[ "$drag_mode" == copy ]]; then xdotool keyup Control_L; fi
    if [[ "$release_tab" == source ]]; then
        xdotool key --clearmodifiers ctrl+Tab
        wait_for_tab drag-break.txt
    fi
    xdotool key --clearmodifiers ctrl+c
    wait_for_clipboard_bytes 'second'
    xdotool key --clearmodifiers ctrl+a ctrl+c
    wait_for_clipboard_bytes $'a\nsecond\nlast\n'
    xdotool key --clearmodifiers ctrl+shift+Tab
    wait_for_tab text-drag.txt
    xdotool key --clearmodifiers ctrl+c
    wait_for_clipboard_bytes 'café move'
    xdotool key --clearmodifiers ctrl+a ctrl+c
    wait_for_clipboard_bytes $'café move\nsecond\n'
    xdotool key --clearmodifiers ctrl+Tab
    wait_for_tab drag-break.txt
}
for drag_mode in move copy; do
    check_tab_switch_drag "$drag_mode" other
    check_tab_switch_drag "$drag_mode" source
done
printf 'X11 application: switching tabs during a move or copy preserves both selections and documents\n'
drag_selected_text() {
    local mode="$1" from_x="$2" from_y="$3" to_x="$4" to_y="$5"
    xdotool mousemove --window "$window_id" "$from_x" "$from_y" mousedown 1
    if [[ "$mode" == copy ]]; then xdotool keydown Control_L; fi
    xdotool mousemove --window "$window_id" "$to_x" "$to_y" mouseup 1
    if [[ "$mode" == copy ]]; then xdotool keyup Control_L; fi
}
for drag_mode in move copy; do
    xdotool key --clearmodifiers ctrl+Home End shift+Right
    drag_selected_text "$drag_mode" 314 118 300 170
    if [[ "$drag_mode" == copy ]]; then
        dropped_bytes=$'a\r\nsecond\r\n\r\nlast\r\n'
    else
        dropped_bytes=$'asecond\r\n\r\nlast\r\n'
    fi
    check_drag_history "$dropped_bytes" shift+Right $'\nl' $'\ns'
done
printf 'X11 application: moving and copying a line break preserve CRLF and selection history\n'
# Select backwards from la|st to sec|ond. Moving the selection joins the
# remaining fragments, and dropping after "a" splits the first line.
drag_selection=$'ond\nla'
for drag_mode in move copy; do
    xdotool key --clearmodifiers ctrl+Home Down Down Right Right shift+Home shift+Left shift+Left shift+Left shift+Left
    drag_selected_text "$drag_mode" 300 170 314 118
    if [[ "$drag_mode" == copy ]]; then
        dropped_bytes=$'aond\r\nla\r\nsecond\r\nlast\r\n'
    else
        dropped_bytes=$'aond\r\nla\r\nsecst\r\n'
    fi
    check_drag_history "$dropped_bytes" shift+Left $'aond\nla' $'nd\nla'
done
printf 'X11 application: multiline moves and copies preserve CRLF and backward selection history\n'
# Drop after the "l" in "last". Removing the source shifts the drop
# from the third line to the second, while copying keeps it on the third.
drag_selection=$'a\nsec'
for drag_mode in move copy; do
    xdotool key --clearmodifiers ctrl+Home shift+End shift+Right shift+Right shift+Right shift+Right
    drag_selected_text "$drag_mode" 300 146 314 170
    if [[ "$drag_mode" == copy ]]; then
        dropped_bytes=$'a\r\nsecond\r\nla\r\nsecast\r\n'
    else
        dropped_bytes=$'ond\r\nla\r\nsecast\r\n'
    fi
    check_drag_history "$dropped_bytes" shift+Right $'a\nseca' $'a\nseco'
done
printf 'X11 application: forward multiline drops after the source preserve CRLF and selection history\n'
# Drop onto the empty final line. Select backwards so Shift+Left can
# distinguish the preceding newline at EOF from the "s" at the source.
drag_selection='econd'
for drag_mode in move copy; do
    xdotool key --clearmodifiers ctrl+Home Down End shift+Home shift+Right
    drag_selected_text "$drag_mode" 340 146 300 192
    if [[ "$drag_mode" == copy ]]; then
        dropped_bytes=$'a\r\nsecond\r\nlast\r\necond'
    else
        dropped_bytes=$'a\r\ns\r\nlast\r\necond'
    fi
    check_drag_history "$dropped_bytes" shift+Left $'\necond' 'cond'
done
printf 'X11 application: drops on the empty final line restore the trailing CRLF on Undo\n'
# Select back from EOF through the last two letters and drop after the
# "s" in "second". Only a move should remove the final line break.
drag_selection=$'st\n'
for drag_mode in move copy; do
    xdotool key --clearmodifiers ctrl+End shift+Left shift+Left shift+Left
    drag_selected_text "$drag_mode" 332 170 314 146
    if [[ "$drag_mode" == copy ]]; then
        dropped_bytes=$'a\r\nsst\r\necond\r\nlast\r\n'
    else
        dropped_bytes=$'a\r\nsst\r\necond\r\nla'
    fi
    check_drag_history "$dropped_bytes" shift+Left $'sst\n' $'t\n'
done
printf 'X11 application: moving or copying the final line break preserves selection history and CRLF encoding\n'
request_close_during_drag() {
    local drag_mode="$1"
    xdotool key --clearmodifiers ctrl+Home Down shift+End
    xdotool mousemove --window "$window_id" 322 146 mousedown 1
    if [[ "$drag_mode" == copy ]]; then xdotool keydown Control_L; fi
    xdotool mousemove --window "$window_id" 300 170
    if [[ "$drag_mode" == copy ]]; then
        xdotool key w
    else
        xdotool key ctrl+w
    fi
}
# Release over the document while the save prompt is open. Canceling
# must leave the unsaved edit as the only new step in the undo history.
for drag_mode in move copy; do
    xdotool key --clearmodifiers ctrl+End x
    wait_for_tab 'drag-break.txt *'
    request_close_during_drag "$drag_mode"
    xdotool mouseup 1
    if [[ "$drag_mode" == copy ]]; then xdotool keyup Control_L; fi
    xdotool key --clearmodifiers c ctrl+c
    wait_for_clipboard_bytes 'second'
    xdotool key --clearmodifiers ctrl+a ctrl+c
    wait_for_clipboard_bytes $'a\nsecond\nlast\nx'
    wait_for_file_bytes "$drag_file" "$drag_original"
    xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
    wait_for_clipboard_bytes $'a\nsecond\nlast\n'
done
printf 'X11 application: canceling close during a drag preserves unsaved text, selection, and undo history\n'
xdotool key --clearmodifiers ctrl+w
wait_for_tab text-drag.txt
# Both selections span bytes 2..8. Closing the drag source must cancel
# the drop even when the newly active tab has the same selection range.
check_drag_source_close() {
    local drag_mode="$1" choice="$2" expected="$drag_original"
    local disk_change="${3:-unchanged}" selection='second' next_char=$'\n'
    xdotool key --clearmodifiers ctrl+Home Right Right shift+End shift+Left shift+Left ctrl+shift+t
    wait_for_tab drag-break.txt
    if [[ "$choice" != clean ]]; then
        xdotool key --clearmodifiers ctrl+End x
        wait_for_tab 'drag-break.txt *'
    fi
    request_close_during_drag "$drag_mode"
    # Resolve the prompt while the mouse is still down. Only the edit
    # made before the drag should reach disk when saving.
    case "$choice" in
        save)
            xdotool key --clearmodifiers s
            expected+=x
            ;;
        discard) xdotool key --clearmodifiers d ;;
    esac
    wait_for_tab text-drag.txt
    xdotool mouseup 1
    if [[ "$drag_mode" == copy ]]; then xdotool keyup Control_L; fi
    xdotool key --clearmodifiers ctrl+c
    wait_for_clipboard_bytes 'fé mo'
    xdotool key --clearmodifiers ctrl+a ctrl+c
    wait_for_clipboard_bytes $'café move\nsecond\n'
    wait_for_file_bytes "$drag_file" "$expected"
    # Restore the saved row and six scalar columns against the new file.
    # A trailing CRLF keeps an empty second row even after its text is gone.
    case "$disk_change" in
        shorter)
            expected=$'prefix\r\né🙂界\r\nlast\r\n'
            selection='é🙂界'
            ;;
        longer)
            expected=$'prefix\r\né🙂界abcDEF\r\nlast\r\n'
            selection='é🙂界abc'
            next_char='D'
            ;;
        single_line)
            expected='é🙂界abcDEF'
            selection='é🙂界abc'
            next_char='D'
            ;;
        empty_final_line)
            expected=$'é🙂界abcDEF\r\n'
            selection=''
            ;;
        empty_file) expected='' ;;
    esac
    if [[ "$disk_change" != unchanged ]]; then printf '%s' "$expected" > "$drag_file"; fi
    xdotool key --clearmodifiers ctrl+shift+t
    wait_for_tab drag-break.txt
    if [[ -z "$expected" ]]; then
        # An empty buffer has nothing to copy. Save the first edit and
        # each history step so stale text or a stray newline is visible.
        xdotool key --clearmodifiers x ctrl+s
        wait_for_file_bytes "$drag_file" 'x'
        xdotool key --clearmodifiers ctrl+z ctrl+s
        wait_for_file_bytes "$drag_file" ''
        xdotool key --clearmodifiers ctrl+shift+z ctrl+s
        wait_for_file_bytes "$drag_file" 'x'
        xdotool key --clearmodifiers ctrl+z ctrl+s
        wait_for_file_bytes "$drag_file" ''
    else
        if [[ -z "$selection" ]]; then
            # Copy with no selection copies a line. Extend back from EOF to
            # verify the restored caret sits just after the line break.
            xdotool key --clearmodifiers shift+Left ctrl+c
            wait_for_clipboard_bytes $'\n'
        else
            xdotool key --clearmodifiers ctrl+c
            wait_for_clipboard_bytes "$selection"
            xdotool key --clearmodifiers shift+Right ctrl+c
            wait_for_clipboard_bytes "$selection$next_char"
        fi
        xdotool key --clearmodifiers ctrl+a ctrl+c
        wait_for_clipboard_bytes "${expected//$'\r\n'/$'\n'}"
    fi
    xdotool key --clearmodifiers ctrl+w
    wait_for_tab text-drag.txt
    if [[ "$expected" != "$drag_original" ]]; then printf '%s' "$drag_original" > "$drag_file"; fi
}
for drag_mode in move copy; do
    check_drag_source_close "$drag_mode" clean
    check_drag_source_close "$drag_mode" discard
    check_drag_source_close "$drag_mode" save
    check_drag_source_close "$drag_mode" clean shorter
    check_drag_source_close "$drag_mode" clean longer
    check_drag_source_close "$drag_mode" clean single_line
    check_drag_source_close "$drag_mode" clean empty_final_line
    check_drag_source_close "$drag_mode" clean empty_file
done
printf 'X11 application: closing a drag source preserves the next tab and reopening restores selection and disk contents\n'
# Keep a known selection in the previous closed tab. Reopening
# should consume only the most recent entry, even after its file is restored.
check_drag_reopen_history() {
    local drag_mode="$1" replacement="$2" source_file="$test_directory/drag-reopen.txt"
    printf '%s' "$drag_original" > "$source_file"
    xdotool key --clearmodifiers ctrl+shift+t
    wait_for_tab drag-break.txt
    xdotool key --clearmodifiers ctrl+Home Down Down shift+End ctrl+w
    wait_for_tab text-drag.txt
    xdotool key --clearmodifiers ctrl+Home shift+End ctrl+o
    xdotool type --clearmodifiers --delay 15 "$source_file"
    xdotool key --clearmodifiers Return
    wait_for_tab drag-reopen.txt
    request_close_during_drag "$drag_mode"
    wait_for_tab text-drag.txt
    xdotool mouseup 1
    if [[ "$drag_mode" == copy ]]; then xdotool keyup Control_L; fi
    mv "$source_file" "$source_file.original"
    case "$replacement" in
        missing) ;;
        dangling|loop)
            local link_target=missing-drag-target.txt
            if [[ "$replacement" == loop ]]; then link_target=drag-reopen.txt; fi
            ln -s "$link_target" "$source_file"
            ;;
        directory)
            mkdir "$source_file"
            printf 'keep' > "$source_file/marker"
            ;;
        # A blocking read would stall the editor because there is no writer.
        fifo) mkfifo "$source_file" ;;
        symlink|hardlink)
            if [[ "$replacement" == symlink ]]; then
                ln -s drag-open/text-drag.txt "$source_file"
            else
                ln "$drag_directory/text-drag.txt" "$source_file"
            fi
            # Switch away from the dirty target so a failed reopen cannot pass.
            xdotool key --clearmodifiers ctrl+End x ctrl+Home shift+End ctrl+n
            wait_for_tab Untitled
            ;;
        *) cp "$replacement" "$source_file" ;;
    esac
    xdotool key --clearmodifiers ctrl+shift+t ctrl+c
    wait_for_clipboard_bytes 'café move'
    wait_for_tab text-drag.txt
    case "$replacement" in
        missing) [[ ! -e "$source_file" ]] ;;
        dangling|loop)
            [[ "$(readlink "$source_file")" == "$link_target" ]]
            [[ ! -e "$source_file" ]]
            unlink "$source_file"
            ;;
        directory)
            wait_for_file_bytes "$source_file/marker" 'keep'
            rm "$source_file/marker"
            rmdir "$source_file"
            ;;
        fifo) [[ -p "$source_file" ]] ;;
        symlink|hardlink)
            [[ "$source_file" -ef "$drag_directory/text-drag.txt" ]]
            if [[ "$replacement" == symlink ]]; then
                [[ "$(readlink "$source_file")" == drag-open/text-drag.txt ]]
            else
                [[ ! -L "$source_file" ]]
            fi
            wait_for_tab 'text-drag.txt *'
            xdotool key --clearmodifiers ctrl+a ctrl+c
            wait_for_clipboard_bytes $'café move\nsecond\nx'
            wait_for_file_bytes "$source_file" $'café move\nsecond\n'
            xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
            wait_for_clipboard_bytes $'café move\nsecond\n'
            xdotool key --clearmodifiers ctrl+Tab
            wait_for_tab Untitled
            xdotool key --clearmodifiers ctrl+w
            wait_for_tab text-drag.txt
            ;;
        *) cmp "$replacement" "$source_file" ;;
    esac
    mv "$source_file.original" "$source_file"
    xdotool key --clearmodifiers ctrl+shift+t
    wait_for_tab drag-break.txt
    xdotool key --clearmodifiers ctrl+c
    wait_for_clipboard_bytes 'last'
    xdotool key --clearmodifiers ctrl+w
    wait_for_tab text-drag.txt
}
# Keep binary fixtures in files because shell variables cannot hold NUL.
printf 'before\xffafter' > "$test_directory/invalid-utf8"
printf 'before\0after' > "$test_directory/embedded-nul"
for drag_mode in move copy; do
    check_drag_reopen_history "$drag_mode" missing
    check_drag_reopen_history "$drag_mode" dangling
    check_drag_reopen_history "$drag_mode" loop
    check_drag_reopen_history "$drag_mode" directory
    check_drag_reopen_history "$drag_mode" fifo
    check_drag_reopen_history "$drag_mode" symlink
    check_drag_reopen_history "$drag_mode" hardlink
    check_drag_reopen_history "$drag_mode" "$test_directory/invalid-utf8"
    check_drag_reopen_history "$drag_mode" "$test_directory/embedded-nul"
done
printf 'X11 application: reopening replaced drag sources preserves the selection and previous closed tab\n'
# Matching disk bytes alone must not cause the editor to reuse a dirty tab.
check_independent_drag_reopen() {
    local drag_mode="$1" path_kind="$2" open_file="$drag_directory/text-drag.txt"
    xdotool key --clearmodifiers ctrl+shift+t
    wait_for_tab drag-break.txt
    request_close_during_drag "$drag_mode"
    wait_for_tab text-drag.txt
    xdotool mouseup 1
    if [[ "$drag_mode" == copy ]]; then xdotool keyup Control_L; fi
    cp "$open_file" "$drag_file"
    xdotool key --clearmodifiers ctrl+End x ctrl+Home shift+End
    wait_for_tab 'text-drag.txt *'
    if [[ "$path_kind" == replaced ]]; then
        # A new symlink at the dirty tab's path must not redirect its buffer.
        mv "$open_file" "$open_file.original"
        ln -s ../drag-break.txt "$open_file"
        [[ "$open_file" -ef "$drag_file" ]]
    elif [[ "$path_kind" == parent ]]; then
        # Only the ancestor is a symlink. The leaf is a hard link to the source.
        mkdir "$test_directory/drag-alias"
        ln "$drag_file" "$test_directory/drag-alias/text-drag.txt"
        mv "$drag_directory" "$drag_directory.original"
        ln -s drag-alias "$drag_directory"
        [[ ! -L "$open_file" ]]
        [[ "$open_file" -ef "$drag_file" ]]
    fi
    xdotool key --clearmodifiers ctrl+shift+t
    wait_for_tab drag-break.txt
    xdotool key --clearmodifiers ctrl+c
    wait_for_clipboard_bytes 'second'
    xdotool key --clearmodifiers y ctrl+s
    wait_for_file_bytes "$drag_file" $'café move\ny\n'
    if [[ "$path_kind" == replaced ]]; then
        [[ "$(readlink "$open_file")" == ../drag-break.txt ]]
        mv "$open_file.original" "$open_file"
    elif [[ "$path_kind" == parent ]]; then
        [[ "$(readlink "$drag_directory")" == drag-alias ]]
        unlink "$drag_directory"
        mv "$drag_directory.original" "$drag_directory"
        rm "$test_directory/drag-alias/text-drag.txt"
        rmdir "$test_directory/drag-alias"
    fi
    wait_for_file_bytes "$open_file" $'café move\nsecond\n'
    xdotool key --clearmodifiers ctrl+w
    wait_for_tab 'text-drag.txt *'
    xdotool key --clearmodifiers ctrl+c
    wait_for_clipboard_bytes 'café move'
    xdotool key --clearmodifiers ctrl+a ctrl+c
    wait_for_clipboard_bytes $'café move\nsecond\nx'
    xdotool key --clearmodifiers ctrl+z ctrl+a ctrl+c
    wait_for_clipboard_bytes $'café move\nsecond\n'
    printf '%s' "$drag_original" > "$drag_file"
}
for drag_mode in move copy; do
    check_independent_drag_reopen "$drag_mode" regular
    check_independent_drag_reopen "$drag_mode" replaced
    check_independent_drag_reopen "$drag_mode" parent
done
printf 'X11 application: reopening a drag source with identical disk contents keeps edits and saves independent\n'
# Reopening resolves a new target once. Retargeting the link afterwards
# must not redirect Save or the next reopen to a different file.
check_drag_reopen_target() {
    local drag_mode="$1" source_file="$test_directory/drag-link.txt"
    local target="drag-target-$drag_mode-$2.txt" expected=$'xfirst\nsecond\n'
    printf '%s' "$drag_original" > "$source_file"
    printf 'first\nsecond\n' > "$test_directory/$target"
    if [[ "$2" == closed ]]; then
        # Save a selection distinct from the drag source's second line.
        xdotool key --clearmodifiers ctrl+o
        xdotool type --clearmodifiers --delay 15 "$test_directory/$target"
        xdotool key --clearmodifiers Return
        wait_for_tab "$target"
        xdotool key --clearmodifiers Right shift+Right shift+Right shift+Right ctrl+w
        wait_for_tab text-drag.txt
        expected=$'fxt\nsecond\n'
    fi
    xdotool key --clearmodifiers ctrl+o
    xdotool type --clearmodifiers --delay 15 "$source_file"
    xdotool key --clearmodifiers Return
    wait_for_tab drag-link.txt
    request_close_during_drag "$drag_mode"
    wait_for_tab text-drag.txt
    xdotool mouseup 1
    if [[ "$drag_mode" == copy ]]; then xdotool keyup Control_L; fi
    mv "$source_file" "$source_file.original"
    ln -s "$target" "$source_file"
    xdotool key --clearmodifiers ctrl+shift+t
    wait_for_tab "$target"
    [[ "$(readlink "$source_file")" == "$target" ]]
    ln -sfn drag-link.txt.original "$source_file"
    if [[ "$2" == closed ]]; then
        xdotool key --clearmodifiers ctrl+c
        wait_for_clipboard_bytes 'irs'
    fi
    xdotool key --clearmodifiers x ctrl+s
    wait_for_file_bytes "$test_directory/$target" "$expected"
    [[ "$(readlink "$source_file")" == drag-link.txt.original ]]
    wait_for_file_bytes "$source_file.original" "$drag_original"
    xdotool key --clearmodifiers ctrl+w
    wait_for_tab text-drag.txt
    xdotool key --clearmodifiers ctrl+shift+t
    wait_for_tab "$target"
    xdotool key --clearmodifiers ctrl+a ctrl+c
    wait_for_clipboard_bytes "$expected"
    xdotool key --clearmodifiers ctrl+w
    wait_for_tab text-drag.txt
    mv "$source_file.original" "$source_file"
}
for drag_mode in move copy; do
    check_drag_reopen_target "$drag_mode" fresh
    check_drag_reopen_target "$drag_mode" closed
done
printf 'X11 application: saving and reopening a drag source follow the resolved target after its link changes\n'
# One Shift+Right must select the entire grapheme. Drop it between two-
# and three-byte characters and verify the exact bytes through Undo/Redo.
check_grapheme_drag() {
    local drag_file="$test_directory/$1" grapheme="$2" drag_original drag_mode dropped_bytes
    local drag_selection="$grapheme"
    printf -v drag_original '%s\né界\n' "$drag_selection"
    printf '%s' "$drag_original" > "$drag_file"
    xdotool key --clearmodifiers ctrl+o
    xdotool type --clearmodifiers --delay 15 "$drag_file"
    xdotool key --clearmodifiers Return
    wait_for_tab "$1"
    for drag_mode in move copy; do
        xdotool key --clearmodifiers ctrl+Home shift+Right
        drag_selected_text "$drag_mode" 300 118 314 146
        if [[ "$drag_mode" == copy ]]; then
            printf -v dropped_bytes '%s\né%s界\n' "$drag_selection" "$drag_selection"
        else
            printf -v dropped_bytes '\né%s界\n' "$drag_selection"
        fi
        check_drag_history "$dropped_bytes" shift+Right "${drag_selection}界" "$drag_selection"$'\n'
    done
    # Drop at line end to land after the grapheme regardless of its width.
    # A backward selection lets Shift+Left cross it in one step.
    drag_selection='é界'
    for drag_mode in move copy; do
        xdotool key --clearmodifiers ctrl+Home Down End shift+Home
        drag_selected_text "$drag_mode" 300 146 500 118
        if [[ "$drag_mode" == copy ]]; then
            printf -v dropped_bytes '%sé界\né界\n' "$grapheme"
        else
            printf -v dropped_bytes '%sé界\n\n' "$grapheme"
        fi
        check_drag_history "$dropped_bytes" shift+Left "$grapheme$drag_selection" '界'
    done
    # Drop before the grapheme. Extending the selection should include
    # the entire adjacent grapheme in one step, even after Redo.
    drag_selection='é'
    for drag_mode in move copy; do
        xdotool key --clearmodifiers ctrl+Home Down shift+Right
        drag_selected_text "$drag_mode" 300 146 300 118
        if [[ "$drag_mode" == copy ]]; then
            printf -v dropped_bytes 'é%s\né界\n' "$grapheme"
        else
            printf -v dropped_bytes 'é%s\n界\n' "$grapheme"
        fi
        check_drag_history "$dropped_bytes" shift+Right "é$grapheme" 'é界'
    done
    xdotool key --clearmodifiers ctrl+w
    wait_for_tab text-drag.txt
}
check_grapheme_drag drag-utf8.txt '🙂'
# Use decomposed e + U+0301 so normalization to é would fail the byte check.
check_grapheme_drag drag-accent.txt $'e\xcc\x81'
check_grapheme_drag drag-zwj.txt '👩‍💻'
printf 'X11 application: grapheme moves and copies preserve UTF-8 bytes and selection history\n'
drag_scroll_file="$test_directory/drag-scroll.txt"
for row in $(seq 1 60); do printf 'row %02d\n' "$row"; done > "$drag_scroll_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$drag_scroll_file"
xdotool key --clearmodifiers Return
wait_for_tab drag-scroll.txt
xdotool key --clearmodifiers ctrl+Home
xdotool mousemove --window "$window_id" 275 118 mousedown 1 mousemove --window "$window_id" 275 460 mouseup 1
xdotool key --clearmodifiers ctrl+c
baseline_selection="$(wait_for_drag_selection 'row 01')"
xdotool key --clearmodifiers ctrl+Home
xdotool mousemove --window "$window_id" 275 118 mousedown 1 mousemove --window "$window_id" 275 460 sleep 0.55 mouseup 1
xdotool key --clearmodifiers ctrl+c
wait_for_drag_selection "$baseline_selection" >/dev/null
horizontal_scroll_file="$test_directory/horizontal-drag-scroll.txt"
printf '0123456789%.0s' {1..24} > "$horizontal_scroll_file"
printf '\n' >> "$horizontal_scroll_file"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$horizontal_scroll_file"
xdotool key --clearmodifiers Return
wait_for_tab horizontal-drag-scroll.txt
xdotool key --clearmodifiers ctrl+Home
xdotool mousemove --window "$window_id" 300 130 mousedown 1 mousemove --window "$window_id" 748 130 mouseup 1
xdotool key --clearmodifiers ctrl+c
baseline_selection="$(wait_for_drag_selection '0123456789')"
xdotool key --clearmodifiers ctrl+Home
xdotool mousemove --window "$window_id" 300 130 mousedown 1 mousemove --window "$window_id" 748 130 sleep 0.55 mouseup 1
xdotool key --clearmodifiers ctrl+c
wait_for_drag_selection "$baseline_selection" >/dev/null
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$drag_scroll_file"
xdotool key --clearmodifiers Return
wait_for_tab drag-scroll.txt
xdotool key --clearmodifiers ctrl+Home shift+End
xdotool mousemove --window "$window_id" 756 116 mousedown 1 mousemove --window "$window_id" 756 458 mouseup 1
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard 'row 01'
# Copy must leave the final page visible even though the selection is on row 1.
xdotool mousemove --window "$window_id" 275 118 click 1
xdotool key --clearmodifiers ctrl+c
scrollbar_line="$(wait_for_clipboard_match '^row [4-6][0-9]$')"
xdotool key --clearmodifiers ctrl+Home
printf 'vertical wheel clipboard sentinel' | xclip -selection clipboard -in
xdotool mousemove --window "$window_id" 275 118 click --repeat 30 --delay 10 5 click 1
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard "$scrollbar_line"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$horizontal_scroll_file"
xdotool key --clearmodifiers Return
wait_for_tab horizontal-drag-scroll.txt
xdotool key --clearmodifiers ctrl+Home shift+Right
xdotool mousemove --window "$window_id" 304 466 mousedown 1 mousemove --window "$window_id" 756 466 mouseup 1
xdotool key --clearmodifiers ctrl+c
wait_for_clipboard '0'
# The right edge must still show the end of the line after Copy.
xdotool mousemove --window "$window_id" 748 130 click 1
xdotool key --clearmodifiers shift+Left ctrl+c
wait_for_clipboard '9'
xdotool key --clearmodifiers ctrl+Home
xdotool mousemove --window "$window_id" 304 466 mousedown 1 mousemove --window "$window_id" 756 466 mouseup 1
xdotool mousemove --window "$window_id" 304 130 click 1
xdotool key --clearmodifiers shift+End ctrl+c
scrollbar_suffix="$(wait_for_clipboard_match '^[0-9]{11,239}$')"
xdotool key --clearmodifiers ctrl+Home
printf 'wheel clipboard sentinel' | xclip -selection clipboard -in
xdotool mousemove --window "$window_id" 304 130 click --repeat 80 --delay 10 7 click 1
xdotool key --clearmodifiers shift+End ctrl+c
wait_for_clipboard "$scrollbar_suffix"
xdotool key --clearmodifiers ctrl+o
xdotool type --clearmodifiers --delay 15 "$drag_scroll_file"
xdotool key --clearmodifiers Return
wait_for_tab drag-scroll.txt
xdotool mousemove --window "$window_id" 686 487 click 1
xdotool type --clearmodifiers --delay 15 '2-3'
xdotool key --clearmodifiers Return ctrl+c
wait_for_clipboard $'row 02\nrow 03'
xdotool key --clearmodifiers ctrl+q d
for attempt in $(seq 1 100); do
    if ! kill -0 "$editor_pid" 2>/dev/null; then break; fi
    sleep 0.05
done
if kill -0 "$editor_pid" 2>/dev/null; then printf 'Editor failed to close.\n' >&2; exit 1; fi
wait "$editor_pid"
editor_pid=""
bash scripts/check_editor_log.sh "$test_directory/app.log"
printf 'X11 application: project browsing, refresh, active file reveal, context menus, path copy, file creation, rename and move, search, tabs, navigation, line editing, clipboard, Save and Save All, undo, resize and close passed\n'
