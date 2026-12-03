# Rank 40: LSP commands

This module translates `crates/project/src/lsp_command.rs` from Zed commit
[`1ee5d079e0c70319134f3579db345be210b808bb`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/project/src/lsp_command.rs).
The source is 226,028 bytes and 6,376 lines, with 319 production function bodies,
9 trait declarations and 40 production comments. There is no inline test module
to exclude. The exact source identity, inventory, function map and comment ledger
are adjacent JSON files. `scripts/audit_lspcommand.py` checks the pinned byte count,
line count and SHA-256 before generating them.

## Organization and translation rules

| V file | Translated responsibilities |
| --- | --- |
| `types.v`, `protocol.v` | Owned domain values, typed LSP/protobuf envelopes, coordinates, version clocks and payload alternatives. |
| `commands.v`, `names.v` | All 28 command kinds; display/status text, static/dynamic capability checks, LSP requests, protobuf requests and incoming-request conversion. |
| `locations.v` | Call hierarchy, incoming/outgoing call ranges, locations, definition links and edit-prediction definitions. |
| `responses.v`, `proto_responses.v` | All LSP and protobuf response branches, symbol recursion, hover, rename, highlights, actions, semantic tokens, folding and links. |
| `completions.v` | Default/explicit edit precedence, edit clipping, shared defaults, token inference, prefix revalidation and incomplete-result handling. |
| `inlay.v` | Kind/bias selection, label routing, edit sorting/merging, version joins, resolve data, tooltips and both wire conversion directions. |
| `diagnostics.v` | Document/workspace report accumulation, diagnostic field conversion, tags/markup/JSON and pulled-diagnostic wire handling. |
| `buffer.v`, `language.v`, `host.v`, `borrow_views.v` | Owned resource leases, borrowed views, UTF-16/UTF-8 conversion, local snapshot adapters and typed native integration boundaries. |
| `source_comments.v` | The exact 40 source comments, indexed by source line and comment number. Adapted explanations also accompany the V logic. |

Rust's `LspCommand` associated request/response types become a closed
`CommandKind` dispatch with typed `LspRequest`, `ProtoRequest`, `LspResponse`,
`Response` and `ProtoResponse` envelopes. Each family retains its own branch;
common shape is consolidated rather than copied into 28 near-identical methods.
The translation map identifies the command kind and helper functions for every
source method. Nested Rust helpers are mapped separately.

These envelopes are logical protocol values. The transport bridge is responsible
for LSP JSON/protobuf byte encoding, selecting the correct message schema from the
command kind, validating native enums and decoding native anchors/version clocks.
Unused envelope fields are not wire fields. Unlike the Rust associated-type
interface, the V envelope API does not statically rule out every inconsistent
combination of kind and payload; the bridge must preserve that invariant.

`JsonData` retains validated UTF-8 JSON text so arbitrary extension values survive
without erasing the surrounding typed payload. JSON validation is real; malformed
required data returns an error, while source branches that deliberately discard
invalid optional JSON continue to do so.

## Ownership and async continuations

