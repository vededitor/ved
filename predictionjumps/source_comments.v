// SPDX-License-Identifier: GPL-3.0-or-later
module predictionjumps

// Verbatim source comment inventory; corresponding explanations also accompany the port.
/// Line- and file-level precision/recall/F1 over TP/FP/FN counts.
///
/// Shared shape for two metrics with the same structure: how much expected
/// edit context was retrieved (`EditableContextCoverage`) and how well
/// predicted edit locations match expected ones (`PatchLocationMatch`).
/// Measures how well an actual patch's edited file/line locations match an expected patch.
/// Measures how much expected edit context was retrieved and how much unrelated context was retrieved.
