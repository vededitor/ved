// SPDX-License-Identifier: GPL-3.0-or-later
// Fetches public model catalogs and keeps a copy of each on disk, so that a
// provider has its models before the network answers.
module modelcatalogcache

import encoding.utf8
import os
import time

pub const response_limit_bytes = 8 * 1024 * 1024
pub const fetch_timeout = 15 * time.second
pub const disk_freshness = 5 * time.minute
pub const refresh_interval = time.hour

pub struct CatalogResponse {
pub:
    status int
    encoding string = 'identity'
    body []u8
}

pub struct Metadata {
pub:
    modified time.Time
}

pub struct CacheMetadata {
pub:
    value ?Metadata
}

// Missing native transport, asynchronous executor and filesystem adapters.
// get_public must send GET with Accept-Encoding:gzip, no authentication,
// enforce the deadline, and cancel the transfer when the deadline expires.
// The reader/decompressor must stop at the requested output limit, including
// concatenated gzip members; it must not inflate an unbounded response.
pub interface CatalogHost {
mut:
    get_public(url &string, timeout time.Duration, limit int) !CatalogResponse
    decode_gzip(body &[]u8, limit int, multiple_members bool) ![]u8
    metadata(path &string) !CacheMetadata
    read_bounded(path &string, limit int) ![]u8
    create_dir(path &string) !
    atomic_write(path string, catalog string) !
}

pub fn fetch(mut host CatalogHost, url &string) !string {
    // Catalogs are public; completion credentials and custom headers must not be sent here.
    return fetch_resource(mut host, url)
}

fn fetch_resource(mut host CatalogHost, url &string) !string {
    response := host.get_public(url, fetch_timeout, response_limit_bytes + 1) or {
        return error('requesting model catalog at ${*url}: ${err.msg()}')
    }
    if response.status < 200 || response.status >= 300 {
        return error('model catalog request to ${*url} returned ${response.status}')
    }
    encoding := response.encoding.to_lower()
    if encoding == 'gzip' {
        decoded := host.decode_gzip(&response.body, response_limit_bytes + 1, true)!
        return read_catalog_response(decoded)
    }
    if encoding == 'identity' {
        return read_catalog_response(response.body)
    }
    return error('unsupported model catalog content encoding: ${encoding}')
}

fn read_catalog_response(body []u8) !string {
    if body.len > response_limit_bytes {
        return error('model catalog response exceeds the ${response_limit_bytes}-byte limit')
    }
    if !utf8.validate(body.data, body.len) {
        return error('model catalog response is not valid UTF-8')
    }
    return body.bytestr()
}

pub struct CachedCatalog[T] {
pub:
    value ?T
    is_fresh bool
}

fn identity(value string) !string { return value }

// The catalog stored at path, and whether it is recent enough to use
// without fetching it again.
pub fn load_cached(mut host CatalogHost, path &string, now time.Time) !CachedCatalog[string] {
    return load_cached_with[string](mut host, path, now, identity)
}

// The executor/host owns the actual asynchronous disk work; decode consumes
// the independent UTF-8 value, so it can retain it without borrowing the file.
pub fn load_cached_with[T](mut host CatalogHost, path &string, now time.Time, decode fn (string) !T) !CachedCatalog[T] {
    metadata := host.metadata(path)!
    mtime := metadata.value or { return CachedCatalog[T]{} }
    bytes := host.read_bounded(path, response_limit_bytes + 1) or {
        return error('Failed to read file ${*path}: ${err.msg()}')
    }
    if bytes.len > response_limit_bytes {
        return error('cached model catalog exceeds the ${response_limit_bytes}-byte limit')
    }
    text := read_catalog_response(bytes) or {
        return error('Failed to read file ${*path}: ${err.msg()}')
    }
    decoded := decode(text)!
    age := now - mtime.modified
    return CachedCatalog[T]{value: decoded, is_fresh: age >= 0 && age < disk_freshness}
}

pub fn store_cached(mut host CatalogHost, path string, catalog string) ! {
    parent := os.dir(path)
    if parent.len > 0 { host.create_dir(&parent)! }
    host.atomic_write(path, catalog)!
}
