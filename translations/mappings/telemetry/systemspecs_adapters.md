# System specifications (rank 996)

Source: `crates/system_specs/src/system_specs.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb` (GPL-3.0-or-later).
The translation map covers all seven production functions and eight original
comment tokens. Comments are translated in place and preserved in the source
ledger.

`AppSnapshot` supplies version/channel state from the application or the
`releasechannel` adapter. It must supply `development_or_nightly` only for the
Dev and Nightly channels, the exact channel display name, and the full commit
SHA. The two constructors preserve commit filtering, platform GPU selection,
bundle precedence, memory/architecture collection, and report formatting.
The Rust GUI constructor's background body only moves already-collected data;
the V constructor returns that ready value directly.

## Native boundaries

`SystemHost` exposes sysinfo memory collection, target architecture, compile-time
and runtime bundle values, debug-build status, the upstream `human_bytes`
formatter, filesystem operations, the PCI ID database, and `vulkaninfo` process
execution. `run_vulkaninfo` runs `vulkaninfo --summary`; its returned stdout must
use Rust-compatible UTF-8 loss replacement. A nonzero child exit code still
returns its stdout, while process-launch failure produces the source failure
text. Non-Linux/FreeBSD hosts return no stateless GPU text.

`read_dir` returns successfully read entry names, excluding per-entry errors;
failure to open the directory is an error. `read_link` returns a path whose
final component can be converted to UTF-8, failing otherwise. Filesystem and
PCI lookup failures retain the source skip/fallback behavior. GPU entries are
deduplicated by PCI address, optional driver name, and optional driver version,
without discarding different drivers at one PCI address. PCI IDs require a
lowercase `0x` prefix and exactly four hexadecimal digits.
Path components, driver versions and PCI IDs trim Rust's Unicode White_Space
set, including NBSP and the U+2000/U+3000 spaces, rather than only ASCII space.

`MissingSystemHost` returns explicit errors for native queries. Environment
lookup is implemented using V's OS module; absent compile-time metadata stays
absent. It cannot fabricate memory, architecture, GPU, or PCI information.

Inputs are borrowed snapshots; independent strings/maps are cloned only where
they are retained, and returned reports/GPU arrays own their storage. Rendered
report data can be copied to the clipboard by the application's UI2 host using
the translated `CopySystemSpecsIntoClipboard` action.

Compile and test with `python3 scripts/validate_top1000_tail20.py --module systemspecs`.
It compiles test files directly in ownership mode, avoiding the upstream
`vtest` helper's own ownership errors. Native services need a
connected `SystemHost`; no process or sysfs access is simulated as successful.
