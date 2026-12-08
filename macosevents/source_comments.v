module macosevents

// Original source comments, retained alongside the translated implementation.

// Menu key equivalents use different character values than the ones NSEvent
// reports for the same physical keys.
//
// See https://developer.apple.com/documentation/appkit/nsmenuitem/keyequivalent#Discussion
// Filter out event types that aren't in the NSEventType enum.
// See https://github.com/servo/cocoa-rs/issues/155#issuecomment-323482792 for details.
// Other mouse buttons aren't tracked currently
// MacOS screen coordinates are relative to bottom left
// Other mouse buttons aren't tracked currently
// Some mice (like Logitech MX Master) send navigation buttons as swipe events
// Other mouse buttons aren't tracked currently
// Observed Insert==NSHelpFunctionKey not NSInsertFunctionKey.
// Cases to test when modifying this:
//
//           qwerty key | none | cmd   | cmd-shift
// * Armenian         s | ս    | cmd-s | cmd-shift-s  (layout is non-ASCII, so we use cmd layout)
// * Dvorak+QWERTY    s | o    | cmd-s | cmd-shift-s  (layout switches on cmd)
// * Ukrainian+QWERTY s | с    | cmd-s | cmd-shift-s  (macOS reports cmd-s instead of cmd-S)
// * Czech            7 | ý    | cmd-ý | cmd-7        (layout has shifted numbers)
// * Norwegian        7 | 7    | cmd-7 | cmd-/        (macOS reports cmd-shift-7 instead of cmd-/)
// * Russian          7 | 7    | cmd-7 | cmd-&        (shift-7 is . but when cmd is down, should use cmd layout)
// * German QWERTZ    ; | ö    | cmd-ö | cmd-Ö        (Zed's shift special case only applies to a-z)
//
// Handle Dvorak+QWERTY / Russian / Armenian
// We don't do this in the case that the shifted command key generates
// the same character as the unshifted command key (Norwegian, e.g.)
// Handle edge-case where cmd-shift-s reports cmd-s instead of
// cmd-shift-s (Ukrainian, etc.)
// Values from: https://github.com/phracker/MacOSX-SDKs/blob/master/MacOSX10.6.sdk/System/Library/Frameworks/Carbon.framework/Versions/A/Frameworks/HIToolbox.framework/Versions/A/Headers/Events.h#L126
// shifted >> 8 for UCKeyTranslate
// https://github.com/phracker/MacOSX-SDKs/blob/master/MacOSX10.6.sdk/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/CarbonCore.framework/Versions/A/Headers/UnicodeUtilities.h#L278
