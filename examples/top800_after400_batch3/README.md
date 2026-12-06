# Ten-module ownership integration example

This executable links all ten translations in the third after-400 batch and
checks their public APIs together with V ownership checking enabled.

| Module | Executed behavior |
| --- | --- |
| `vscodethemeconverter` | Convert a dark theme while retaining an explicitly cloned source |
| `filterlanguages` | Build language mappings from supplied TOML assets and detect a JSON cursor path |
| `gpuiqueue` | Transfer owned strings through a FIFO priority queue and drain after sender destruction |
| `customhighlights` | Split text into styled chunks with a supplied deterministic overlay callback |
| `canonicalpath` | Pin the working directory's inode, share its descriptor, and consume one owner |
| `forgejohost` | Parse a Git remote and construct branch and selected-line URLs |
| `excerptranges` | Compute the cursor line and the complete set of legacy excerpt budgets |
| `apcacontrast` | Check contrast polarity and adjust a foreground to a minimum contrast |
| `utilmarkdown` | Format retained text and parse a local Markdown source-position fragment |
| `mermaidaccentcolors` | Add an accent class to a supplied SVG event stream |

The example uses in-memory assets and supplied callbacks. Forgejo exercises URL
construction without invoking its HTTP adapter. Native canonical-path identity
checks run on Linux; other hosts exercise the pure path-shape policy until their
canonicalization callbacks are connected.

The small theme fixture supplies editor colors but no syntax-token colors, so
the converter also emits its preserved missing-syntax diagnostics to stderr.
These diagnostics are expected for that fixture.

From the repository root, using the current unmodified ownership compiler:

```sh
mkdir -p build/tmp
export TMPDIR="$PWD/build/tmp"
export V_COMPILER="$PWD/build/toolchain/v/v_ownership"
"$V_COMPILER" -ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused \
  -o build/top800_batch3_example examples/top800_after400_batch3/main.v
build/top800_batch3_example
```

A successful run prints:

```text
top800 after-400 batch 3: all 10 module integration checks passed
```

The batch validator includes this executable in its complete normal and
ASAN/UBSAN gates. The standalone integration run records its exact commands,
outputs, compiler revision, and example fingerprint in
`build/top800_after400_batch3_integration/integration.json`.
