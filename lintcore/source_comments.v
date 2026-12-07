// SPDX-License-Identifier: GPL-3.0-or-later
module lintcore

// All original production comments retained for source traceability.
// Rust line 42
// ---------------------------------------------------------------------------

// Rust line 43
// Boilerplate: export the dylint ABI version symbol.

// Rust line 44
// ---------------------------------------------------------------------------

// Rust line 47
// ---------------------------------------------------------------------------

// Rust line 48
// Registration: a single entry point that hands both lints to the compiler.

// Rust line 49
// ---------------------------------------------------------------------------

// Rust line 72
// ===========================================================================

// Rust line 73
// Lint A — SHARED_STRING_FROM_STR_LITERAL

// Rust line 74
// ===========================================================================

// Rust line 77
/// ### What it does

// Rust line 78
///

// Rust line 79
/// Flags `gpui::SharedString` values constructed from a string literal by

// Rust line 80
/// any path other than `SharedString::new_static`.

// Rust line 81
///

// Rust line 82
/// ### Why is this bad?

// Rust line 83
///

// Rust line 84
/// `SharedString` wraps a `SmolStr`. `SmolStr::from` either copies the

// Rust line 85
/// bytes into inline storage (literals ≤ 23 bytes) or allocates a fresh

// Rust line 86
/// `Arc<str>` on the heap (literals > 23 bytes). `SharedString::new_static`

// Rust line 87
/// does neither: it stores the `'static` pointer directly. For a string

// Rust line 88
/// literal the constant-pointer path is always available and strictly

// Rust line 89
/// cheaper.

// Rust line 90
///

// Rust line 91
/// This lint fires on `SharedString::from("…")`, `SharedString::new("…")`,

// Rust line 92
/// `<SharedString as From<_>>::from("…")`, and `"…".into()` whose inferred

// Rust line 93
/// target type is `SharedString`. It does not fire on

// Rust line 94
/// `SharedString::new_static(…)`.

// Rust line 95
///

// Rust line 96
/// The lint distinguishes two tiers of wastefulness:

// Rust line 97
/// * Literals > 23 bytes trigger a heap allocation per call site, flagged

// Rust line 98
///   at full severity.

// Rust line 99
/// * Literals ≤ 23 bytes "only" pay a memcpy; still strictly worse than

// Rust line 100
///   `new_static`, but cheaper to leave alone.

// Rust line 101
///

// Rust line 102
/// ### Example

// Rust line 103
///

// Rust line 104
/// ```ignore

// Rust line 105
/// let s: SharedString = SharedString::from("Right-click for more options");

// Rust line 106
/// let t: SharedString = "hello".into();

// Rust line 107
/// ```

// Rust line 108
///

// Rust line 109
/// Use instead:

// Rust line 110
///

// Rust line 111
/// ```ignore

// Rust line 112
/// let s = SharedString::new_static("Right-click for more options");

// Rust line 113
/// let t = SharedString::new_static("hello");

// Rust line 114
/// ```

// Rust line 122
/// Maximum number of bytes that `SmolStr` (and therefore `SharedString`) can

// Rust line 123
/// store inline on 64-bit targets. Literals larger than this trigger an

// Rust line 124
/// `Arc<str>` allocation on every conversion.

// Rust line 125
///

// Rust line 126
/// Source: `smol_str` v0.3's `INLINE_CAP`. See

// Rust line 127
/// <https://docs.rs/smol_str/0.3.6/smol_str/>.

// Rust line 132
// Do not descend into macro-expanded code: we'd be suggesting edits to

// Rust line 133
// spans the user cannot actually touch.

// Rust line 151
/// A string literal the user wrote and that we are confident we can replace.

// Rust line 153
/// The literal's decoded contents.

// Rust line 155
/// The span of the full expression that should be replaced (e.g. the whole

// Rust line 156
/// `SharedString::from("x")` call), not just the literal token.

// Rust line 165
// `SharedString::from(lit)`, `SharedString::new(lit)`, or any other

// Rust line 166
// associated/trait function resolving onto `SharedString` with a

// Rust line 167
// single string-literal argument.

// Rust line 180
// `lit.into()` where the target type is `SharedString`.

// Rust line 195
/// Extract the contents of a string literal expression, peeling through a

// Rust line 196
/// single layer of reference if the user wrote `&"lit"`.

// Rust line 211
/// Returns the `DefId` of the function being called, if `func` is a direct

// Rust line 212
/// path to a function or associated function. This handles both

