// SPDX-License-Identifier: GPL-3.0-or-later
module rustlang

// Indexed verbatim production comments; translated comments also accompany the implementation.

// rust.rs:L296:C001
// // rust-analyzer calls these detail left and detail right in terms of where it expects things to be rendered

// rust.rs:L297:C002
// // this usually contains signatures of the thing to be completed

// rust.rs:L304:C003
// // this tends to contain alias and import information

// rust.rs:L427:C004
// // we never display the final tabstop

// rust.rs:L439:C005
// // Placeholders may nest, e.g. `$2` inside `${1:"$2"}`

// rust.rs:L491:C006
// // We only include the left detail if it isn't the snippet again

// rust.rs:L589:C007
// // Convert rust-analyzer's array-based schema format to nested JSON Schema

// rust.rs:L726:C008
// // It is surprisingly common for ~/.cargo/bin/rust-analyzer to be a symlink to

// rust.rs:L727:C009
// // /usr/bin/rust-analyzer that fails when you run it; so we need to test it.

// rust.rs:L796:C010
// // Tar and gzip extract in place.

// rust.rs:L797:C011
// // zip contains a .exe

// rust.rs:L884:C012
// /// The bin name corresponding to the current file in Cargo.toml

// rust.rs:L888:C013
// /// The bin kind (bin/example) corresponding to the current file in Cargo.toml

// rust.rs:L892:C014
// /// The flag to list required features for executing a bin, if any

// rust.rs:L896:C015
// /// The list of required features for executing a bin, if any

// rust.rs:L1163:C016
// /// Part of the data structure of Cargo metadata

// rust.rs:L1210:C017
// /// Which package and binary target are we in?

// rust.rs:L1278:C018
// // Pick the most specific manifest path

// rust.rs:L1337:C019
// // For providing local `cargo check -p $pkgid` task, we do not need most of the information we have returned.

// rust.rs:L1338:C020
// // Output example in the root of Zed project:

// rust.rs:L1339:C021
// // ```sh

// rust.rs:L1340:C022
// // ❯ cargo pkgid zed

// rust.rs:L1341:C023
// // path+file:///absolute/path/to/project/zed/crates/zed#0.131.0

// rust.rs:L1342:C024
// // ```

// rust.rs:L1343:C025
// // Another variant, if a project has a custom package name or hyphen in the name:

// rust.rs:L1344:C026
// // ```

// rust.rs:L1345:C027
// // path+file:///absolute/path/to/project/custom-package#my-custom-package@0.1.0

// rust.rs:L1346:C028
// // ```

// rust.rs:L1347:C029
// //

// rust.rs:L1348:C030
// // Extracts the package name from the output according to the spec:

// rust.rs:L1349:C031
// // https://doc.rust-lang.org/cargo/reference/pkgid-spec.html#specification-grammar

// rust.rs:L1389:C032
// // Tar and gzip extract in place.

// rust.rs:L1390:C033
// // zip contains a .exe

// rust.rs:L1416:C034
// // This isn't quite right---it runs the tests for the entire library, rather than

// rust.rs:L1417:C035
// // just for the top-level `mod tests`. But we don't really have the means here to

// rust.rs:L1418:C036
// // filter out just that module.
