# SQLite migration boundaries

The rank 845 translation implements all three production functions and retains
all seventeen comments. It executes actual SQLite operations through a small C
ABI, with consuming Connection and Statement owners. Statement destruction
finalizes native statements; connection destruction closes the native database.
Result cells own copied bytes and cannot borrow SQLite statement buffers.

Migration application retains the savepoint transaction, raw and formatted SQL
comparison, approved-change handling, reusable INSERT preparation order, history
insertion and error rollback. Foreign-key validation and orphan removal preserve
the original SQL and NULL handling. The caller remains responsible for the wider
database connection policy around foreign-key enforcement.

The sibling sqlformat implementation is a required typed SqlFormatter callback.
The missing adapter returns an error; the module does not approximate formatting
for migration identity. Native tests cover commit and rollback, schema changes,
history mismatches, approved changes, orphan handling, preparation failure before
an empty migration loop, and native handle cleanup.
