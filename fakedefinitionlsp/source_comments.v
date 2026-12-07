// SPDX-License-Identifier: GPL-3.0-or-later
module fakedefinitionlsp

// Original production comments retained for source traceability.
// Rust line 12
/// Registers a fake language server that implements go-to-definition and

// Rust line 13
/// go-to-type-definition using tree-sitter, making the assumption that all

// Rust line 14
/// names are unique, and all variables' types are explicitly declared.

// Rust line 302
// If the identifier itself is an uppercase name (a type), return its own definition.

// Rust line 303
// This mirrors real LSP behavior where GotoTypeDefinition on a type name

// Rust line 304
// resolves to that type's definition.

// Rust line 343
/// Extracts `identifier_name -> type_name` mappings from field declarations

// Rust line 344
/// and function parameters. For example, `owner: Arc<Person>` produces

// Rust line 345
/// `"owner" -> "Person"` by unwrapping common generic wrappers.

// Rust line 361
// The part before `:` should end with an identifier name.

// Rust line 371
// Skip names that start uppercase — they're type names, not variables/fields.

// Rust line 386
/// Unwraps common generic wrappers (Arc, Box, Rc, Option, Vec) and trait

// Rust line 387
/// object prefixes (dyn, impl) to find the concrete type name. For example:

// Rust line 388
/// `Arc<Person>` → `"Person"`, `Box<dyn Trait>` → `"Trait"`.
