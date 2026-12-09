// SPDX-License-Identifier: GPL-3.0-or-later
// Bind Unicode keysyms to unused keycodes. xdotool otherwise remaps a spare
// keycode for each character it types, and UI2's X11 backend reads the
// keyboard map only when it opens the display.
#include <X11/Xlib.h>
#include <stdio.h>
#include <stdlib.h>

int main(int argc, char **argv) {
    Display *display = XOpenDisplay(NULL);
    if (!display) {
        fprintf(stderr, "Cannot open X11 DISPLAY.\n");
        return 1;
    }
    int first, last, per_code;
    XDisplayKeycodes(display, &first, &last);
    KeySym *map = XGetKeyboardMapping(display, first, last - first + 1, &per_code);
    int next = 1;
    for (int code = first; code <= last && next < argc; code++) {
        int unused = 1;
        for (int level = 0; level < per_code; level++) {
            if (map[(code - first) * per_code + level]) unused = 0;
        }
        if (!unused) continue;
        KeySym sym = 0x01000000 | strtoul(argv[next++], NULL, 16);
        KeySym levels[2] = {sym, sym};
        XChangeKeyboardMapping(display, code, 2, levels, 1);
    }
    XSync(display, False);
    XFree(map);
    XCloseDisplay(display);
    if (next < argc) {
        fprintf(stderr, "Only %d of %d characters have spare keycodes.\n", next - 1, argc - 1);
        return 1;
    }
    return 0;
}
