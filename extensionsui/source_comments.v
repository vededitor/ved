// SPDX-License-Identifier: GPL-3.0-or-later
module extensionsui

/// Installs an extension from a local directory for development.
/// Rebuilds an installed dev extension.
/// The ID of the dev extension to rebuild.
///
/// Default: opens a picker if multiple dev extensions are installed.
// NOTE: using `anyhow::context` here ends up not printing
// the error
/// Index into the installed search results. `remote_index` points to the
/// extension's metadata from the latest fetch, if it was part of it.
/// Index into the remote extensions.
/// Debounce the fetch if there is a search query.
/// Installed extensions matching the current search.
/// Results of the latest fetch, empty if it failed.
/// Runs the search against the locally installed extensions, independently of
/// the remote fetch, so local results show up without waiting for the server.
// Remote results can lag behind a provides filter change by one fetch, so
// the filter is applied locally as well.
/// Fetches the remote extensions for the current search. Any fetch still in
/// flight is cancelled.
// Only debounce the fetching of extensions if we have a search
// query.
//
// If the search was just cleared then we can just reload the list
// of extensions without a debounce, which allows us to avoid seeing
// an intermittent flash of a "no extensions" state.
// The `Installed` filter is fully local, so fetch progress and failure are
// only relevant to the other filters.
// Perfectly matches the input
// grammars do not add anything of value to users currently
