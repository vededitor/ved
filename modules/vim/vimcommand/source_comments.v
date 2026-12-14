// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module vimcommand

// command.rs:L56:C001
// /// Goes to the specified line number in the editor.

// command.rs:L63:C002
// /// Yanks (copies) text based on the specified range.

// command.rs:L70:C003
// /// Executes a command with the specified range.

// command.rs:L79:C004
// /// Executes a command with the specified count.

// command.rs:L195:C005
// /// Sets vim options and configuration values.

// command.rs:L202:C006
// /// Saves the current file with optional save intent.

// command.rs:L211:C007
// /// Deletes the specified marks from the editor.

// command.rs:L229:C008
// /// Executes a command in visual mode.

// command.rs:L231:C009
// /// Executes a command with a count prefix.

// command.rs:L233:C010
// /// Executes a shell command.

// command.rs:L235:C011
// /// Indicates that an argument is required for the command.

// command.rs:L240:C012
// /// Opens the specified file for editing.

// command.rs:L247:C013
// /// Pastes the specified file's contents.

// command.rs:L260:C014
// /// Places cursors at beginning of each given row.

// command.rs:L261:C015
// /// Overrides given range and current cursor.

// command.rs:L495:C016
// // TODO implement save_as with absolute path

// command.rs:L679:C017
// // inserting text above the first line uses the command ":0r {name}"

// command.rs:L988:C018
// /// Optional range Range to use if no range is specified.

// command.rs:L1017:C019
// // from_str is used for actions in other crates.

// command.rs:L1032:C020
// /// Set argument handler. Trailing whitespace in arguments will be preserved.

// command.rs:L1041:C021
// /// Set argument handler. Trailing whitespace in arguments will be trimmed.

// command.rs:L1042:C022
// /// Supports filename autocompletion.

// command.rs:L1179:C023
// // If the command does not accept args and we have args, we should do no

// command.rs:L1180:C024
// // action.

// command.rs:L1197:C025
// // TODO: ranges with search queries

// command.rs:L1388:C026
// /// Convert the `CommandRange` into a `Range<MultiBufferRow>`.

// command.rs:L1421:C027
// /// The `CommandRange` representing the entire buffer.

// command.rs:L1779:C028
// // safety: we only ever access this from the main thread (as ensured by the cx argument)

// command.rs:L1780:C029
// // actions are not Sync so we can't otherwise use a OnceLock.

// command.rs:L1950:C030
// // The following are valid autocomplete scenarios:

// command.rs:L1951:C031
// // :w!filename.txt

// command.rs:L1952:C032
// // :w filename.txt

// command.rs:L1953:C033
// // :w[space]

// command.rs:L2049:C034
// /// Applies a command to all lines matching a pattern.

// command.rs:L2060:C035
// // convert a vim query into something more usable by zed.

// command.rs:L2061:C036
// // we don't attempt to fully convert between the two regex syntaxes,

// command.rs:L2062:C037
// // but we do flip \( and \) to ( and ) (and vice-versa) in the pattern,

// command.rs:L2063:C038
// // and convert \0..\9 to $0..$9 in the replacement so that common idioms work.

// command.rs:L2101:C039
// // unescape escaped parens

// command.rs:L2111:C040
// // escape unescaped parens

// command.rs:L2274:C041
// /// Executes a shell command and returns the output.

// command.rs:L2301:C042
// // N.B. non-standard escaping rules:

// command.rs:L2302:C043
// // * !echo % => "echo README.md"

// command.rs:L2303:C044
// // * !echo \% => "echo %"

// command.rs:L2304:C045
// // * !echo \\% => echo \%

// command.rs:L2305:C046
// // * !echo \\\% => echo \\%
