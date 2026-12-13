// SPDX-License-Identifier: GPL-3.0-or-later
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

int main(int argc, char **argv) {
    if (argc != 4) return 2;
    Window window = strtoul(argv[1], NULL, 0);
    int width = atoi(argv[2]), height = atoi(argv[3]);
    // The Linux editor's status bar is 31 pixels high at the test scale.
    const int bar_height = 31;
    if (width <= 0 || height <= bar_height) return 2;
    Display *display = XOpenDisplay(NULL);
    if (!display) return 2;
    XWindowAttributes bounds = {0};
    for (int attempt = 0; attempt < 250; ++attempt) {
        if (!XGetWindowAttributes(display, window, &bounds)) break;
        if (bounds.width == width && bounds.height == height) {
            // X11 resizes before the editor processes the event. Wait for
            // the status bar edge at its new position in a single frame.
            XImage *image = XGetImage(display, window, width / 2, height - bar_height - 1,
                                      1, 2, AllPlanes, ZPixmap);
            if (!image) break;
            int painted = XGetPixel(image, 0, 0) != XGetPixel(image, 0, 1);
            XDestroyImage(image);
            if (painted) {
                XCloseDisplay(display);
                return 0;
            }
        }
        usleep(20000);
    }
    XCloseDisplay(display);
    fprintf(stderr, "Expected status bar at %dx%d, observed window size %dx%d.\n",
            width, height, bounds.width, bounds.height);
    return 1;
}
