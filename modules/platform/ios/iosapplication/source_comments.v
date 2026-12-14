module iosapplication

// Source commentary retained verbatim at the corresponding translation boundary.
// Rust line 35
// The link retains its delegate target, which only weakly references this state.
// Rust line 41
// UIKit constructs delegates by class name, including on scene restoration.
// Rust line 42
// Only delegate initialization and the legacy status-bar setter consult this.
// Rust line 67
// UIKit can restore a scene delegate by class name without asking for a new configuration.
// Rust line 104
// Native callbacks may open or close windows. Do not hold a registry borrow
// Rust line 105
// across them, and skip snapshot entries that have since been unregistered.
// Rust line 114
// The snapshot's Weak keeps its allocation identity from being reused.
// Rust line 115
// The strong guard survives synchronous closure of this window.
// Rust line 147
// An activation observer may have closed a window; revisit the registry.
// Rust line 193
// iOS 18 can return nil on an ordinary launch despite the SDK's nonnull annotation.
// Rust line 231
// GPUI's launch callback runs when a scene is ready to host its window.
// Rust line 320
// UIKit can reconnect a scene without restarting the Rust application.
