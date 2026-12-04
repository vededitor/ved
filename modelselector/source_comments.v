// SPDX-License-Identifier: GPL-3.0-or-later
module modelselector

// Exact production comments retained with their pinned Rust source locations.

// Rust source line 105.
// Only refresh if the favorites actually changed to avoid redundant work

// Rust source line 106.
// when other settings are modified (e.g., user editing settings.json)

// Rust source line 136.
// Replacing the task drops a refresh that is still waiting, so an older

// Rust source line 137.
// one can't land after a newer one.

// Rust source line 145.
// The highlighted row is what Enter picks, so it has to follow the

// Rust source line 146.
// model, and be in view when the picker opens again.

// Rust source line 211.
// Keep the picker selection aligned with the newly-selected model
