module vscodetasks

// Original Rust comment inventory, preserved verbatim.
// `type` might not be set in e.g. tasks that use `dependsOn`; we still want to deserialize the whole object though (hence command is an Option),
// as that way we can provide more specific description of why deserialization failed.
// E.g. if the command is missing due to `dependsOn` presence, we can check other_attributes first before doing this (and provide nice error message)
// catch-all if on value.command presence.
// Per VSC docs, only `command`, `args` and `options` support variable substitution.
/// [`VsCodeTaskFile`] is a superset of Code's task definition format.
