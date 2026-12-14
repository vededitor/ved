// SPDX-License-Identifier: GPL-3.0-or-later
module clock

// /// A unique identifier for each distributed node.
// /// The local replica
// /// The remote replica of the connected remote server.
// /// The agent's unique identifier.
// /// A local branch.
// /// The first collaborative replica ID, any replica equal or greater than this is a collaborative replica.
// /// A [Lamport sequence number](https://en.wikipedia.org/wiki/Lamport_timestamp).
// /// A [Lamport timestamp](https://en.wikipedia.org/wiki/Lamport_timestamp),
// /// used to determine the ordering of events in the editor.
// /// A [version vector](https://en.wikipedia.org/wiki/Version_vector).
// // 4 is chosen as it is the biggest count that does not increase the size of the field itself.
// // Coincidentally, it also covers all the important non-collab replica ids.
// // We manually implement clone to avoid the overhead of SmallVec's clone implementation.
// // Using `from_slice` is faster than `clone` for SmallVec as we can use our `Copy` implementation of u32.
// /// Fetches the sequence number for the given replica ID.
// /// Observe the lamport timestamp.
// ///
// /// This sets the current sequence number of the observed replica ID to the maximum of this global's observed sequence and the observed timestamp.
// /// Join another global.
// ///
// /// This observes all timestamps from the other global.
// /// Meet another global.
// ///
// /// Sets all unobserved timestamps of this global to the sequences of other and sets all observed timestamps of this global to the minimum observed of both globals.
// // left has not observed the replica
// // right has not observed the replica
// // only truncate if other was equal or shorter (which at this point
// // cant be due to the resize above) to `self` as otherwise we would
// // truncate the unprocessed tail that is guaranteed to contain
// // non-null timestamps
// /// Iterates all replicas observed by this global as well as any unobserved replicas whose ID is lower than the highest observed replica.
// // Use the replica id to break ties between concurrent events.
