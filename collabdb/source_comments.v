// Original source commentary, retained alongside its translated logic.
module collabdb

// Rust line 49
/// Database gives you a handle that lets you access the database.
// Rust line 50
/// It handles pooling internally.
// Rust line 62
// The `Database` type has so many methods that its impl blocks are split into
// Rust line 63
// separate files in the `queries` folder.
// Rust line 65
/// Connects to the database with the given options
// Rust line 112
/// The same as room_transaction, but if you need to only optionally return a Room.
// Rust line 187
/// room_transaction runs the block in a transaction. It returns a RoomGuard, that keeps
// Rust line 188
/// the database locked until it is dropped. This ensures that updates sent to clients are
// Rust line 189
/// properly serialized with respect to database changes.
// Rust line 264
/// A handle to a [`DatabaseTransaction`].
// Rust line 275
/// [`TransactionGuard`] keeps a database transaction alive until it is dropped.
// Rust line 276
/// It wraps data that depends on the state of the database and prevents an additional
// Rust line 277
/// transaction from starting that would invalidate that data.
// Rust line 299
/// Returns the inner value of the guard.
// Rust line 330
/// The result of creating a new user.
// Rust line 336
/// The result of updating a channel membership.
// Rust line 344
/// The result of setting a member's role.
// Rust line 352
/// The result of inviting a member to a channel.
// Rust line 376
/// parent_path is the channel ids from the root to this one (not including this one)
// Rust line 490
// todo(collab): Get this field from database
