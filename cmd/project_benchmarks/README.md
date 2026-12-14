# Project search benchmark

Build from the repository root with the managed V compiler. The build needs PCRE2 headers and the 8-bit library. The local command needs ripgrep (`rg`) on PATH.

```sh
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
"$V_COMPILER" -ownership -gc none -o build/project_benchmarks cmd/project_benchmarks
build/project_benchmarks -q SearchQuery --whole-word projectsearchquery projectsearchcore
build/project_benchmarks -r -q 'fn [a-z_]+' --case-sensitive projectsearchquery
```

Use `--include-ignored` to include ignored files and `--` before worktree paths that start with a dash. On Homebrew systems, add the PCRE2 prefix's `include` and `lib` directories to `CPATH` and `LIBRARY_PATH` if the compiler cannot locate them.

The standalone adapter lists files with `rg --files` before starting the clock. It reads UTF-8 files without NUL bytes sequentially and uses `projectsearchquery` for matching. Timings include file reads. They exclude GPUI startup and worktree discovery. The local adapter has no SSH transport. Embedders can provide remote project and askpass services through `projectbenchmarks.Host`.

The first-match time follows the upstream benchmark and measures the first result event. Hosts that emit scan progress may report this time before the first matching buffer. Only buffer events count toward files and excerpts.

Whole-word regex searches follow the query engine's boundary rules. For example, `ca[t]` can match the first three letters of `cats` because the pattern ends in a bracket. Use an explicit trailing `\b` when needed.
