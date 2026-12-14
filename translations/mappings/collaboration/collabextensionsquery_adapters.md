# Extension query boundaries

The rank 852 port implements all seven functions and retains the source comment.
Database owns a typed Backend; query operations borrow it mutably and execute
begin, ordered operations, commit and rollback with the source transaction
boundaries. SeaORM row streaming is represented by completed owned row arrays.
An asynchronous backend must await each database operation before returning.

V implements semantic version filtering and total ordering, compatibility
constraints, equal-version replacement, lexical known-version deduplication,
returning and SQLite insert branches, conflict handling, latest-name updates,
download counts and metadata conversion. Version ordering includes build
metadata as Rust semver::Version's Ord does. Timestamp conversion intentionally
discards subsecond precision, matching the source.

MissingBackend returns an error when a database operation is attempted. Tests
use a transactional fixture with real rollback state to verify control flow and
owned data, rather than connecting to a running SeaORM database. Production SQL,
streaming and executor integration remain backend responsibilities.
