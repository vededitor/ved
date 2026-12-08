module sqlezthreadsafe

// Original API documentation.
/// List of queues of tasks by database uri. This lets us serialize writes to the database
/// and have a single worker thread per db file. This means many thread safe connections
/// (possibly with different migrations) could all be communicating with the same background
/// thread.
/// Thread safe connection to a given database file or in memory db. This can be cloned, shared, static,
/// whatever. It derefs to a synchronous connection by thread that is read only. A write capable connection
/// may be accessed by passing a callback to the `write` function which will queue the callback
/// Sets the query to run every time a connection is opened. This must
/// be infallible (EG only use pragma statements) and not cause writes.
/// to the db or it will panic.
/// Queues an initialization query for the database file. This must be infallible
/// but may cause changes to the database file such as with `PRAGMA journal_mode`
/// Specifies how the thread safe connection should serialize writes. If provided
/// the connection will call the write_queue_constructor for each database file in
/// this process. The constructor is responsible for setting up a background thread or
/// async task which handles queued writes with the provided connection.
// Retry failed migrations in case they were run in parallel from different
// processes. This gives a best attempt at migrating before bailing
/// Opens a new db connection with the initialized file path. This is internal and only
/// called from the deref function.
/// Opens a shared memory connection using the file path as the identifier. This is internal
/// and only called from the deref function.
// Check and invalidate queue and maybe recreate queue
// Create a one shot channel for the result of the queued write
// so we can await on the result
// Disallow writes on the connection. The only writes allowed for thread safe connections
// are from the background thread that can serialize them.
/// Special constructor for ThreadSafeConnection which disallows db initialization and migrations.
/// This allows construction to be infallible and not write to the db.
