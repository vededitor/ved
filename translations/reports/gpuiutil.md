# GPUI utilities (`gpuiutil`)

Rank 601 maps `crates/gpui_util/src/lib.rs` at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The production inventory covers lines 1–602 and 619–641; the standalone TypeId test and its nested helper are tests, not production.

The module implements Windows command flags and the full eleven-location PowerShell search, version/preview parsing, architecture alternatives, Scoop overrides, MSIX, dotnet tools, PATH and legacy Windows fallbacks. It retains successful and unsuccessful searches and logs the cmd fallback only once. `ShellCache` and `Measurements` are explicit shared application services replacing Rust module statics: the host must retain one instance of each for the application and pass clones to consumers. Their Arc-owned mutex state preserves synchronized once-initialization. Native environment/filesystem/PATH/log/clock access is supplied through typed borrowed interfaces.

The numeric helpers preserve UTF-8 boundary bits, signed-zero normalization, native-endian first-eight-byte TypeId hashing, and post-increment. A scalar mutable reference is represented by `Counter[T]` because V disallows mutable scalar parameters. Numeric V types implement the addition used by the Rust Copy/From<u8>/AddAssign bound. A V application with a custom Rust-style numeric wrapper should supply its corresponding V numeric representation. The bottom-N routine performs selection before truncation and stable sorting of the surviving prefix; equal-key prefix selection remains unspecified, as in Rust's unstable selection. This port uses median-of-three quickselect and insertion sorting rather than the Rust standard library's internal algorithm, so performance characteristics can differ for very large arrays.

## Results, futures and callbacks

`Diagnostic` carries the native error's complete alternate Display and Debug forms separately. The module computes log targets, module paths, source file and line itself, including Windows slash normalization and repeated `.rs` trimming. Native logger access and capture of a runtime backtrace are the only logging boundaries. Explicit `Location` and `debug_assertions` arguments replace Rust caller-tracking and build-profile macros. V's immediately invoked functions/closures and result/option propagation replace `maybe!`; it requires no runtime placeholder.

`ResultValue[T]` and the polling wrappers own their outputs. Generic futures are retained in private fixed-length heap arrays and never moved between polls, representing Rust's pinned inner storage. Pending stays pending, successful output moves out, and each error path uses the correct Display or Debug representation and original caller. The native future type provides `poll(mut PollContext)`; its implementation must honor the native executor's wake-token contract. There is no erased callback interface or unchecked borrowed capture in these wrappers.

`Deferred[F]` owns a concrete action implementing `run()`. Drop runs it once; consuming `abort()` releases its capture without running it. Generic local destruction on this compiler required explicit `drop_owned` in `measure` and an explicit owner Drop in `abort`; native counters verify these paths as well as ordinary scope cleanup, repeated explicit Drop, and future payload cleanup. The named `Command.program['a]` borrow cannot outlive its owner.

## Validation

The rank-600 gate compiles production under the unmodified compiler with `-ownership`, runs eight behavior groups, imported positive controls, moved-deferred/moved-future rejections and an owner-borrow escape rejection, and repeats all runnable checks with ASan/UBSan. Tests exercise the upstream diagnostic/backtrace assertions plus Windows search/caching, measurement caching, exact callback release, native endian hashing, signed zero and NaNs, sorting limits, and owned sort elements. Native OS operations are deterministic adapters in tests; this is not an end-to-end Windows process test.

```v
import gpuiutil

command := gpuiutil.new_std_command('sh'.to_owned(), false)
assert *command.program() == 'sh'
assert command.flags() == 0
```

Discovered PowerShell paths are trimmed with the exact Rust Unicode whitespace set; the path search test includes nonbreaking and ideographic spaces.
