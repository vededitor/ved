// SPDX-License-Identifier: GPL-3.0-or-later
// In the 760px test window, two tabs are visible. The active tab has a
// two-pixel underline at the bottom of the 32px bar below the 35px title.
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

int main(int argc, char **argv) {
    if (argc != 3) return 2;
    Display *display = XOpenDisplay(NULL);
    if (!display) return 2;
    Window window = strtoul(argv[1], NULL, 0);
    int expected = atoi(argv[2]); // 1 = first slot, 2 = second, 0 = offscreen
    int active = -1;
    for (int attempt = 0; attempt < 250; ++attempt) {
        // Sample both slots in the same frame. Compare with the background
        // just above the underline so this also works with different themes.
        XImage *image = XGetImage(display, window, 270, 63, 271, 3, AllPlanes, ZPixmap);
        if (!image) break;
        active = (XGetPixel(image, 0, 0) != XGetPixel(image, 0, 2)) |
                 ((XGetPixel(image, 270, 0) != XGetPixel(image, 270, 2)) << 1);
        XDestroyImage(image);
        if (active == expected) break;
        usleep(20000);
    }
    XCloseDisplay(display);
    if (active == expected) return 0;
    fprintf(stderr, "Expected active tab slot %d, observed %d (0 means offscreen).\n", expected, active);
    return 1;
}
