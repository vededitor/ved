// SPDX-License-Identifier: GPL-3.0-or-later
// Exact production comments from the pinned Rust source.
module memoryview

// Rust source line 103
/// Uppermost row index
// Rust source line 105
/// How many cells per row do we have?
// Rust source line 121
// This was picked fully arbitrarily. There's no incentive for us to care about page sizes other than the fact that it seems to be a good
// Rust source line 122
// middle ground for data size.
// Rust source line 339
// Convert base ix between 2 line widths to keep the shown memory address roughly the same.
// Rust source line 340
// All widths are powers of 2, so the conversion should be lossless.
// Rust source line 343
// We're converting up.
// Rust source line 349
// We're converting down.
// Rust source line 464
// Go into memory writing mode.
// Rust source line 473
// We cannot write memory with this adapter.
// Rust source line 503
// Interpret this text as a string and oh-so-conveniently convert it.
// Rust source line 519
// Just change the currently viewed address.
// Rust source line 580
/// Jump to memory pointed to by selected memory range.
// Rust source line 822
// .gap_x_1p5()
