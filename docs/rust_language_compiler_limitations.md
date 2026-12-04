# Borrowed string result adaptation

Validation used unmodified V 0.5.2 at `bd8add2a9f4aafe06f3fa2e1d6d0cdcf48d63365` with `-ownership`.

The first implementation mapped Rust `Option<&str>` directly to `?&'a string`, returning an addressed substring of the borrowed package-id input. Positive value tests passed, but ownership negatives demonstrated that this compiler accepted moving the source while the returned reference was live and returning the reference from the local source's scope. The generated C passed the source directly to the consuming function and subsequently dereferenced the returned substring; it did not copy the source to retain safe storage.

A minimal alternative using a lifetime-bearing aggregate holding the original string reference also accepted the source move. Adding `Owned` or a string-owning `Drop` wrapper did not make the source-move rejection reliable in those probes. These alternatives are not exported by this port.

The public `package_name_from_pkgid(pkgid &string) ?string` therefore borrows its input and returns an **explicit independently owned copy** of the selected package-name substring. Parsing, trimming, separator selection, and failure behavior are unchanged. This adds a small allocation compared with Rust's borrowed result. It avoids publishing an unsafe reference through a boundary the current checker does not enforce.

The private `split_off_suffix['a]` helper retains its explicit borrowed lifetime; its reference is used only while the input remains alive within the parser, and no reference escapes the public function. Actual exported boundaries are validated: owned binaries, shared Host handles, and the returned package name cannot be reused after a consuming call. A positive regression retains a package name after its original source leaves scope.

No ownership diagnostic is disabled, no unsafe block was introduced, and the compiler was not patched or downgraded. The rejected alternatives are recorded as a compiler limitation rather than counted as passing ownership checks.

## Owned local cleanup in nested returns

The native path regressions exposed duplicate cleanup in the same compiler revision: generated C freed the same owned `parent` string descriptor twice before the successful return from the `mod` branch of `test_fragment`. The V runtime printed `double string.free() detected`; its descriptor guard prevented a second C allocation free. The scripted native-path test handler also exposed cleanup crossing match-arm scopes.

The port expresses the `mod` calculation in the private `module_test_fragment` function, and scripted parent/file-name replies in separate test helpers. This keeps each owned local in a function scope, preserves source decisions, and avoids the faulty nested cleanup shape. No compiler change or diagnostic suppression is used. Both native and sanitizer validation scripts reject V double-free diagnostics as well as sanitizer errors, even when the program exits successfully.
