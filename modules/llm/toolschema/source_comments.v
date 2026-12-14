// SPDX-License-Identifier: GPL-3.0-or-later
module toolschema

// Complete original production-comment ledger from the pinned Rust source.
// Executable implementations adapt these explanations to V ownership and UI2.
// Source line 15
// /// Removes redundant root metadata, inlines same-document references, and makes
// Source line 16
// /// empty object inputs explicit.
// Source line 35
// /// Inlines same-document `$ref`s and drops the definitions they came from.
// Source line 36
// ///
// Source line 37
// /// Providers disagree about references and Google rejects them outright, while
// Source line 38
// /// context servers routinely ship them: pydantic emits `$defs` for any nested
// Source line 39
// /// model or enum, and `zod-to-json-schema` emits `definitions` for reused
// Source line 40
// /// shapes. Schemas built by [`root_schema_for`] never contain references,
// Source line 41
// /// because it inlines subschemas during generation.
// Source line 42
// ///
// Source line 43
// /// A schema whose references cannot all be resolved is left exactly as it
// Source line 44
// /// arrived, so a provider rejects it with a description of what is wrong
// Source line 45
// /// instead of receiving something half-rewritten.
// Source line 80
// // A self-referential schema, such as a tree node whose children
// Source line 81
// // are trees, cannot be inlined to any finite depth; an empty
// Source line 82
// // schema accepts anything, which is the closest available
// Source line 83
// // approximation.
