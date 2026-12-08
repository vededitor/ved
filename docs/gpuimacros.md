# GPUI proc-macro entry points

This module translates rank 827, `crates/gpui_macros/src/gpui_macros.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. All 20 production functions and all 205 original documentation/comment tokens are mapped in `gpuimacros_translation.json`.

The selected file contains 19 forwarding entry points and one local AST helper. Each entry point selects its corresponding sibling generator and transfers ownership of its input token stream. Attribute macros also transfer their argument stream. The property-test proc_macro/proc_macro2 conversions retain the complete token payload and span sequence. The inspector entry point is available to adapters for inspector/debug configurations; the V module exports the complete source configuration union.

`get_simple_attribute_field` implements the selected file's full local algorithm: inspect struct fields in declaration order, match only a single relative attribute identifier, return the first matching field's cloned identifier and span, return none for enums/unions or absent attributes, and panic if a matching tuple field has no identifier, as the Rust unwrap does.

## Missing sibling generators

The actual derive, registration, style, test, benchmark, property-test and inspector expansions reside in other Rust source files. `Generator.expand` is their typed adapter boundary, with a distinct `MacroKind` for each entry point. An adapter consumes two owned token streams and returns an owned generated stream. The default adapter emits a compiler error naming the unavailable sibling generator. It never pretends an expansion succeeded. This port does not claim to translate those separate generator files or provide a Rust/V compiler plugin registration ABI.

`Macros` owns an `sync.arc.Arc[Generator]`; cloning retains the generator, and its release callback executes once after the last owner is dropped. `borrow` uses an explicit named lifetime. Token streams, identifiers and AST fields own their contents; returned identifiers remain valid after the parsed AST is destroyed.

## Validation

Behavior groups exercise all 19 dispatch variants, argument order, lossless token/span forwarding, exact attribute selection precedence, non-struct results, explicit missing-generator diagnostics, and shared generator destruction. Public import fixtures verify consuming token streams, safe explicit cloning, and rejection of a generator borrow escaping its owner. The focused gate builds all production declarations and runs the behavior and positive ownership fixtures normally and under AddressSanitizer/UndefinedBehaviorSanitizer with `-ownership -gc none -no-skip-unused` using the refreshed, unmodified upstream compiler. The gate receipt records the exact compiler and source identities.
