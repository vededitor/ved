module tabstop

// Original Rust comment inventory, preserved verbatim.
/// Represents a collection of focus handles using the tab-index APIs.
///
/// Every focusable element is inserted on every frame, while the tab order is only needed
/// when the user moves focus with tab. So insertion just appends the node, and the nodes
/// are sorted in place the first time the order is needed after an insertion.
/// Index into `nodes` of each focus handle's most recent insertion.
/// Path to access the node in the tree
/// The final node in the list is a leaf node corresponding to an actual focus handle,
/// all other nodes are group nodes
/// index into the backing array of nodes. Corresponds to insertion order
/// Whether this node is a tab stop
// Nodes never compare equal, since their insertion indices differ, so an unstable
// sort gives the same order as a stable one without allocating a scratch buffer.
