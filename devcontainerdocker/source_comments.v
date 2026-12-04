// SPDX-License-Identifier: GPL-3.0-or-later
// Exact production comments retained from the pinned source; implementation
// comments remain beside their logic where applicable.
module devcontainerdocker

// Rust source line 209
// // Honor the explicit `dev_container_use_buildkit` setting. Setting it

// Rust source line 210
// // to `false` forces the classic Docker builder for Docker-compatible

// Rust source line 211
// // engines that lack an integrated BuildKit (e.g. Apple Container via

// Rust source line 212
// // a Docker-API bridge), where BuildKit builds cannot resolve

// Rust source line 213
// // locally-built images. The classic builder builds the feature

// Rust source line 214
// // content as an image and references it with an ordinary

// Rust source line 215
// // multi-stage `FROM`.

// Rust source line 288
// // Always try inspect first — avoid pulling unless necessary.

// Rust source line 295
// // Inspect failed — try pulling and retry.

// Rust source line 326
// // Without a usable BuildKit, build through the classic builder so

// Rust source line 327
// // multi-stage `FROM` of locally-built images (the feature content

// Rust source line 328
// // image) resolves from the daemon's image store.

// Rust source line 441
// // Preserve the dedicated multi-match error; log and re-wrap other parse failures.

// Rust source line 460
// /// Parses output of `docker ps -a --format={{ json . }}`. When a single

// Rust source line 461
// /// container matches the label filters, docker emits one JSON object; when

// Rust source line 462
// /// multiple match, it emits newline-delimited JSON (one object per line).

// Rust source line 463
// ///

// Rust source line 464
// /// Returns `Ok(None)` for no matches, `Ok(Some(_))` for exactly one match,

// Rust source line 465
// /// and `DevContainerError::MultipleMatchingContainers` for ≥2 matches — the

// Rust source line 466
// /// spec expects identifying labels to be unique per project, so the caller

// Rust source line 467
// /// can't silently pick one.

// Rust source line 514
// /// This operates as an escape hatch for more custom uses of the docker API.

// Rust source line 515
// /// See DevContainerManifest::create_docker_build as an example

// Rust source line 632
// /// Parses Docker Compose short volume syntax: `[SOURCE:]TARGET[:MODE]`.

// Rust source line 633
// /// A leading drive letter (e.g. `C:`) on the source is treated as part of the

// Rust source line 634
// /// path rather than as a source/target separator.

// Rust source line 638
// // Find the colon that separates source from target, skipping a possible

// Rust source line 639
// // Windows drive-letter prefix (single ASCII letter followed by `:`).

// Rust source line 645
// // Skip past the drive letter prefix (e.g. "C:\")

// Rust source line 657
// // `rest` may itself start with a Windows drive letter, so skip past

// Rust source line 658
// // that before looking for a second colon that would delimit the mode.

// Rust source line 686
// // No colon at all — anonymous volume with only a target path

// Rust source line 736
// // The devcontainer metadata label can be either a JSON array (e.g. from

// Rust source line 737
// // image-based devcontainers) or a single JSON object (e.g. from

// Rust source line 738
// // docker-compose-based devcontainers created by the devcontainer CLI).

// Rust source line 739
// // Handle both formats.

