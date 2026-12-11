// SPDX-License-Identifier: GPL-3.0-or-later
// Concrete Windows ABI attachment for the V editor host. The C implementation
// lives in native_windows.h; Direct2D/DirectWrite draw the raster that V UI
// presents, and Win32 owns the native window when there is no V UI host.
module editorplatform

#flag windows -ld2d1
#flag windows -ldwrite
#flag windows -lgdi32
#flag windows -luser32
#flag windows -lole32
#flag windows -lwindowscodecs
#flag windows -luuid
#flag windows -lshell32
#flag windows @VMODROOT/editorplatform/native_windows.cpp

#include "@VMODROOT/editorplatform/native_windows.h"
