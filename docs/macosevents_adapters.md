# macOS event translation

`macosevents/events.v` translates the production logic of the pinned
`crates/gpui_macos/src/events.rs`. The typed `NativeEvent` snapshot is the
NSEvent/Objective-C boundary. It owns its character string; decoding borrows the
snapshot. No AppKit object is fabricated on Linux.

`KeyboardHost` supplies the missing Carbon keyboard type, TIS source acquisition,
layout-data lookup, UCKeyTranslate and Objective-C release calls. Its unconfigured
source acquisition returns a null handle. The translation retains the source's
null-layout behavior, dead-key second translation with the space key, four-unit
UTF-16 capacity, invalid-UTF-16 fallback and exactly-once handle release.

Menu equivalents preserve the Rust Cow distinction with an explicitly borrowed
reference or owned Unicode string. Ordinary borrowed keys cannot escape their
owner; `text()` makes an independent string when callers need one. Keystrokes,
character input and keyboard translation buffers are owned and moved on return.

All input-event variants, mouse-button filtering, inverted Y coordinates,
modifier masks, function-key names, touch phases, navigation swipes, pressure
stages and keyboard layout branches run locally. Native service implementations
and GUI event delivery remain platform integration boundaries.
