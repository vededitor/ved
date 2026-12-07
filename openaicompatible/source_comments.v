module openaicompatible

// Original source comments; logic comments are also colocated.
// Rust line 84
/// Every model this provider offers, in settings order.
// Rust line 120
/// The current configuration of `model`, if this provider still offers it.
// Rust line 308
// `speed` can leak in from a parent thread's model; this provider never
// Rust line 309
// supports fast mode, and arbitrary compatible endpoints reject `service_tier`.
