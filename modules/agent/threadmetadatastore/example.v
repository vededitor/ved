// SPDX-License-Identifier: GPL-3.0-or-later
module threadmetadatastore

fn example_resource_release(_ NativeKind, _ u64) {}

pub fn example_summary() string {
	database := native_handle(1, .database, example_resource_release)
	paths := path_list(['/workspace/zed'.to_owned()])
	row := ThreadMetadata{ thread_id: thread_id_from_string('00112233-4455-6677-8899-aabbccddeeff') or { panic(err) }, title: some_text('Translate metadata'), worktree_paths: worktree_paths_from_folder_paths(&paths) }
	title_value := display_title(&row)
	task := db_save(&database, row, &SiblingAdapters{}) or { panic(err) }
	plan := db_task_plan(&task)
	return 'thread metadata: ${title_value}; ${schema_migrations().len} migrations, ${plan.statements[0].bindings.len} upsert bindings; database task ${db_task_status(&task)}'
}
