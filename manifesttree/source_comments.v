// SPDX-License-Identifier: GPL-3.0-or-later
module manifesttree

//! This module defines a Manifest Tree.
//!
//! A Manifest Tree is responsible for determining where the manifests for subprojects are located in a project.
//! This then is used to provide those locations to language servers & determine locations eligible for toolchain selection.
// Some part of the path is unexplored.
// Backwards-compat: Fill in any adapters for which we did not detect the root as having the project root at the root of a worktree.
