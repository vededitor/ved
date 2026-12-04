# Shell command parser translation

Rank 181, `crates/shell_command_parser/src/shell_command_parser.rs`, at the
revision in `top 200.txt`, is translated into `shellcommandparser`.
All 51 production functions and 31 source comments are covered. The original
inline tests are outside the queue's production scope; the focused V tests
exercise normalization, prefix display boundaries, redirects, nested
substitutions, parameter fields, compound ordering, and fail-closed validation.

## Ownership

The AST owns its strings, arrays, and nested children. `IClone` provides explicit
independent copies for the Rust `Clone` behavior. Traversals take immutable
references; command extraction exclusively borrows a mutable output array.
`first_simple_command['a]` returns a reference with the program's lifetime.
Returned normalized strings, token arrays and prefix records transfer ownership
to their caller. No compiler patch or ownership exemption is used.

## External dependency

`ParserHost` is the typed boundary for `brush_parser::Parser::parse_program` and
`brush_parser::word::parse`. Both default callbacks fail explicitly. With no
adapter, string APIs return `none` or `.unsupported`; they never classify an
unparsed input as safe. The AST structures preserve every variant traversed by
the Rust source, including every `ParameterExpr` field that can hide a command
substitution. A native parser supplies owned ASTs and word pieces, including
the original byte ranges used by normalization and display-prefix slicing.

The portable module does not execute shell commands. Security classifications
describe whether shell expansions are static; `.safe` does not mean a command's
effects are harmless. The precedence is identical to the source: any unsafe
component wins, then unsupported, then safe.

## Validation

Refresh upstream V using `bash scripts/update_v.sh`. From the repository root:

```sh
export TMPDIR="$PWD/build/tmp"
export V_COMPILER="$PWD/build/toolchain/v/v"
"$V_COMPILER" -ownership -W -gc none -cc gcc -nocache -no-parallel \
  -no-skip-unused -shared -o build/libshellcommandparser.so shellcommandparser
"$V_COMPILER" -ownership -W -gc none -cc gcc -nocache -no-parallel \
  -o build/shellcommandparser_test shellcommandparser/behavior_test.v
build/shellcommandparser_test
```

The production shared-library build has passed on unmodified V 0.5.2,
`94e0969dbedad6922644123ceaf18ee55919e719`. Test status is recorded separately;
the fixture parser is confined to tests and is not a general shell parser.
