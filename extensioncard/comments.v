module extensioncard

/// Local state of a published extension, derived from the `ExtensionStore`.
/// A dev extension with the same id is installed locally and takes
/// precedence, so the published version can't be installed or managed.
/// This replaces the store status, which would describe the dev extension.
/// Managed by the store like any other extension.
// Fake ID which will never be accepted during publishing
