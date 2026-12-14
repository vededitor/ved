// Public ownership integration control from modules/storage/sqlezthreadsafe/ownership_fixtures/positive.v.txt.
module check_sqlezthreadsafe
import modules.storage.sqlezthreadsafe
pub fn run() {
 owner := sqlezthreadsafe.handle(sqlezthreadsafe.Resource{id:42})
 other := owner.clone()
 assert owner.id()==42 && other.id()==42
 assert owner.owners()==2
 drop_owned(other)
 assert owner.owners()==1
 constructor := sqlezthreadsafe.locking_queue()
 assert constructor.kind==.locking
 assert constructor.kind==.locking
}

struct Callback { resource sqlezthreadsafe.Resource }
fn (mut _ Callback) call(_ &sqlezthreadsafe.Connection,mut _ sqlezthreadsafe.Runtime) sqlezthreadsafe.Value { return sqlezthreadsafe.box_value(sqlezthreadsafe.Unit{}) }
fn checked_write_api(connection &sqlezthreadsafe.ThreadSafeConnection,mut runtime sqlezthreadsafe.Runtime) {
 callback := Callback{resource:sqlezthreadsafe.Resource{id:7}}
 future := connection.write(callback,mut runtime)
 value := future.wait(mut runtime)
 _ = sqlezthreadsafe.value_as[sqlezthreadsafe.Unit](&value)
}

fn checked_builder_api(mut runtime sqlezthreadsafe.Runtime) {
 uri := 'public-builder'
 pending := sqlezthreadsafe.builder(&uri,false,sqlezthreadsafe.EmptyMigrator{},mut runtime)
 final := pending.with_connection_initialize_query('PRAGMA foreign_keys=ON').with_db_initialization_query('PRAGMA journal_mode=WAL').with_write_queue_constructor(sqlezthreadsafe.locking_queue())
 connection := final.build(mut runtime) or { return }
 cloned := connection.clone()
 assert cloned.uri()=='public-builder'
}
