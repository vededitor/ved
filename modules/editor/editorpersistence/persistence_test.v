// vtest vflags: -ownership
module editorpersistence
import sync.arc
#include "@VMODROOT/modules/editor/editorpersistence/sqlite_test_abi.h"
fn C.sqlite3_memory_used() i64
fn fixture() !EditorDb {
 db := open_memory()!
 for query in ['PRAGMA foreign_keys=ON', 'CREATE TABLE workspaces(workspace_id INTEGER PRIMARY KEY)'] { db.execute(&query)! }
 db.migrate()!
 query := 'INSERT INTO workspaces(workspace_id) VALUES (1)'; db.execute(&query)!
 return db
}
fn test_serialized_nulls_utf8_and_owned_snapshots() {
 db := fixture()!
 assert (db.get_serialized_editor(1, 1)!).value == none
 db.save_serialized_editor(1, 1, SerializedEditor{contents: 'a\x00é'.to_owned(), language: 'Rust'.to_owned(), mtime: MTime{seconds: 123, nanos: 456}})!
 old := (db.get_serialized_editor(1, 1)!).value or { panic('missing') }
 assert (old.mtime or { panic('mtime') }).nanos == 456
 db.save_serialized_editor(1, 1, SerializedEditor{mtime: MTime{persistable: false}})!
 assert ((db.get_serialized_editor(1, 1)!).value or { panic('missing') }).mtime == none
 assert (old.contents or { panic('text') }) == 'a\x00é'
 assert (old.language or { panic('lang') }) == 'Rust'
 assert column_count() == 6
}
fn test_raw_path_and_partial_timestamp() {
 db := fixture()!
 raw := [u8(0x2f), 0xff, 0xe1, 0x80]
 path := path_from_bytes(raw.clone()); assert path.display == '/��'
 db.save_serialized_editor(1, 1, SerializedEditor{abs_path: path, mtime: MTime{seconds: ~u64(0), nanos: 42}})!
 query := "UPDATE editors SET buffer_path='ignored', mtime_nanos=NULL WHERE item_id=1"; db.execute(&query)!
 stored := (db.get_serialized_editor(1, 1)!).value or { panic('missing') }
 actual := stored.abs_path or { panic('path') }; assert actual.raw == raw && actual.display == '/��'
 assert stored.mtime == none
}
fn test_scroll_original_placeholder_order() {
 db := fixture()!; db.save_scroll_position(1, 1, 8, 1.5, 2.5)!
 assert (db.get_scroll_position(1, 1)!).value == none
 db.save_serialized_editor(1, 1, SerializedEditor{})!; db.save_scroll_position(1, 1, 8, 1.5, 2.5)!
 position := (db.get_scroll_position(1, 1)!).value or { panic('scroll') }
 assert position.top_row == 8 && position.horizontal_offset == 1.5 && position.vertical_offset == 2.5
}
fn test_selections_empty_input_and_chunk_boundaries() {
 db := fixture()!; db.save_serialized_editor(1, 1, SerializedEditor{})!
 db.save_editor_selections(1, 1, [Selection{5, 9}, Selection{1, 2}])!
 assert db.get_editor_selections(1, 1)! == [Selection{5, 9}, Selection{1, 2}]
 db.save_editor_selections(1, 1, []Selection{})!; assert db.get_editor_selections(1, 1)!.len == 2
 mut rows := []Selection{}; for i in 0 .. 8001 { rows << Selection{u64(i), u64(i + 1)} }
 db.save_editor_selections(1, 1, rows)!
 // Preserve upstream deletion inside each chunk: the final chunk replaces the others.
 assert db.get_editor_selections(1, 1)! == [Selection{8000, 8001}]
}
fn test_shared_paths_file_folds_and_cascades() {
 db := fixture()!; other := db.clone(); assert db.state.strong_count() == 2
 db.save_serialized_editor(1, 1, SerializedEditor{})!
 path := arc.new(path_value('/file'.to_owned()))
 db.save_file_folds(1, path.clone(), [FoldInput{20, 30, 's20', 'e30'}, FoldInput{1, 4, 's1', 'e4'}])!
 assert path.strong_count() == 1
 folds := other.get_file_folds(1, path.get())!; assert folds.len == 2 && folds[0].start == 1
 assert (folds[1].end_fingerprint or { panic('fp') }) == 'e30'
 query := 'DELETE FROM editors WHERE item_id=1'; db.execute(&query)!
 assert db.get_file_folds(1, path.get())!.len == 2
 db.delete_file_folds(1, path.clone())!; assert db.get_file_folds(1, path.get())!.len == 0
 db.save_file_folds(1, path.clone(), [FoldInput{2, 3, 's', 'e'}])!
 cascade := 'DELETE FROM workspaces WHERE workspace_id=1'; db.execute(&cascade)!
 assert db.get_file_folds(1, path.get())!.len == 0
}
fn test_legacy_folds_and_foreign_key_errors() {
 db := fixture()!; db.save_serialized_editor(1, 1, SerializedEditor{})!
 query := "INSERT INTO editor_folds(editor_id,workspace_id,start,end,start_fingerprint) VALUES (1,1,10,20,'start')"; db.execute(&query)!
 folds := db.get_editor_folds(1, 1)!; assert folds.len == 1 && folds[0].end == 20 && folds[0].end_fingerprint == none
 if _ := db.save_serialized_editor(1, 999, SerializedEditor{}) { assert false }
}

fn released_database() !arc.Weak[DbState] {
 db := fixture()!
 copy := db.clone()
 copy.save_serialized_editor(1, 1, SerializedEditor{contents: 'native owner'.to_owned()})!
 assert db.state.strong_count() == 2
 return db.state.downgrade()
}

fn test_last_database_owner_closes_sqlite_connection() {
 // Keep first-use SQLite initialization outside the native allocation check.
 warmup := released_database()!
 assert warmup.upgrade() == none
 before := unsafe { C.sqlite3_memory_used() }
 weak := released_database()!
 assert weak.upgrade() == none
 after := unsafe { C.sqlite3_memory_used() }
 assert after == before
}
