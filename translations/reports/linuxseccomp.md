# Linux seccomp filter

Translation of rank 721, `crates/sandbox_linux/src/seccomp.rs`, from Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The map records all 11 production
functions and 67 comment tokens, with completed status before validation.

The port preserves the complete broker and denial tables, their ordering,
architecture checks, x86 x32 rejection, and the reviewed syscall cutoff at 463.
It emits classic BPF instructions for all four action variants, including nested
masked membership tests and both halves of a 64-bit pointer argument. Both
x86_64 and AArch64 syscall tables are explicit; their values were checked against
the Linux UAPI architecture headers. The same source-defined syscall numbers
434, 435, 437, 439, 440 and 452 are shared by both architectures.

The Rust static action graph is represented by an owning immutable V tree.
Compilation borrows its arrays and child nodes. `FilterProgram` owns the emitted
instructions, and `into_instructions` consumes that owner. Installation borrows
the program and retains an actual `sync.arc.Arc` owner of its native adapter.
`Listener implements Drop` closes its descriptor once and explicitly releases
the adapter owner. `into_raw_fd` consumes the listener and transfers responsibility
for the descriptor to its caller, matching the corresponding owned descriptor
operation. Error paths release the adapter owner without claiming a descriptor.

`InstallApi` is the boundary for missing `prctl`, `seccomp`, and descriptor-close
integration. The source ordering is retained: set no-new-privileges, first request
both listener and killable-receive flags, retry without killable-receive only on
`EINVAL`, and preserve the final errno. The `new_installer` constructor is explicitly
unsafe because current V cannot prove that an erased interface implementation owns
all its captures. Its contract requires owned captures and valid native resources;
the backend must perform installation only in the intended child process.

Tests interpret the emitted instruction stream as data and use a recording native
adapter. They never install a filter on the test process or the shared tool runtime.
They cover architecture guards, full-width pointer checks, broker classifications,
socket restrictions, namespace flags, all fixed refusals, fallback/error ordering,
descriptor cancellation, and shared-owner release counts. Ownership fixtures check
program moves, listener moves, safe borrowing, and rejection of an unsafe native
adapter construction outside an unsafe block.

This module translates the source filter, not the surrounding sandbox. In
particular, the source's remaining write-capable path operations still depend on
read-only mounts; the retained TODO calls for brokering those operations. A native
supervisor, mount setup, and child-process integration remain external dependencies.
