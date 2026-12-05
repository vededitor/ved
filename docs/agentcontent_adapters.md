# Agent settings content

`agentcontent` translates rank 254, `crates/settings_content/src/agent.rs`,
at Zed `1ee5d079e0c70319134f3579db345be210b808bb`. All 54 production functions
and all 324 production comment tokens in lines 1–1163 are mapped. Comments
remain beside their corresponding fields, enums and methods. The inline Rust
test module is excluded in accordance with `top400.txt`.

## Local behavior

The port includes the complete settings field layout, sidebar and thinking
enums, model selections and parameters, profiles, custom and registry server
variants, tool rules, and persistent sandbox grants. Defaults in field comments
are resolved application defaults; an absent content field remains absent.
`default_tool_permission_mode()` supplies the Rust enum's Confirm default.

Sidebar setters clear only their corresponding deprecated field and create
the nested settings if absent. Model setters move their string or aggregate
inputs. Favorite identity compares provider and model only, deliberately
ignoring thinking, effort and speed; updating affects the first matching
favorite or the matching default model. Callback owners are consumed and
released even when no model matches.

Per-tool permissions create the required nested entries. Allow/deny additions
deduplicate exact patterns without overwriting an existing case-sensitivity
choice. Sandbox host replacement retains the supplied spelling and ordering;
this source does not parse or validate host patterns. Write-path insertion
compares canonical paths when known, keeps an existing covering grant, removes
covered descendants, then appends the new grant. The imported native path
comparison retains component boundaries and platform-specific semantics.

The threshold visitor accepts strings, signed/unsigned integers and floating
point values exactly as the source does; semantic threshold validation belongs
to the consuming settings module. Its serializer retains percentages and
unparseable text as strings and emits a signed 64-bit integer only after exact
decimal parsing, including leading plus signs and overflow checks. Floating
visitors use the shortest round-trip decimal with Rust Display's nonexponential
spelling. Custom schema functions retain the original alternatives, required
fields, 16 provider suggestions plus the arbitrary-string branch, and all 24
profile tool names with additional properties disabled.

Config-option values retain their untagged string/boolean representation,
borrowed string access, replacement merge and Display spelling. A grant
deserializes from a bare path or an object with required `requested` and optional
or null `resolved`. It serializes to a string when unresolved and an object
when resolved. Unknown object fields remain ignored as in the source.

## Ownership

`SharedString` wraps a real `sync.arc.Arc[string]`; profile identifiers and
map keys preserve shared allocation identity. `SharedMap[T]` keeps unique
Arc-owned keys in insertion order, providing the source IndexMap order and
compatible HashMap key lookup. Replacing a key's value retains its original
owner and position.

Scalar options use V options. Owning optional payloads use `Maybe[T]`, whose
private array contains zero or one values. This avoids copying a payload out
of a mutable option while retaining absence, moves, replacement destruction
and deep Clone behavior. `ExtendingVec[T]` appends independently cloned values.
Settings structs that are not Rust Copy types are explicitly owning.

String, path, server-map and network-list getters use lifetime-bound borrowed
references. Paths retain owned native bytes/code units rather than a display
string. An explicit PathBuf destructor makes the current compiler enforce the
canonical-path loan through an owning aggregate; the negative fixture rejects
returning that reference from a local grant. The destructor releases the path
buffer. One-shot model callbacks use an owned native capture with explicit,
idempotent scoped release, matching Rust FnOnce cleanup on matched and unmatched
paths. Native capture counters and Arc/Weak assertions check actual destruction.

## Imported placeholders

`PathHost` is a required typed boundary for imported std::path and Serde path
operations: native `starts_with`, path serialization, and path deserialization.
Implementations must preserve native encoding and Rust platform semantics;
the included POSIX fixture only supplies controlled paths for behavior tests.
The canonical selection and minimal-grant algorithm remain local V code.

`PixelSetting`, `DockPosition`, and `ModelSpeed` are typed sibling declarations.
ModelSpeed preserves an opaque native value because this source only stores it.

The source's imported derive macros remain required adapters through
`DeriveHost[T]`: Serde, Schemars, `with_fallible_options`, and generated MergeFrom.
All callback fields are required; no default success implementation is supplied.
The native adapter must implement the original field aliases, transparent
server map, tagged custom/registry variants (`extension` aliases `registry`),
`command` field rename, skipped empty vectors/maps, defaults, fallible options,
schema skips/ranges and two-decimal optional temperature serialization.
`agentcontent_translation.json` retains every source Serde/Schemars attribute
with its exact line, alongside the complete typed V layout. These imported
macro expansions are not claimed as a working V JSON settings loader.

All custom serializers, visitors, schemas, Display implementations, setters,
deduplication and source-local merge behavior are implemented in V. No custom
source function is replaced with a placeholder.

## Validation

Initial focused validation used unmodified V 0.5.3
`c3eb07b214707c70793bfcede8198059c8bb599b`, with `-ownership -gc none
-no-skip-unused`. It checks exact pinned function/comment coverage, all
production declarations, behavior groups, intended move/escape rejections and
an imported Arc/borrow positive fixture. Targeted AddressSanitizer checks run
the behavior binary with leak scanning disabled and native release assertions
enabled. This validates the translation; a full settings loader still requires
the imported derive and path adapters above.

```sh
V_COMPILER="$PWD/build/toolchain/v/v" \
  python3 scripts/validate_top400_batch7.py --module agentcontent
```

The final batch receipt records the subsequent complete focused-gate rerun on
unmodified V `7fc5ca674a0125a474fe0ad675900eb31a481c76`. The earlier sanitizer
result retains its original compiler revision in the batch report.
