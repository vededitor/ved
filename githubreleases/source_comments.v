// SPDX-License-Identifier: Apache-2.0
// Original production comments retained with their source positions.
module githubreleases

// Source line 164
// `remove_dir_all` removes a symlink itself without following it, including dangling ones.
// Source line 186
// Buffer on the destination's volume rather than a possibly RAM-backed system temp dir.
// Source line 279
// We don't need to set the modified time. It's irrelevant to downloaded
// Source line 280
// archive verification, and some filesystems return errors when asked to
// Source line 281
// apply it after extraction.
