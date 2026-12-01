// SPDX-License-Identifier: GPL-3.0-or-later
// Original Zed production comments retained verbatim, indexed by source line.
module pythonlang

// python.rs:L132:C001
// /// Pyright assigns each completion item a `sortText` of the form `XX.YYYY.name`.

// python.rs:L133:C002
// /// Where `XX` is the sorting category, `YYYY` is based on most recent usage,

// python.rs:L134:C003
// /// and `name` is the symbol name itself.

// python.rs:L135:C004
// ///

// python.rs:L136:C005
// /// The problem with it is that Pyright adjusts the sort text based on previous resolutions (items for which we've issued `completion/resolve` call have their sortText adjusted),

// python.rs:L137:C006
// /// which - long story short - makes completion items list non-stable. Pyright probably relies on VSCode's implementation detail.

// python.rs:L138:C007
// /// see https://github.com/microsoft/pyright/blob/95ef4e103b9b2f129c9320427e51b73ea7cf78bd/packages/pyright-internal/src/languageService/completionProvider.ts#LL2873

// python.rs:L139:C008
// ///

// python.rs:L140:C009
// /// upd 02.12.25:

// python.rs:L141:C010
// /// Decided to ignore Pyright's sortText() completely and to manually sort all entries

// python.rs:L151:C011
// // private non-dunder

// python.rs:L153:C012
// // protected

// python.rs:L155:C013
// // public

// python.rs:L165:C014
// // Kind priority within same visibility level

// python.rs:L181:C015
// // Named arguments get higher priority

// python.rs:L254:C016
// /// Returns the highlight ID for the given completion item kind, if it is supported.

// python.rs:L255:C017
// ///

// python.rs:L256:C018
// /// The outer `Option` is `None` if the item kind returned by the language server is not covered.

// python.rs:L257:C019
// /// The inner `Option` is `None` if the item kind is covered, but the highlight name is not present in the grammar.

// python.rs:L272:C020
// /// Older pyright-derived servers request a literal `<configuration section>.analysis` section,

// python.rs:L273:C021
// /// while new versions request `<configuration section>` and read its nested `analysis` object.

// python.rs:L274:C022
// ///

// python.rs:L275:C023
// /// Basedpyright changed this behavior in v1.39.10, context: https://github.com/DetachHead/basedpyright/pull/1847

// python.rs:L276:C024
// /// Pyright itself changed this behavior in v1.1.411 context: https://github.com/microsoft/pyright/pull/11480

// python.rs:L686:C025
// // Provide minimal initialization options

// python.rs:L687:C026
// // Virtual environment configuration will be handled through workspace configuration

// python.rs:L737:C027
// // If we have a detected toolchain, configure Pyright to use it - unless the user sets it themselves.

// python.rs:L955:C028
// // Execute a selection

// python.rs:L966:C029
// // Execute an entire file

// python.rs:L974:C030
// // Execute a file as module

// python.rs:L991:C031
// // Run tests for an entire file

// python.rs:L1003:C032
// // Run test(s) for a specific target within a file

// python.rs:L1023:C033
// // Run tests for an entire file

// python.rs:L1035:C034
// // Run test(s) for a specific target within a file

// python.rs:L1092:C035
// // should never happen, a TestCase class is the unit of testing

// python.rs:L1203:C036
// // Prioritize non-Conda environments.

// python.rs:L1226:C037
// // Unknown toolchains are less useful than non-blessed ones.

// python.rs:L1231:C038
// /// Return the name of environment declared in <worktree-root/.venv.

// python.rs:L1232:C039
// ///

// python.rs:L1233:C040
// /// https://virtualfish.readthedocs.io/en/latest/plugins.html#auto-activation-auto-activation

// python.rs:L1247:C041
// // If global, we aren't a virtual environment

// python.rs:L1254:C042
// // Check to be sure we are a virtual environment using pet's most generic

// python.rs:L1255:C043
// // virtual environment type, VirtualEnv

// python.rs:L1266:C044
// // How far is this venv from the root of our current project?

// python.rs:L1303:C045
// // default / catch-all:

// python.rs:L1326:C046
// // `.ancestors()` will yield at least one path, so in case of empty `subroot_relative_path`, we'll just use

// python.rs:L1327:C047
// // worktree root as the workspace directory.

// python.rs:L1332:C048
// // remove trailing separator as it alters the environment name hash used by Poetry.

// python.rs:L1357:C049
// // Sort detected environments by:

// python.rs:L1358:C050
// //     environment name matching activation file (<workdir>/.venv)

// python.rs:L1359:C051
// //     environment project dir matching worktree_root

// python.rs:L1360:C052
// //     general env priority

// python.rs:L1361:C053
// //     environment path matching the CONDA_PREFIX env var

// python.rs:L1362:C054
// //     executable path

// python.rs:L1364:C055
// // Compare venv names against worktree .venv file

// python.rs:L1375:C056
// // Compare project paths against worktree root

// python.rs:L1385:C057
// // Compare environment priorities

// python.rs:L1388:C058
// // Compare conda prefixes

// python.rs:L1409:C059
// // Compare Python executables

// python.rs:L1506:C060
// // Activate micromamba shell in the child shell

// python.rs:L1507:C061
// // [required for micromamba]

// python.rs:L1522:C062
// // Only inject `{manager} activate <name>` when we have a

// python.rs:L1523:C063
// // safely-quotable name. Never silently fall back to

// python.rs:L1524:C064
// // `activate base`: a user with miniforge installed but a

// python.rs:L1525:C065
// // local uv/venv project should not have their terminal

// python.rs:L1526:C066
// // hijacked just because we couldn't resolve a name.

// python.rs:L1775:C067
// // Find "baseline", user python version from which we'll create our own venv.

// python.rs:L1781:C068
// // Try to detect situations where `python3` exists but is not a real Python interpreter.

// python.rs:L1782:C069
// // Notably, on fresh Windows installs, `python3` is a shim that opens the Microsoft Store app

// python.rs:L1783:C070
// // when run with no arguments, and just fails otherwise.

// python.rs:L1886:C071
// // If user did not explicitly modify their python venv, use one from picker.

// python.rs:L2096:C072
// // Provide minimal initialization options

// python.rs:L2097:C073
// // Virtual environment configuration will be handled through workspace configuration

// python.rs:L2146:C074
// // Basedpyright by default uses `strict` type checking, we tone it down as to not surpris users

// python.rs:L2159:C075
// // Disable basedpyright's organizeImports so ruff handles it instead

// python.rs:L2173:C076
// // If we have a detected toolchain, configure BasedPyright to use it - unless the user sets it themselves.

// python.rs:L2236:C077
// // TODO shouldn't this be self.node.binary_path()?
