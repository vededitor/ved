// SPDX-License-Identifier: GPL-3.0-or-later
module dapadapterregistry

// Original production comments retained with source positions.

// Source line 105
// Child sessions need a fresh proxy connection without restarting the adapter.

// Source line 137
/// Represents a debuggable binary/process (what process is going to be debugged and with what arguments).

// Source line 138
///

// Source line 139
/// We start off with a [DebugScenario], a user-facing type that additionally defines how a debug target is built; once

// Source line 140
/// an optional build step is completed, we turn it's result into a DebugTaskDefinition by running a locator (or using a user-provided task) and resolving task variables.

// Source line 141
/// Finally, a [DebugTaskDefinition] has to be turned into a concrete debugger invocation ([DebugAdapterBinary]).

// Source line 148
/// The name of this debug task

// Source line 150
/// The debug adapter to use

// Source line 152
/// The configuration to send to the debug adapter

// Source line 154
/// Optional TCP connection information

// Source line 155
///

// Source line 156
/// If provided, this will be used to connect to the debug adapter instead of

// Source line 157
/// spawning a new debug adapter process. This is useful for connecting to a debug adapter

// Source line 158
/// that is already running or is started by another process.

// Source line 195
/// Created from a [DebugTaskDefinition], this struct describes how to spawn the debugger to create a previously-configured debug session.

// Source line 324
// we cannot check the status as some adapter include files with names that trigger `Illegal byte sequence`

// Source line 337
// remove older versions

// Source line 362
/// Returns the language name of an adapter if it only supports one language

// Source line 367
/// Extracts the kind (attach/launch) of debug configuration from the given JSON config.

// Source line 368
/// This method should only return error when the kind cannot be determined for a given configuration;

// Source line 369
/// in particular, it *should not* validate whether the request as a whole is valid, because that's best left to the debug adapter itself to decide.
