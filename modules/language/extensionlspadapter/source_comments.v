// SPDX-License-Identifier: GPL-3.0-or-later
module extensionlspadapter

/// An adapter that allows an [`LspAdapterDelegate`] to be used as a [`WorktreeDelegate`].
// on windows, extensions might produce weird paths
// that start with a leading slash due to WASI
// requiring that for PWD and friends so account for
// that here and try to transform those paths back
// to windows paths
//
// if we don't do this, std will interpret the path as relative,
// which changes join behavior
// looks like a windows path with a leading slash, so strip it
// on windows, extensions might produce weird paths
// that start with a leading slash due to WASI
// requiring that for PWD and friends so account for
// that here and try to transform those paths back
// to windows paths
// looks like a windows path with a leading slash, so strip it
