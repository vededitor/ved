module gpuiimagecache

/// An image cache element, all its child img elements will use the cache specified by this element.
/// Note that this could as simple as passing an `Entity<T: ImageCache>`
/// A dynamically typed image cache, which can be used to store any image cache
/// Load an image given a resource
/// returns the result of loading the image if it has finished loading, or None if it is still loading
/// An image cache element.
/// Owns an image load and its cached result.
///
/// Dropping the entry cancels a pending load. Image caches must remove loaded
/// images from windows before discarding the entry.
/// Starts loading an image into a new cache entry.
/// Returns the cached result without subscribing to completion notifications.
/// Returns the cached result or subscribes the current view to completion.
/// An object that can handle the caching and unloading of images.
/// Implementations of this trait should ensure that images are removed from all windows when they are no longer needed.
/// Load an image given a resource
/// returns the result of loading the image if it has finished loading, or None if it is still loading
/// An object that can create an ImageCache during the render phase.
/// See the ImageCache trait for more information.
/// Called during the request_layout phase to create an ImageCache.
/// An implementation of ImageCache, that uses an LRU caching strategy to unload images when the cache is full
/// Create a new image cache.
/// Load an image from the given source.
///
/// Returns `None` if the image is loading.
/// Clear the image cache.
/// Remove the image from the cache by the given source.
/// Returns the number of images in the cache.
/// Returns true if the cache is empty.
/// Constructs a retain-all image cache that uses the element state associated with the given ID.
/// A provider struct for creating a retain-all image cache inline
