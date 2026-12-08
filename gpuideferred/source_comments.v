// SPDX-License-Identifier: Apache-2.0
module gpuideferred

// Exact production comments from crates/gpui/src/elements/deferred.rs.

// Rust line 6
/// Builds a `Deferred` element, which delays the layout and paint of its child.

// Rust line 14
/// An element which delays the painting of its child until after all of

// Rust line 15
/// its ancestors, while keeping its layout as part of the current element tree.

// Rust line 22
/// Sets the `priority` value of the `deferred` element, which

// Rust line 23
/// determines the drawing order relative to other deferred elements,

// Rust line 24
/// with higher values being drawn on top.

// Rust line 82
/// Sets a priority for the element. A higher priority conceptually means painting the element

// Rust line 83
/// on top of deferred draws with a lower priority (i.e. closer to the viewer).
