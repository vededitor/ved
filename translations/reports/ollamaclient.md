# Ollama client translation

The pinned `crates/ollama/src/ollama.rs` production section (lines 1–420) is translated to `ollamaclient`. All fifteen handwritten functions and all three production comment tokens are mapped. The source's inline Rust tests are excluded from the production inventory; V behavior tests cover the corresponding algorithms and additional ownership cases.

## Behavior

Model constructors retain the exact `:latest` suffix rule, 4096-token fallback, indefinite keep-alive, optional capability flags, thinking configuration, and disabled reason. `id()` and `display_name()` return borrows tied to the model with named V lifetimes. V does not expose a borrow of an optional string payload, so the optional display-name storage is represented by an owned string and `has_display_name`; this retains the distinction between no override and an empty override without allocating on either accessor.

`ModelShow` deserialization validates JSON and then visits object members in their original order, preserving repeated fields. Parameters take precedence over architecture metadata; malformed later parameter values do not clear an earlier valid result. Metadata objects lacking an architecture clear the architecture but retain the earlier context length, exactly as the pinned visitor does. Unicode whitespace, optional `+`, unsigned overflow, strict field types, arbitrary ignored JSON, and nonintegral context-length rejection are preserved.

Settings-model encoding and decoding retain the original serde field names, optional nulls, empty display-name overrides, and untagged thinking/keep-alive payloads. Request serialization implements the role and tool tags, optional fields' omission versus null rules, untagged keep-alive/thinking values, arbitrary tool JSON, and nonfinite floating-point null behavior. The completion decoder checks required fields, role-specific payloads, and duplicate known fields. Assistant tool calls are decoded from slices of the validated input. This preserves integer precision in arbitrary arguments and allows duplicate fields in each call and function record to be rejected before a map could collapse them. Listing decoding uses strict json2 types and required fields.

The three HTTP entry points preserve methods, URL concatenation, headers, authorization contents, request JSON, success-status range, and error ordering. Streaming reads are lazy and preserve partial chunk, UTF-8, CRLF, final unterminated line, and blank-line behavior. A JSON error consumes only that line, allowing the caller to continue reading subsequent lines.

## Missing module boundaries and ownership

`HttpClient.send` and the owned `BodyReader.read_chunk` are typed adapters for the missing HTTP client/runtime. The client remains borrowed; each request and returned body are moved to their new owner. Native reader implementations must own their resource and implement `Drop`. The client module does not perform a network request itself. `MissingHttpClient` returns an explicit unavailable error. A host may suspend its chunk read to integrate with an asynchronous executor; source-local request and stream processing remains implemented here.

`KeepAlive` represents the sibling settings enum as a seconds/string sum; its indefinite value is -1. `JsonValue` stores validated JSON text for the missing serde_json value boundary, and complete request validation rejects invalid manually constructed payloads. Schema generation and Rust debug formatting are not application runtime operations.

The stream's custom destructor explicitly releases its owned reader and pending byte buffer. `BodyOwner` stores a single reader in a removable ownership slot, so a successful response transfers it to the stream without retaining a second destructor path. Test readers retain real Arc and Atomic owners and assert cleanup after exhaustion, early close, HTTP errors, and read errors. Tests do not invoke external services. A moved-request rejection fixture uses the public HTTP entry point, and an imported positive control proves model borrows preserve the caller's owned name.
