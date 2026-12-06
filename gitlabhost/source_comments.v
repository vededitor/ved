// SPDX-License-Identifier: GPL-3.0-or-later
module gitlabhost

// Matches GitLab MR references:
// - "(!123)" at the end of line (squash merge pattern)
// - "See merge request group/project!123" (standard merge commit)
// TODO: detecting self hosted instances by checking whether "gitlab" is in the url or not
// is not very reliable. See https://github.com/zed-industries/zed/issues/26393 for more
// information.
// Check commit message for GitLab MR references
// The regex has two capture groups - one for "(!123)" pattern, one for "See merge request" pattern
