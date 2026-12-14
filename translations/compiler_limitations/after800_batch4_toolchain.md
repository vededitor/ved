# Compiler used for ranks 862–875 and 877–882

Validation uses **V 0.5.3 cd4d5e1**, source revision
`cd4d5e103842111e1f0c6f21e4f653c71c4e7b2d`, from the upstream `vlang/v`
default branch fetched for this work. The source checkout is unmodified.

The managed compiler was built by `bash scripts/update_v.sh` at
`build/toolchain/v/v`. That script uses the upstream two-stage bootstrap with
`VFLAGS='-prod -d ownership -prealloc -parallel-cc'`. No historical compiler
patches, downgraded revisions or ownership suppression were used.

Production gates use:

```sh
v -ownership -nocache -cc gcc -cflags -pipe -gc none \
  -no-parallel -no-skip-unused -W -shared -o MODULE.so MODULE
```

Behavior tests are compiled directly from their `_test.v` file and executed.
Tests containing deterministic native callback counters additionally use
`-enable-globals`; production code does not require that flag. Direct test
compilation avoids rebuilding upstream's vtest helper in ownership mode.

Sanitizer runs use GCC `-fsanitize=address,undefined` and
`-fno-omit-frame-pointer`. Leak detection is disabled. Targeted tests check
ownership identity, final resource release, Arc/Weak expiration and cancellation
where applicable. These runs do not establish a general absence of memory leaks.

The validation receipts record the actual compiler version, full source
revision, executable hash, source hashes, commands' results and log hashes.
Ownership-negative programs must fail with an ownership diagnostic; imported
positive programs must compile and run. The validator never edits the compiler.

The current upstream compiler has observed limitations around some optional
owning aggregates, resource cleanup in custom Drop implementations, and certain
borrow escapes. Ports use tested storage adaptations, explicit child cleanup
and owned snapshots where needed. Per-module adapter documents state these
choices. Passing these gates does not claim full Rust borrow-checker equivalence.
