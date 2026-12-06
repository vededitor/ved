// SPDX-License-Identifier: GPL-3.0-or-later
module bitbucketprovider

// This matches Bitbucket PR reference pattern: (pull request #xxx)
// TODO: detecting self hosted instances by checking whether "bitbucket" is in the url or not
// is not very reliable. See https://github.com/zed-industries/zed/issues/26393 for more
// information.
// Skip the "scm" segment if it's not the only segment
// https://github.com/gitkraken/vscode-gitlens/blob/a6e3c6fbb255116507eaabaa9940c192ed7bb0e1/src/git/remotes/bitbucket-server.ts#L72-L74
// Check first line of commit message for PR references
// Try to match against our PR patterns
// Construct the PR URL in Bitbucket format
