// SPDX-License-Identifier: Apache-2.0
module assetcache

// Original production comments, in source order.

// Keep the owner outside the state so publishing a result cannot cancel its own task.
/// An enum representing
/// This resource is at a given URI
/// This resource is at a given path in the file system
/// This resource is embedded in the application binary
/// A trait for asynchronous asset loading.
/// The source of the asset.
/// The loaded asset
/// Load the asset asynchronously
/// An asset Loader which logs the [`Err`] variant of a [`Result`] during loading
/// Use a quick, non-cryptographically secure hash function to get an identifier from data
