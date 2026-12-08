module releasetasks

// Original production comments retained from tooling/xtask/src/tasks/workflows/release.rs.
// v3
// Temporary: Use latest/edge until the next stable snapcraft release
// ships a fix for snapcraft#6410
// v1.0.0
// The release is still a draft at this point, and draft releases are
// only visible to tokens with write access to repository contents.
// We need to fetch more than one commit so that `script/draft-release-notes`
// is able to diff between the current and previous tag.
//
// 25 was chosen arbitrarily.
