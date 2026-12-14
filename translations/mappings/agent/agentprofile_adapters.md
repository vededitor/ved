# Agent profiles: dependencies and ownership

The module translates rank 955, including creation, base-profile copying, ordered profile enumeration, built-in default detection, context-server overrides, collision errors, and both content conversions. Original comments are preserved in `source_comments.v`; the JSON map lists every production function.

`ProfileHost` provides three external services: `AgentSettings` lookup in insertion order; the exact `convert_case::Case::Kebab` operation; and `update_settings_file` scheduling. The scheduled operation consumes its ID and profile. An application host must call `save_to_settings` on the target content and log its error, matching the detached Rust callback. `MissingProfileHost` fails explicitly for unavailable conversion/persistence. The test conversion is a fixture, not a claim of production Unicode case conversion.

Profile IDs, model selections, strings, maps and settings have explicit owned copies. Rust shared immutable strings are represented by independently owned V strings; there is no observable mutable shared state or pointer-identity operation in this source. `id()` returns a lifetime-bound borrow. `create` returns its own ID and passes a clone into the retained save operation. `SettingsContent` records absent agent/profiles sections separately from empty maps. V map insertion order supplies the source's ordered maps. Equality is content equality, independent of insertion order.

The behavior suite covers base toggles/model cloning, explicit false overrides, defaults, collisions and built-in comparison. Actual filesystem persistence and settings-store callbacks require the existing application's adapter.
