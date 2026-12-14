// Public ownership integration control from modules/storage/sqlezbindable/ownership_fixtures/positive.v.txt.
module check_sqlezbindable
import modules.storage.sqlezbindable
import modules.storage.sqlezstatement
pub fn run() {
 value := sqlezbindable.fixed_bytes([u8(7), 8], 2) or { panic(err) }
 assert value.as_bytes().len == 2
 assert value.len() == 2
 maybe := sqlezbindable.some(value)
 assert !maybe.is_none()
 connection := sqlezstatement.open_memory() or { panic(err) }
 query := 'SELECT ?1'
 mut statement := sqlezstatement.prepare(&connection, &query) or { panic(err) }
 input := 'owned output'
 assert sqlezbindable.bind_string(&input, &statement, 1) or { panic(err) } == 2
 assert statement.step() or { panic(err) } == .row
 result := sqlezbindable.column_string(mut statement, 0) or { panic(err) }
 output := sqlezbindable.into_value(result)
 drop_owned(statement)
 assert output == input
}