// Rust line 213
/// `Type::method(...)` syntax (including type-relative paths that resolve

// Rust line 214
/// through `typeck_results`) and free-function paths.

// Rust line 225
/// True if `def_id` names a `SharedString` constructor that we treat as a

// Rust line 226
/// wasteful alternative to `SharedString::new_static` when passed a string

// Rust line 227
/// literal.

// Rust line 228
///

// Rust line 229
/// This covers two distinct resolutions rustc produces for these call sites:

// Rust line 230
///

// Rust line 231
/// * `SharedString::new("x")` resolves to the inherent associated function

// Rust line 232
///   on `impl SharedString`. The impl's `Self` type is `SharedString`.

// Rust line 233
/// * `SharedString::from("x")` resolves to the trait method

// Rust line 234
///   `core::convert::From::from`. The impl is not recorded on the `def_id`

// Rust line 235
///   itself; we instead verify the enclosing trait is `From` and rely on the

// Rust line 236
///   caller having already checked that the call's result type is

// Rust line 237
///   `SharedString`.

// Rust line 238
///

// Rust line 239
/// `SharedString::new_static` is explicitly exempted because it is the

// Rust line 240
/// preferred alternative.

// Rust line 255
// The caller has already asserted that the call's result type is

// Rust line 256
// `SharedString`, so a `From::from` call resolving here is

// Rust line 257
// equivalent to `<SharedString as From<_>>::from`.

// Rust line 264
/// Match the canonical definition path of `gpui_shared_string::SharedString`.

// Rust line 265
/// Re-exports through `gpui` resolve back to the same `DefId`.

// Rust line 286
// Use the original source text for the replacement where possible so we

// Rust line 287
// preserve raw-string syntax, escapes, etc. Fall back to debug-formatting

// Rust line 288
// the decoded contents if the source is unavailable (e.g. macro-generated).

// Rust line 327
/// Given a snippet like `SharedString::from("hi")` or `"hi".into()`, extract

// Rust line 328
/// the first embedded string literal token (including any `r#"..."#` prefix)

// Rust line 329
/// so we can paste it back unchanged. This is a best-effort scanner and

// Rust line 330
/// returns `None` when the snippet has no literal or an unterminated one.

// Rust line 335
// Raw string: optional `b`, then `r`, then `#`*, then `"`.

// Rust line 349
// Scan for closing `"` followed by the same number of `#`.

// Rust line 368
// Regular string: optional `b`, then `"`, until matching unescaped `"`.

// Rust line 392
// ===========================================================================

// Rust line 393
// Lint B — ASYNC_BLOCK_WITHOUT_AWAIT

// Rust line 394
// ===========================================================================

// Rust line 397
/// ### What it does

// Rust line 398
///

// Rust line 399
/// Flags `async { … }` and `async move { … }` blocks whose body contains

// Rust line 400
/// no `.await` expression at their own nesting level.

// Rust line 401
///

// Rust line 402
/// ### Why is this bad?

// Rust line 403
///

// Rust line 404
/// An async block without an `.await` wraps synchronous code in a `Future`

// Rust line 405
/// state machine for no benefit. The state machine adds binary size, and

// Rust line 406
/// the indirection may hide the fact that the code never actually yields.

// Rust line 407
/// Either the `async` should be removed (the code is synchronous), or a

// Rust line 408
/// missing `.await` is a bug.

// Rust line 409
///

// Rust line 410
/// ### Example

// Rust line 411
///

// Rust line 412
/// ```ignore

// Rust line 413
/// let future = async { compute_something() };

// Rust line 414
/// ```

// Rust line 415
///

// Rust line 416
/// Use instead:

// Rust line 417
///

// Rust line 418
/// ```ignore

// Rust line 419
/// let value = compute_something();

// Rust line 420
/// ```

// Rust line 434
// Match only async blocks — not async function bodies or async closures.

// Rust line 448
// Trait impls are constrained by the trait's signature. If the trait

// Rust line 449
// requires a method that returns a future, the implementor must produce

// Rust line 450
// an async block even when their implementation has nothing to await.

// Rust line 477
/// Walks the body of an async block looking for `.await` expressions. Tracks

// Rust line 478
/// nesting depth so that an `.await` inside a *nested* async block is not

// Rust line 479
/// attributed to the *outer* block.

// Rust line 524
// ===========================================================================

// Rust line 525
// Tests

// Rust line 526
// ===========================================================================
