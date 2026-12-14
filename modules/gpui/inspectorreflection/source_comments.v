module inspectorreflection

// Verbatim production source comments; Rust source line numbers are retained in the map.
//! Implements `#[derive_inspector_reflection]` macro to provide runtime access to trait methods
//! that have the shape `fn method(self) -> Self`. This code was generated using Zed Agent with Claude Opus 4.
// First, expand any macros in the trait
// Now process the expanded trait
// Determine if we're being called from within the gpui crate
// Collect method information for methods of form fn name(self) -> Self or fn name(mut self) -> Self
// Check if method has self or mut self receiver
// Check if method returns Self
// Check if method has exactly one parameter (self or mut self)
// Include methods of form fn name(self) -> Self or fn name(mut self) -> Self
// This includes methods with default implementations
// Extract documentation and cfg attributes
// Generate the reflection module name
// Generate wrapper functions for each method
// These wrappers use type erasure to allow runtime invocation
// Generate method info entries
// Generate the complete output
/// Implements function reflection
/// Get all reflectable methods for a concrete type implementing the trait
/// Find a method by name for a concrete type implementing the trait
// Check if we're being called from within the gpui crate by examining the call site
// This is a heuristic approach - we check if the current crate name is "gpui"
// Try to expand known macros
// Keep unknown macros as-is
// Rebuild the items list with expanded content first, then original items
// Continue visiting
// Check if this is one of our known style macros
// Handle the known macros by calling their implementations
// Try to parse the expanded tokens as trait items
// We need to wrap them in a dummy trait to parse properly
