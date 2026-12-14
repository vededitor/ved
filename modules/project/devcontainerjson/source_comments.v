// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerjson

// Production comments retained from the source. Source paths refer to Rust
// interoperability; executable normalization is implemented in this module.

// Source line 82.
/// Other `docker run --mount` options, kept verbatim.

// Source line 88.
/// Parses a `docker run --mount` value.

// Source line 117.
// Go's `strconv.ParseBool` false values, which Docker accepted before v29.2.1.

// Source line 178.
/// Represents the value associated with a feature ID in the `features` map of devcontainer.json.

// Source line 179.
///

// Source line 180.
/// Per the spec, the value can be:

// Source line 181.
/// - A boolean (`true` to enable with defaults)

// Source line 182.
/// - A string (shorthand for `{"version": "<value>"}`)

// Source line 183.
/// - An object mapping option names to JSON values

// Source line 184.
///

// Source line 185.
/// See: https://containers.dev/implementors/features/#devcontainerjson-properties

// Source line 401.
// Custom deserializer that parses the entire customizations object as a

// Source line 402.
// serde_json_lenient::Value first, then extracts the "zed" portion.

// Source line 403.
// This avoids a bug in serde_json_lenient's `ignore_value` codepath which

// Source line 404.
// does not handle trailing commas in skipped values.
