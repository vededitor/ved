// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

// Exact upstream production comments; adapted explanations accompany the V logic.

// lsp_command.rs:L48:C001
// // Exact match or hierarchical match

// lsp_command.rs:L105:C002
// /// Returns whether the given static or dynamic capability supports this request.

// lsp_command.rs:L325:C003
// /// We cannot blindly rely on server's capabilities.diagnostic_provider, as they're a singular field, whereas

// lsp_command.rs:L326:C004
// /// a server can register multiple diagnostic providers post-mortem.

// lsp_command.rs:L676:C005
// /// Follow-up requests operate on a server-issued item, so the server's support is

// lsp_command.rs:L677:C006
// /// already proven and no capability gate applies.

// lsp_command.rs:L818:C007
// /// Follow-up requests operate on a server-issued item, so the server's support is

// lsp_command.rs:L819:C008
// /// already proven and no capability gate applies.

// lsp_command.rs:L1231:C009
// // Only a store that runs the servers can judge the id; non-local stores forward

// lsp_command.rs:L1232:C010
// // the request upstream, where the authoritative store re-validates.

// lsp_command.rs:L3324:C011
// // If the language server provides a range to overwrite, then

// lsp_command.rs:L3325:C012
// // check that the range is valid.

// lsp_command.rs:L3332:C013
// // If the language server does not provide a range, then infer

// lsp_command.rs:L3333:C014
// // the range based on the syntax tree.

// lsp_command.rs:L3346:C015
// // We already know text_edit is None here

// lsp_command.rs:L3367:C016
// // If completions were filtered out due to errors that may be transient, mark the result

// lsp_command.rs:L3368:C017
// // incomplete so that it is re-queried.

// lsp_command.rs:L3387:C018
// // Servers (e.g. JDTLS) prefer unchanged completions, when resolving the items later,

// lsp_command.rs:L3388:C019
// // so we do not insert the defaults here, but `data` is needed for resolving, so this is an exception.

// lsp_command.rs:L3611:C020
// // If we do know that we want specific code actions AND we know that

// lsp_command.rs:L3612:C021
// // the server only supports specific code actions, then we want to filter

// lsp_command.rs:L3613:C022
// // down to the ones that are supported.

// lsp_command.rs:L3992:C023
// /// Returns the clipped position and the bias to use for this hint in isolation.

// lsp_command.rs:L4001:C024
// // `None`-kinded hints can go either way: rust-analyzer's `Lifetime` before `str`

// lsp_command.rs:L4002:C025
// // in `&str` is a prefix, while `ClosingBrace` after `}` is a suffix. Asymmetric

// lsp_command.rs:L4003:C026
// // padding is a reliable signal: space before the hint (`padding_left`) means it is

// lsp_command.rs:L4004:C027
// // a suffix attached to the left → Right; space after (`padding_right`) means it is

// lsp_command.rs:L4005:C028
// // a prefix attached to the right → Left. When padding is ambiguous, fall back to

// lsp_command.rs:L4006:C029
// // `surrounding_word`, which uses the greater of `prev` and `next` as the word-kind

// lsp_command.rs:L4007:C030
// // level: if the previous character's kind is greater than or equal to the next

// lsp_command.rs:L4008:C031
// // character's kind, the hint is a suffix → Right; otherwise, it is a prefix → Left.

// lsp_command.rs:L4009:C032
// // `None` covers both directions.

// lsp_command.rs:L4594:C033
// // `typescript-language-server` adds padding to the left for type hints, turning

// lsp_command.rs:L4595:C034
// // `const foo: boolean` into `const foo : boolean` which looks odd.

// lsp_command.rs:L4596:C035
// // `rust-analyzer` does not have the padding for this case, and we have to accommodate both.

// lsp_command.rs:L4597:C036
// //

// lsp_command.rs:L4598:C037
// // We could trim the whole string, but being pessimistic on par with the situation above,

// lsp_command.rs:L4599:C038
// // there might be a hint with multiple whitespaces at the end(s) which we need to display properly.

// lsp_command.rs:L4600:C039
// // Hence let's use a heuristic first to handle the most awkward case and look for more.

// lsp_command.rs:L4888:C040
// // `full: true` (instead of `full: { delta: true }`) means no support for delta.
