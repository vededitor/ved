// SPDX-License-Identifier: GPL-3.0-or-later
module agentdb

import sync.arc

// Typed imported primitives. Work.run contains the source-local algorithms;
// the scheduler owns Work until completion or cancellation. Codecs retain all
// fields of imported sibling message/model/content types and serde defaults.
pub interface Host {
mut:
	encode_shared_thread(saved &SharedThread) ![]u8
	decode_shared_thread(data &[]u8) !SharedThread
	encode_db_thread(saved &DbThread, version &string) ![]u8
	decode_db_thread(data &[]u8) !DbThread
	decode_legacy_thread(data &[]u8) !LegacyThread
	compress(data []u8, level int) ![]u8
	decompress(data &[]u8) ![]u8
	utf8_string(data &[]u8) !string
	messages_to_markdown(messages &[]arc.Arc[DbMessage]) string
	new_user_message_id() string
	global_database_tasks() []arc.Arc[NativeTask]
	set_global_database_task(task arc.Arc[NativeTask])
	background_executor() arc.Arc[NativeExecutor]
	spawn_database_work(executor &arc.Arc[NativeExecutor], work DatabaseWork) arc.Arc[NativeTask]
	stateless() bool
	test_support_name() ?string
	data_directory() string
	join_path(root &string, child &string) string
	create_directory_all(path &string) !
	open_memory(name &string) !arc.Arc[NativeConnection]
	open_file(path &string) !arc.Arc[NativeConnection]
	lock_connection(connection &arc.Arc[NativeConnection]) !ConnectionGuard
	prepare(connection &arc.Arc[NativeConnection], query_text &string) !Statement
	execute(statement &Statement, parameters []SqlValue) !
	query_metadata(statement &Statement) ![]MetadataRow
	query_blobs(statement &Statement, parameters []SqlValue) ![]BlobRow
	query_ids(statement &Statement, parent string) ![]string
	bind_text(statement &Statement, start_index int, value &string) !int
	column_text(statement &Statement, start_index int) !(string, int)
	serialize_paths(paths &PathList) SerializedPathList
	deserialize_paths(paths string, order string) PathList
	datetime_to_rfc3339(value DateTime) string
	datetime_from_rfc3339(value &string) !DateTime
	remove_directory_all(path &string) !RemoveDirectoryResult
	warn(message string)
}
