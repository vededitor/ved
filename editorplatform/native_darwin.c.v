// SPDX-License-Identifier: GPL-3.0-or-later
module editorplatform

#flag darwin -fobjc-arc
#flag darwin -framework AppKit
#flag darwin -framework CoreText
#flag darwin -framework CoreGraphics
#flag darwin -framework ImageIO
#flag darwin @VMODROOT/editorplatform/native_macos.m
#include "@VMODROOT/editorplatform/native_macos.h"
