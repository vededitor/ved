# Core utility translation

`utilcore` translates rank 282, `crates/util/src/util.rs`, at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The source map covers all 51
production functions/declarations and 136 production comment tokens. Its
ranges are 1–170, 195–603 and 651–1041. The standalone `#[test]` function and
inline Rust test module are excluded; the production asset macros, range
implementations and connection-result suffix remain included.

## Local algorithms

The module preserves Unicode character boundaries for truncation, Rust's
line splitting and exact byte-limit rules, exact `os-release` key parsing,
sorted bounded insertion, both wrapping iterators, both range implementations,
four distinct recursive JSON merge rules, numeric-prefix comparison,
contiguous emoji coverage, byte-range splitting, default dispatch and all
connection-result branches.

The source's edge cases are intentional: truncation retains `max_chars`
characters before or after adding the ellipsis; line truncation replaces the
last selected line even when the input contains exactly the requested number
of lines; byte truncation is strictly shorter than the limit, while complete
line truncation may include a newline at the limit. Zero line limits and
character limits below five assert the source's debug preconditions.
`str::lines` removes a single CR only as part of CRLF and preserves standalone
CR characters.

`extend_sorted` consumes an owning sequence and uses the supplied comparator
for binary searches. It updates the lower search bound only for absent items,
matching the source, and moves inserted values into the destination. Wrapping
results are lazy stateful iterators, including the source's right/left
alternation, exhaustion and overlap limits. Generic endpoint methods copy
primitive values and explicitly clone owning values. Endpoint comparisons
must provide the total ordering required by Rust's `Ord` bound.

`Json` is a typed recursive value representation for both imported JSON
libraries. The adapters preserve source object iteration order and normalize
numbers into the native unsigned-integer, negative-integer or floating-point
variant. Integer magnitudes remain exact. Array union compares numbers by
variant and value, including equal floating-point positive and negative zero.
Lenient merging appends arrays; ordinary merging replaces them; union appends
only absent values. Non-null merging recursively creates objects, preserves
existing values against null, and inserts a new non-null object wholesale.

## Imported operations

The required interfaces contain imported operations, with no production
implementation that silently succeeds.

| Interface | Required native behavior |
| --- | --- |
| `PlatformHost` | OS classification; effective/current UID; environment access; getrlimit/setrlimit and errno; sysconf/getpwuid_r; filesystem and path primitives; shell escaping and capture; command pre-exec registration; setsid; logging and process exit. |
| `EnvironmentFuture` | Own an imported shell-capture future. Pending polls register a wake; ready polls return independently owned environment entries; drop cancels and releases native captures. |
| `AssetHost` | Current executable/directory, native path operations, filesystem existence/read, the imported rust-embed glob matcher and file enumeration, and the compile-time embedded file set supplied by the build adapter. |
| `UnicodeHost` | Rust unicase comparison, regex construction, and ordered non-overlapping byte ranges from Regex::find_iter. The regex uses the Unicode Emoji property and U+200D; the implementation must preserve that property. |
| `default_value` factory | Dispatch the concrete type's imported Rust Default implementation. An explicit typed factory preserves custom defaults. |

OS decisions remain in V. The file-limit algorithm preserves a higher
inherited soft limit, clips the initial target to the hard limit, retries only
EINVAL with the source's halving formula, and stops at soft + 1. Passwd checks
preserve missing-entry, status and UID error order. An existing valid SHELL
overrides the passwd entry. Shell capture starts on the first task poll,
continues after logging a passwd lookup failure, uses the home directory,
and omits SHLVL while importing all other entries. The pre-exec action calls
setsid and deliberately ignores its return value. The native callback must
remain signal safe. `exit_process` must terminate the real process.

CLI lookup preserves each platform's candidate order, canonicalization errors
are skipped, and a candidate equal to the Zed executable is rejected. Linux
shell-path lookup removes ` (deleted)` only when the executable path is no
longer a file. Native path adapters retain non-UTF-8 path representations via
`Path.native`; `display` is not a replacement for native path identity.
`file_name_utf8` returns no value when the filename is not valid UTF-8.

## Asset modes and caches

`fs_embed` records the source macro's crate-relative and repository-relative
paths, include/exclude lists, and build flags. Release and debug-embed builds
use the compile-time asset adapter. Ordinary debug builds search the checkout
at runtime. Both inherent and trait-equivalent get/iter entry points are
implemented. The native build adapter must produce the same embedded set and
metadata as the imported derive, including glob filtering.

The repository-root cache tests the executable launch path, its canonical
form, and the current directory in that order, walking each one's ancestors
until a `.git` entry exists. The existence test accepts both files and
directories. Both a found root and absence are cached. Filtering precedes a
debug get's repository requirement; iter returns an empty list without a
repository; accepted get panics without one, as in the source. Read errors
return no file.

Application-owned SharedCell caches replace process-static OnceLock and
LazyLock values. Keep one cache per application lifetime and clone the owner
when sharing it. The Arc-owned read/write lock serializes initialization and
preserves both successful and empty cached states. Calls made during cache
initialization must not reenter the same cache.

`asset_str` validates strict UTF-8 and produces an owning Text from the
selected file. This normalizes the source's borrowed/owned Cow alternatives
to independently owned V text. Callers borrow a view with an explicit lifetime
through Text.view; they must clone text intentionally to retain an independent
string. This changes allocation strategy, not asset contents, error behavior
or native file cleanup.

## Ownership and validation

Native resources require a release callback and use actual sync.arc owners.
Handle, Path, EmbeddedFile, Text, commands and capture tasks have explicit
destruction. Returned views and split segments carry apostrophe lifetimes.
The limited unsafe blocks release owned containers or access cache state
under its live write guard. Native handles retain imported payloads and are
never represented as unowned raw IDs.

ConnectionResult stores one successful value or one error in typed owning
carriers because V does not accept a result-typed function argument. The
carrier contract is exactly one of these alternatives. Consumption moves the
successful value to its caller, or returns the source's timeout/reset/error
message. Rust's generic error payload crosses the adapter as its message. ContextError
retains an added context separately from its cause, preserving the source
Display message; debug_message exposes both.

Run the focused batch gate:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top400_batch6.py --module utilcore
```

It audits source and comments, builds all production declarations with
ownership, runs behavior groups and checks intended move/borrow rejection
fixtures. Native fixture adapters exercise protocol boundaries; a real OS
shell, asset build, Unicode library and application integration require the
interfaces described above.

The final focused gate passed with unmodified V 0.5.2 at
`1bb7dc1e0159a18ec032dca0f11efe6f75504382`: all 51 source functions,
136 comment tokens, every production declaration, 20 behavior groups, two
expected rejection fixtures and one positive fixture. All three behavior
binaries passed AddressSanitizer with `detect_leaks=0:halt_on_error=1`;
the platform binary was rebuilt and rerun after the final error-context
parity adjustment. Exact native counters cover complete Path/EmbeddedFile
release during cached asset lookup, one regex construction/destruction, and
shell-future release. These counts supplement the sanitizer's invalid-access
and double-free checks; leak detection was disabled for the V runtime.
