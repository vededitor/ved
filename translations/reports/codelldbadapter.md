# CodeLLDB adapter

This module translates the six production functions from the pinned CodeLLDB adapter. The original JSON Schema is preserved exactly as data, including all 25 property schemas and launch/attach conditions. Request defaults, Zed launch/attach conversion, asset selection, download/cache fallback, OnceLock-style path caching, Rust binary detection, source-language settings extraction and all user overrides are implemented.

The `Delegate` interface explicitly represents missing sibling services: GitHub releases, adapter downloads, directory traversal/removal, console output and request-kind validation. Its calls are the await boundaries for the host executor. No fake download or successful native debugger operation is hidden in production. The portable runtime host supplies OS and architecture defaults, with injectable values for cross-platform validation.

Owned configurations and scenarios are consumed. Borrowed task definitions remain unchanged; deep JSON copies isolate mutable configuration state. The adapter is mutated through an exclusive borrow and stores the first downloaded/cache path, while an explicit user path remains per-call. Tests exercise conversion and exact schema data, default preservation, platform errors, download caching, offline selection, Rust settings and user overrides. The ownership fixture rejects reusing a consumed scenario.
