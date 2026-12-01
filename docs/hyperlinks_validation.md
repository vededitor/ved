# Rank 96 validation

Validated with the ownership-enabled V compiler built from unchanged upstream commit `79cad14ce7e4a03655a83452f41f3b1eb48254f6`.

The module passes `-ownership -shared -check`. The compiled behavior executable passes all eleven focused cases with `-ownership -gc none -cc gcc -cflags -pipe`; its log contains no ownership cleanup or runtime diagnostics. Coverage includes OSC8 identity/range extension, URL sanitation before containment rechecking, UTF-8 byte and wide-cell mapping, first-cell tabs, named line/column captures, delimiter trimming, regex priority, exact timeout boundaries, submillisecond disabling, normalization fallbacks, and native resource/host release order. Lazy iterator tests require exactly one native advance when the first match covers the hover point.

Five compile-negative ownership fixtures are rejected at their intended line for moved matches, terminals and search sets, or for moving/reassigning a live-borrowed match. The positive ownership executable runs successfully with independent cloned matches, scoped borrows and a terminal retaining its original host context after that construction scope exits.

Source auditing verifies the pinned Rust SHA256 and all 11 production functions, 28 exact comments, 9 macro invocations, 21 closure sites and the single derive attribute containing four traits. The combined ranks 94/96/98 audit also passes.

See `hyperlinks_validation.json` for commands and the behavior binary/log hashes, and `hyperlinks_ownership_validation.json` for each intended rejection and the positive control. The direct compiler driver does not implement a version-printing command; the recorded source revision identifies the toolchain.

The dependency adapter is deterministic test infrastructure. Passing it does not claim that an actual Alacritty terminal, native regular-expression engine or URL parser has been connected. Those missing services remain the typed contracts documented in `hyperlinks_adapters.md`.

During validation, the compiler reported duplicate string cleanup for an owning string map key cloned from one global map and used to index another global map inside a result-returning match arm. A small independent reproducer confirmed the diagnostic. The test adapter now retains compiled regex names in an indexed owning array and borrows each name for lookups, which accurately reflects the native regex-name lifetime and passes with the same unchanged compiler. No diagnostic, ownership check or cleanup path was suppressed.