The implementation uses the latest upstream V compiler with `-ownership` and
the `'a` lifetime spelling. Follow the
[compiler setup instructions](../README.md#compiler-bootstrap) before building.
Ownership checks and native resource ownership remain enabled.

| Rust ownership | V representation |
| --- | --- |
| `String`, `Vec`, owned structs and response values | Owned strings/arrays/aggregates; consuming parameters and explicit clones where another owner is retained. |
| `Entity<Buffer>` | `BufferHandle`, containing a real `sync.arc.Arc[BufferData]`. |
| `Arc<LanguageServer>` | `ServerHandle`, containing a real `Arc[ServerPayload]`. |
| Store/context captured by async work | `Host`, containing a real `Arc[HostAdapters]` and a final-owner native release callback. |
| `Arc<Language>` retained by hover | `LanguageHandle`, containing a real `Arc[LanguagePayload]`. |
| `Option<Arc<Language>>` | `OptionalLanguage`, owning a private zero-or-one array of language handles with explicit Arc cloning. |
| Optional definition origin | `OptionalLocation`, owning a private zero-or-one array of locations; `to_owned()` clones its buffer owner explicitly. |
| Optional incoming/outgoing command item | `OptionalCallHierarchyItem`, owning a private zero-or-one array; serializers borrow the item, and `copy_value()` explicitly retains an independent item and buffer owner. |
| `Arc<CompletionListItemDefaults>` shared across completions | `SharedCompletionDefaults`, containing one shared allocation cloned for each completion. |
| Borrowed capability slice | Presence-tagged `SupportedActionKinds['a]`, borrowing its `Capabilities` owner and preserving static-before-dynamic precedence. |
| Borrowed completion defaults | `CompletionDefaultsView['a]`, retaining an explicit borrowed owner and providing an explicit `to_owned()` copy. |
| Buffer/snapshot borrow | Public `BufferView['a]`, directly borrowing its `BufferHandle` owner; the raw named-lifetime snapshot getter is module-private. |
| `async move` LSP response closure | Consuming `Execution`, retaining command, buffer, server and host owners. |
| Remote response continuation | Consuming `ProtoExecution`, retaining command, buffer and host owners. |
| Incoming request awaiting version readiness | Consuming `RequestExecution`, retaining the wire request, buffer and host owners. |

The three execution owners are scheduling payloads, not a replacement scheduler.
A native executor may retain one while work is pending, then consume `finish`
when the external operation completes. Dropping an abandoned owner releases its
retained resources. Native callbacks return completed results or explicit errors;
they must not retain borrowed arguments. A genuinely asynchronous host must keep
the execution owner in its task queue, or clone the required handles into its own
task before returning from an adapter.

Native leases are scalar `NativeRegistration` owners with a custom destructor.
Buffer, language, and server payload aggregates retain compiler-generated cleanup
for their snapshots, capability maps, names, and native registrations. This keeps
nested language handles owned until the last buffer owner is released. Handle
destructors release the contained Arc; continuation and location aggregates use
their generated field cleanup. Native IDs are routing keys owned by these
resources; they are not substitutes for strong ownership. This source does not
require a Weak owner.

`Snapshot.language` and `Hover.language` use `OptionalLanguage{}` for absence and
`some_language(handle)` for presence. Callers inspect `is_some()` and obtain an
owned display name with `name()`. This representation avoids a confirmed pinned
compiler defect when an owning Option is unwrapped through a borrowed aggregate:
the generated code shallow-copied and destroyed the native handle. The private
array preserves exclusive ownership of its storage and clones actual Arc owners.
The hover decoder captures that owner before awaiting anchors, matching the
source even when a native wait changes the buffer's language.

`LocationLink.origin` similarly uses `OptionalLocation{}` for absence and
`some_location(location)` for presence. `origin.to_owned()` explicitly clones a
location and its buffer lease for independent use. Protocol conversion borrows
the private array element directly. This avoids extracting an owning location
alias from an array-indexed Option. The wire `ProtoLocationLink.origin` retains
its optional scalar protocol representation.

`Command.item` uses `OptionalCallHierarchyItem{}` for absence and
`some_call_hierarchy_item(item)` for presence. The constructor consumes the
item; cloning the slot or calling `copy_value()` retains its actual buffer
owner. Incoming/outgoing LSP and protobuf serialization borrow the private
array element directly, so repeated serialization preserves the command.
Request decoding still waits for the required buffer version before converting
the item and moving it into the slot. A regression checks copied commands,
decoded commands, returned name/detail/JSON data, and exact final release.

Public language and server metadata accessors return owned copies:
`LanguageHandle.name()`, `ServerHandle.capabilities_owned()`, and
`ServerHandle.adapter_name_owned()`. Their raw payload references remain
module-private, as does `BufferHandle.snapshot()`. Public borrowed access goes
through the explicit owner-bearing views.

`Completion.cloned_defaults()` provides an explicit Arc clone through a borrowed
completion. Inspecting/moving a public Option field by value can consume that
field under V ownership; callers retaining the completion should use that
accessor. `SharedCompletionDefaults.view()` returns an owner-bearing public view,
and `view.to_owned()` explicitly copies the default payload when it must outlive
the owner. The raw payload getter is module-private. Shared-default construction
likewise borrows a slot while cloning each owner, so repeated loop iterations do
not consume the Option.

V's pinned checker keeps a view loan alive for its lexical scope. Finish a scoped
observer/helper before consuming an execution whose buffer it borrowed. The
negative fixtures verify that escaped views and moves during active loans fail at
the exact public-call file and line; positive fixtures verify explicitly scoped
borrows and real Arc cloning. A capability view has its own presence tag rather
than an outer Option, so unwrapping cannot discard the active owner loan. An
absent capability remains distinct from a present but empty static action list.
Additional compiler observations and their ownership-preserving adaptations are
recorded in `docs/lsp_command_compiler_constraints.md`.

## Typed native adapters

Every missing operation belongs to another Rust module. No source-local command
body is replaced by a successful empty result. Unprovided operations return a
specific `missing adapter: ...` error, or panic for infallible external SymbolKind
conversion. A zero native ID is available for pure in-memory snapshot fixtures;
it does not install any missing native operation.

| `HostAdapters` field | Native responsibility and contract |
| --- | --- |
| `open_buffer` | `LspStore.open_local_buffer_via_lsp`: open the given URI for the server and return an owned buffer lease. |
| `remote_buffer` | `wait_for_remote_buffer`: return the requested nonzero remote buffer ID after readiness. |
| `wait_version` | Wait for a vector-clock version and return the completed buffer snapshot/lease. |
| `wait_anchors` | Wait for all supplied anchors and return the completed buffer snapshot/lease. |
| `share_buffer` | `create_buffer_for_peer`; failures are logged as in the source's detached error-reporting path. |
| `server_for_buffer`, `server_for_id` | Resolve an owned native language-server lease. |
| `server_capable` | Validate an explicitly requested rename server in the authoritative local store. Remote stores forward IDs without this local gate. |
| `resolve_worktree` | Convert the URI using the worktree store's path style, locate its relative project path, and report visibility/single-file status. Invalid URI or absent worktree returns an absent value, not an invented path. |
| `formatting_settings` | `LanguageSettings::for_buffer`, returning the current buffer settings. |
| `workspace_edit` | Deserialize/apply a native workspace edit and return a project transaction, honoring history policy. |
| `text_edits` | Deserialize/apply native on-type text edits, honoring history policy; no edits may yield no transaction. |
| `serialize_transaction`, `deserialize_transaction` | Peer project-transaction codecs in the project/store module. |
| `serialize_buffer_transaction`, `deserialize_buffer_transaction` | The distinct language buffer-transaction codecs used by on-type formatting. |
| `process_completions` | Run the native language adapter's completion processing. Source positional zip behavior is retained if it changes the item count. |
| `serialize_completion`, `deserialize_completion` | Other-module core completion codecs. The local edit/default/range algorithms run before this boundary. |
| `serialize_code_action`, `deserialize_code_action` | Other-module action codecs, also used by inlay label commands. |
| `make_signature` | The sibling `signature_help::SignatureHelp::new` logic. |
| `serialize_signature`, `deserialize_signature` | The sibling signature-help LSP/protobuf codecs. |
| `can_resolve_inlay` | Native document-selector-aware inlay capability matching. |
| `symbol_from_lsp`, `symbol_to_lsp`, `symbol_from_proto`, `symbol_to_proto` | Imported language SymbolKind codecs. Tests use nonidentity codecs to verify the order and direction of composition. |
| `log` | Native diagnostic/error logging; it does not fabricate operation success. |
| `release` | Release the host/context lease after its final strong owner. |

The protocol placeholders for external completion, action, transaction and
signature codecs carry owned JSON payloads inside distinct wrapper types. This
keeps their boundaries compileable without conflating those unrelated operations.
Integrations may replace their payload representation with the generated protocol
types while preserving the typed callback signatures and ownership contracts.

## Snapshot boundary

The local snapshot adapter implements UTF-16/UTF-8 clipping, scalar boundaries,
line/column conversion, anchor biases and vector-clock joins. Native CRDT anchor
resolution remains an explicit callback. The default resolver accepts only
anchors belonging to the same buffer/generation and within the snapshot bounds;
other versions require the native resolver. This does not pretend that a byte
offset rebases itself through edits.

Syntax-aware `word_classifier` and `surrounding_word` callbacks are required for
completion fallback and ambiguous inlay bias. Missing callbacks fail explicitly.
`plain_word_classifier` and `plain_surrounding_word` are opt-in plain-text/fixture
policies, not a replacement for a language syntax tree.

`BufferHandle` retains an immutable snapshot. A completed native wait can return
an updated handle; functions that convert positions after waiting use that handle.
Functions whose output remains anchored keep the source's waits and anchor values.
Hover specifically clones the language **before** waiting for anchors, preserving
the pinned source's language-at-request behavior even if the completed snapshot
has another language.

`file_path_to_lsp_url` implements the Linux/POSIX absolute-path contract used by
this build, including UTF-8 percent encoding. Native non-POSIX path style and
worktree lookup belong to the worktree adapter. Newline normalization follows the
pinned `text::LineEnding::normalize` rule (`CRLF` and lone `CR` become `LF`).
Folding labels use the pinned `lsp_store::collapse_newlines` rule: trim Unicode
whitespace on each line, omit empty lines, and join the remaining lines with spaces.

## Deliberately retained source behavior

- Incoming/outgoing call follow-ups bypass capability gates because the item was
  issued by the server. Incoming call ranges use the caller item's buffer;
  outgoing call ranges use the queried buffer.
- Definition links target `target_selection_range`. Edit-prediction definitions
  exclude hidden and single-file worktrees.
- Prepare-rename DefaultBehavior takes the surrounding-word branch regardless of
  its boolean payload. Ordinary request positions/ranges are validated before
  waiting; signature-help and call-item requests preserve their different order.
- Every supported protobuf request carries a version even when its request
  decoder does not await it. Signature-help uses an after anchor; other ordinary
  point requests use before anchors.
- Completion defaults remain shared and separate from items. Only default `data`
  is copied into an item lacking data, to preserve servers' resolve expectations.
  Transiently invalid edit ranges mark the result incomplete. Removing a token
  separator can invalidate inferred completions while preserving explicit edits.
- Inlay edits are clipped, sorted, rejected if overlapping, merged if adjacent,
  normalized, and versioned. Empty edits use the same start/end anchor. The
  TypeScript left-padding adjustment is limited to type hints.
- Semantic-token missing results default to an empty delta. Partial results keep
  the source's error text mentioning inlay hints. Initial remote delta requests
  retain the two source `unimplemented!` failures. Both remote response decoders
  return the source's Full variant even when the envelope carries delta edits.
- The pinned pulled-diagnostic decoder maps wire `changed = true` to Unchanged,
  although the encoder sets it for Changed. This asymmetry is preserved and tested.
  Document reports merge, while duplicate workspace report URIs replace earlier
  entries. The original report's registration ID survives merging.
- Malformed nested document symbols are skipped; malformed roots fail. Missing
  optional link JSON is discarded; missing required link ranges fail. Diagnostic
  fields the source unwraps keep explicit panic behavior rather than silently
  manufacturing values.
- Folding labels with fewer entries than ranges are padded with absent text.
  Color responses carry versions but their source decoder does not wait for them.

## Verification

Run `python3 scripts/validate_lspcommand.py` with the pinned `V_COMPILER` path to
execute all final gates. Individual runners are `scripts/test_lspcommand.sh`,
`scripts/test_lspcommand_asan.sh`, and `scripts/check_lspcommand_ownership.py`.
`docs/lsp_command_validation.json` records final commands, exit statuses, compiler
hash, artifact hashes and output checks. `docs/lsp_command_ownership_validation.json`
records the exact expected diagnostic file/line for every negative fixture.
ASAN uses `-gc none -cc gcc` and `detect_leaks=0:halt_on_error=1`; explicit native
release counters separately verify nested language resources, continuation
success/failure, retained hover languages and shared buffer owners. Leak detection
is not claimed, and compilation does not claim integration with a running Zed UI,
language server, collaboration transport or native scheduler.
