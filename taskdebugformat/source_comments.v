// SPDX-License-Identifier: GPL-3.0-or-later
module taskdebugformat

// Original production comments retained with their source locations.

// Rust source line 13
/// Represents the host information of the debug adapter

// Rust source line 16
/// The port that the debug adapter is listening on

// Rust source line 17
///

// Rust source line 18
/// Default: We will try to find an open port

// Rust source line 20
/// The host that the debug adapter is listening too

// Rust source line 21
///

// Rust source line 22
/// Default: 127.0.0.1

// Rust source line 24
/// The max amount of time in milliseconds to connect to a tcp DAP before returning an error

// Rust source line 25
///

// Rust source line 26
/// Default: 2000ms

// Rust source line 31
/// Get the host or fallback to the default host

// Rust source line 54
/// Represents the attach request information of the debug adapter

// Rust source line 57
/// The processId to attach to, if left empty we will show a process picker

// Rust source line 73
// Skip creating an AttachRequest if process_id is None

// Rust source line 84
/// Represents the launch request information of the debug adapter

// Rust source line 87
/// The program that you trying to debug

// Rust source line 89
/// The current working directory of your project

// Rust source line 92
/// Arguments to pass to a debuggee

// Rust source line 110
/// Represents the type that will determine which request to call on the debug adapter

// Rust source line 114
/// Call the `launch` request on the debug adapter

// Rust source line 116
/// Call the `attach` request on the debug adapter

// Rust source line 247
/// This struct represent a user created debug task from the new process modal

// Rust source line 251
/// Name of the debug task

// Rust source line 253
/// The debug adapter to use

// Rust source line 257
/// Whether to tell the debug adapter to stop on entry

// Rust source line 262
/// This struct represent a user created debug task

// Rust source line 267
/// Name of the debug task

// Rust source line 269
/// A task to run prior to spawning the debuggee.

// Rust source line 272
/// The main arguments to be sent to the debug adapter

// Rust source line 275
/// Optional TCP connection information

// Rust source line 276
///

// Rust source line 277
/// If provided, this will be used to connect to the debug adapter instead of

// Rust source line 278
/// spawning a new process. This is useful for connecting to a debug adapter

// Rust source line 279
/// that is already running or is started by another process.

// Rust source line 284
/// A group of Debug Tasks defined in a JSON file.

// Rust source line 366
// TODO: Uncommenting this will cause json-language-server to provide warnings for

// Rust source line 367
// unrecognized properties. It should be enabled if/when there's an adapter JSON

// Rust source line 368
// schema that's comprehensive. In order to not get warnings for the other schemas,

// Rust source line 369
// `additionalProperties` or `unevaluatedProperties` (to handle "allOf" etc style

// Rust source line 370
// schema combinations) could be set to `true` for that schema.

// Rust source line 371
//

// Rust source line 372
// "unevaluatedProperties": false,
