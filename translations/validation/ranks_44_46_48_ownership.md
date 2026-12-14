# Ownership in ranks 44, 46 and 48

These translations follow the [V ownership documentation at the validated
compiler revision](https://github.com/vlang/v/blob/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4/doc/ownership.md).
The compiler source is unmodified. Every native build and ownership check uses
`-ownership -enable-globals -nocache -no-parallel`.

The exact compiler, bootstrap dependencies and executable hashes are in
[the toolchain record](ranks_44_46_48_toolchain.json). The final commands and
results are in [the batch validation record](ranks_44_46_48_validation.json).

## Rust boundaries represented in V

| Rust boundary | V representation |
| --- | --- |
| An owned request, motion, search bar, string or collection | An owning value; passing it to a consuming parameter moves it |
| `&self` or another read-only input | A borrowed `&Type` receiver or explicit reference parameter |
| `&mut self` | An exclusive `mut` receiver or explicit mutable parameter |
| A retained independent snapshot | An explicit clone with owned descendants |
| `Arc` and `Weak` handles | Native `sync.arc` owners and weak handles, with actual retain/release behavior |
| A closure or asynchronous continuation retaining a native item | An owned capture or request containing the required strong lease; weak targets are checked when completion arrives |
| An owned stream | A consumed event source and mapper, with cancellation and destruction on close or scope exit |
| Optional owning state affected by the compiler issue below | An equivalent zero-or-one owning collection, or an explicitly acquired owning optional value |

The module guides specify the concrete APIs and the remaining native host
contracts:

- [Buffer search](buffer_search_adapters.md)
- [Vim motion](vim_motion_adapters.md)
- [OpenAI completions](open_ai_completion_adapters.md)

Missing sibling modules have typed contracts. Local production decisions run
in V; external editor, GPUI, syntax, HTTP/SSE and partial-JSON services remain
host responsibilities. Missing callbacks report an unavailable operation or
leave a continuation pending according to that contract. They do not fabricate
successful native work.

## Observed compiler behavior and source lowering

The validation checks resource lifetimes at runtime as well as rejection of
invalid ownership code. Those checks exposed the following behaviors in the
pinned compiler. The translation avoids the affected code shapes; it does not
disable ownership checks or add `unsafe` blocks.

### Local cleanup in imported-module methods

An isolated imported-module method cloned an Arc and returned its strong count.
The count remained incremented after return. An ordinary function with the
same body released its local clone correctly. The checker qualifies the
method's ownership metadata with its module name; the C generator's cleanup
lookup uses a different qualification for dotted method names. Ownership of
some method-returned values also fails to propagate to the caller's cleanup.

The translations put local owning state in ordinary functions. A thin method
wrapper is retained only where its receiver, result and call-site behavior
are supported. APIs returning owning values use ordinary exported functions
with an explicit receiver parameter where required. This changes V call
syntax while preserving the source's borrowing or consuming boundary.

The [Vim compiler note](vim_motion_compiler_limitations.md) includes a minimal
reproduction and the observed counts. Function maps include implementation
helpers so the source body remains traceable after lowering.

### Unwrapping a borrowed optional or map owner

An `if value := holder.optional_owner` binding can copy the payload's bits
without retaining its Arc, then destroy that alias at scope exit. A clone
inside the branch does not repair the unretained alias. Repeating this with
real native handles demonstrated premature release. The same aliasing occurred
when binding an owning value from an optional map lookup; a sanitizer detected
subsequent access to a freed cached-match array.

Owning optional state is represented using storage and extraction patterns
that retain the expected number of owners. Zero-or-one arrays provide an
explicit owning container and transfer through `pop()`. Where optional wire
fields remain, extraction first acquires an owning optional value before
destructuring its payload, avoiding an aliased guard binding.
Owning map lookups check membership and clone the indexed value explicitly.
Per-module tests check the relevant counts and final release rather than
relying on successful compilation alone.

### Returned raw views of shared owners

Some nested getter shapes reject escaping a local owner but fail to reject
moving that owner while the returned view is still in use. The affected raw
getter APIs are not exposed. Callers borrow the owner directly and use copied
read results when they need independent values. Negative fixtures check moves
while a direct borrow is live, and positive controls exercise valid borrowing
and cloning.

## Validation scope

The source audit compares the three complete source files with their pinned
hashes, then independently regenerates the function and comment inventories.
It checks all **180 production functions and 202 production comments**.
Inline Rust tests are excluded under `top50.txt`'s existing scope rule.

Full-module shared-library builds compile all production declarations. A
combined executable imports and calls all three modules. Focused V regression
suites exercise their translated behavior and the ownership cases described
above. Ownership compile gates require the intended source file, line and
diagnostic; positive controls must compile successfully.

`scripts/sanitize_ranks_44_46_48.sh` repeats the focused regression suites with
GCC AddressSanitizer and `-gc none` to check invalid memory accesses and frees.
Leak detection is disabled because V documents that non-builtin standard-library
allocations rely on the garbage collector. Exact native resource release is
checked separately through reference counts and release callbacks.

The earlier modules in this repository retain their separately recorded
compiler and lifetime syntax. This batch validates the three requested modules
and their combined executable; it does not establish a working native Zed GUI
or revalidate every earlier module on the new compiler.
