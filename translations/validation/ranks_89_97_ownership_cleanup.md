# Ownership cleanup in ranks 89 and 97

The SSH and WGPU ports compile with the unmodified V ownership compiler at
`58cece9a8099580f3df35101b5d5208a4a884497`. The complete compiler provenance and
build flags are recorded in [ranks_89_97_toolchain.json](ranks_89_97_toolchain.json).
The source adapters retain V ownership checking; they do not disable checks or
patch the compiler.

## Imported method cleanup

An independent runtime check found that this compiler omits automatic cleanup of
owned parameters and local variables in methods declared in an imported module.
The equivalent free function cleans up the same values on the same error path.
A method declared in `module main` also cleans them up. This is observable with
destructor counters and does not depend on a leak detector.

The checker and C generator use different lookup keys for imported methods.
`TypeChecker.qualify_fn_name` in `vlib/v/types/checker.v` prefixes the module name,
so the method below is recorded as `cleanupmod.Parent.failure`.
`qualify_name_in_module` in `vlib/v/gen/c/fn.v` treats any name containing a dot as
already qualified, producing `Parent.failure`. The C generator's cleanup
lookups in `stmt.v` and `fn.v` therefore miss the recorded destructor entries.
The generated C for the original reproducer contains no `Child.drop` calls in
the method and contains both calls in the free function.

### Minimal reproducer

Create `v.mod`:

```v
Module {
    name: 'repro'
}
```

Create `cleanupmod/cleanupmod.v`:

```v
module cleanupmod

pub struct Child implements Drop {
pub mut:
    id int
}

@[markused]
pub fn (mut child Child) drop() {
    if child.id != 0 {
        println('drop ${child.id}')
        child.id = 0
    }
}

pub struct Parent {
pub:
    flag bool
}

pub fn (parent &Parent) failure(input Child) !int {
    mut child := input
    local := Child{id: 2}
    if !parent.flag { return error('fail') }
    return child.id + local.id
}

pub fn free_failure(parent &Parent, input Child) !int {
    mut child := input
    local := Child{id: 4}
    if !parent.flag { return error('fail') }
    return child.id + local.id
}
```

Create `main.v`:

```v
module main

import cleanupmod

fn main() {
    parent := cleanupmod.Parent{}
    parent.failure(cleanupmod.Child{id: 1}) or { println('method failure') }
    cleanupmod.free_failure(&parent, cleanupmod.Child{id: 3}) or {
        println('function failure')
    }
}
```

Compile with the pinned ownership compiler:

```sh
v_ownership -ownership -no-skip-unused -gc none -cc gcc -o repro .
./repro
```

Observed output before the source adaptation:

```text
method failure
drop 4
drop 3
function failure
```

### Source adaptation

Keep the method's public ownership signature and forward it to a module-level
function. The helper takes the same consumed values and borrowed references;
all work and error paths that own local values live in the helper. For example:

```v
pub fn (parent &Parent) failure(input Child) !int {
    return parent_failure(parent, input)
}

fn parent_failure(parent &Parent, input Child) !int {
    mut child := input
    local := Child{id: 2}
    if !parent.flag { return error('fail') }
    return child.id + local.id
}
```

The adapted reproducer prints `drop 2` and `drop 1` before `method failure`, as
well as the two free-function drops. The adapted program also executed under
AddressSanitizer with no invalid access or invalid free. Mutating renderer and
process methods use the corresponding `mut` helper parameter; the adaptation
does not turn a borrow into a consumed value or add an implicit clone. Translation
maps record the public entry point and its implementation helper.

## Explicit destructors and aggregate cleanup

For this toolchain, a custom `Drop` implementation is responsible for its owned
fields; automatic cleanup does not follow its body. Native resource wrappers
therefore release their native token while dependencies and the host are alive,
then destroy their dependency arrays and host owners. Their disarmed token or
nil Arc makes repeated release harmless. Aggregates that need only field cleanup
use inferred ownership cleanup instead of a custom destructor.

The host's dynamic `NativeApi` implementation is an owned value. Calling its
native close operation alone does not destroy the implementation's V fields.
Each host stores its implementation in a one-element owning interface array,
borrows the entry for calls, then explicitly frees the owning array in its
destructor. A native sanitizer probe with an implementation containing its own
destructor witness and string array verified that this dispatches implementation
cleanup and releases its nested V storage. Borrowing the interface entry also
avoids boxing an extra interface header for a direct indexed method call.

Separate runtime probes verified that owning array `clear()`, map entry
replacement, and map entry deletion run nested destructors exactly once. These
operations are used for renderer state transitions and atlas cache invalidation.

## Validation boundary

The port tests use native resource counters in addition to compiler rejection
fixtures and AddressSanitizer. They exercise consumed owners, error paths,
explicit transfer, scope cleanup, retained dependencies, and host implementation
destruction. Native integrations remain explicit adapters for the unported
process, RPC, window-system, and GPU libraries.

AddressSanitizer checks here run with `detect_leaks=0`: LeakSanitizer cannot run
under the execution environment's tracing constraints. Passing AddressSanitizer
alone is not evidence of leak freedom. Destructor witnesses, resource balance
checks, and inspection of the generated cleanup cover the ownership behavior
being asserted by these ports; they do not assert that all V standard-library
allocations are leak-free.
