# Workspace runtime settings, rank 974

The port reuses `workspacecontent` types and maps all runtime fields, preserving required-setting unwrap behavior, optional maximum tab counts, the command-alias clone, dock-list conversion, title-string clones, and focus-following defaults (false, 250 milliseconds). Tab and status bar projections retain every source field. The last-window platform gate is retained, with a parameterized helper to test macOS behavior on other hosts.

The resolved `FocusFollowsMouse.debounce_ms` retains the exact unsigned delay,
including zero. V timers use signed 64-bit nanoseconds. If the requested
milliseconds exceed that range, `debounce` saturates at `time.infinite`
before conversion. Rust's duration can represent these larger finite values.

`SettingsContent` is the typed settings-store boundary. `Ui2App` is the UI2 application settings/observer adapter. The UI2 host should call `settings_changed` after replacing resolved workspace settings. Subscription tokens own callbacks through Arc; the app retains only weak observers. Expired subscriptions are removed and callbacks run only when accessible mode changes. Native widget/global-store registration belongs to the surrounding application module.

`workspacecontent/json.v` received a behavior-preserving dependency refactor: alias decoding fills the same owning map through a mutable borrow before returning it. This avoids an upstream V ownership-analysis failure on a loop accumulator while retaining JSON validation, values, errors and public API. No compiler changes or disabled ownership checks are used.

All original comments are retained in `source_comments.v`, including TODOs on optional active-panel modifiers. Tests cover projection/defaults, independent owned data, change-only callbacks, subscription lifetime, and platform quit behavior.

Observer dispatch takes an explicit temporary strong reference for each callback and releases it after that callback, keeping the subscription's strong count stable. Weak snapshots are similarly released at each iteration. This preserves source subscription lifetimes even when the callback adds another observer. The behavior suite also exercises the existing workspace-content alias decoder through a JSON round trip, verifies the original decoded owner remains usable, and checks rejection of a non-object alias value.
