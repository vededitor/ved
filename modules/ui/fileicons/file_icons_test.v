// vtest vflags: -ownership
module fileicons

import modules.theme.icontheme
import sync.arc

fn test_suffix_precedence_and_all_folder_indicator_modes() {
	cx := ThemeContext{active:icontheme.default_icon_theme()}
	for path in ['mod.rs','Dockerfile.rs'] {
		icon := get_icon(&path,&cx) or { panic('missing Rust icon') }
		assert *icon.get() == 'icons/file_icons/rust.svg'
	}
	path := 'src'
	icon_only := get_folder_indicators(.icon,false,&path,&cx)
	assert icon_only.chevron == none
	assert *(icon_only.icon or { panic('missing folder') }).get() == 'icons/file_icons/folder.svg'
	chevron_only := get_folder_indicators(.chevron,false,&path,&cx)
	assert chevron_only.icon == none
	assert *(chevron_only.chevron or { panic('missing chevron') }).get() == 'icons/file_icons/chevron_right.svg'
	both := get_folder_indicators(.both,true,&path,&cx)
	assert *(both.icon or { panic('missing expanded folder') }).get() == 'icons/file_icons/folder_open.svg'
	assert *(both.chevron or { panic('missing expanded chevron') }).get() == 'icons/file_icons/chevron_down.svg'
}

fn test_named_folder_fallback_and_owned_shared_paths() {
	active := arc.new(icontheme.IconTheme{
		id:'custom'.to_owned(),name:arc.new('Custom'.to_owned())
		file_stems:{'Dockerfile':'docker','mod':'incorrect'}
		file_suffixes:{'rs':'rust','stories.tsx':'story','special':'missing'}
		file_icons:{'docker':icontheme.IconDefinition{path:arc.new('docker.svg'.to_owned())},'story':icontheme.IconDefinition{path:arc.new('story.svg'.to_owned())}}
		named_directory_icons:{'src':icontheme.DirectoryIcons{collapsed:arc.new('source.svg'.to_owned())}}
	})
	cx := ThemeContext{active:active,default_theme:icontheme.default_icon_theme()}
	path := 'Dockerfile.rs'
	rust := get_icon(&path,&cx) or { panic('missing fallback Rust icon') }
	assert *rust.get() == 'icons/file_icons/rust.svg'
	story_path := 'Component.stories.tsx'
	story := get_icon(&story_path,&cx) or { panic('missing story') }
	assert *story.get() == 'story.svg'
	folder := ' src '
	source := get_folder_icon(false,&folder,&cx) or { panic('missing source') }
	assert *source.get() == 'source.svg'
	open := get_folder_icon(true,&folder,&cx) or { panic('missing fallback folder') }
	assert *open.get() == 'icons/file_icons/folder_open.svg'
	for unicode_folder in ['\u00a0src\u2003','\u0085src\u3000'] {
		unicode_source := get_folder_icon(false,&unicode_folder,&cx) or { panic('missing Unicode-trimmed source') }
		assert *unicode_source.get() == 'source.svg'
	}
	empty_folder := '\u00a0\u2003\u3000'
	assert folder_icon_in_theme(&cx.active,&empty_folder,false) == none
	zero_width := '\u200bsrc\u200b'
	assert folder_icon_in_theme(&cx.active,&zero_width,false) == none
}

fn test_path_helper_edge_cases() {
	path := 'dir/foo/.'
	assert (file_name(&path) or { panic('missing name') }) == 'foo'
	parent := 'dir/..'
	assert file_name(&parent) == none
	hidden := '.data.json'
	assert (extension_or_hidden_file_name(&hidden) or { panic('missing hidden') }) == 'data.json'
	assert (file_extension(&hidden) or { panic('missing extension') }) == 'json'
	assert (multiple_extensions(&hidden) or { panic('missing multiple') }) == 'data.json'
	invalid := [u8(0xff)].bytestr()
	assert file_name(&invalid) == none
}

fn test_windows_filename_components_on_every_host() {
	for root in ['C:','C:\\','C:/','\\','/','C:.','C:..','\\\\server\\share',
		'\\\\server\\share\\','//server/share','\\\\?\\C:','\\\\?\\C:\\',
		'\\\\?\\UNC\\server\\share','\\\\?\\UNC\\server\\share\\','\\\\.\\COM1',
		'C:\\foo\\..','\\\\?\\C:\\foo\\.'] {
		assert file_name_for_style(&root,.windows) == none
	}
	for pair in [
		['C:foo','foo'],
		['C:foo\\.','foo'],
		['C:\\dir\\file.rs','file.rs'],
		['C:/dir/file.rs','file.rs'],
		['\\\\server\\share\\file.rs','file.rs'],
		['//server/share/file.rs','file.rs'],
		['\\\\?\\C:\\dir\\file.rs','file.rs'],
		['\\\\?\\UNC\\server\\share\\file.rs','file.rs'],
		['\\\\.\\COM1\\file','file'],
		['\\\\?\\C:\\foo/bar','foo/bar'],
	] {
		name := file_name_for_style(&pair[0],.windows) or { panic('missing Windows filename') }
		assert name == pair[1]
	}
}

fn test_unix_filename_components_keep_windows_characters() {
	for pair in [
		['C:','C:'],
		['C:foo','C:foo'],
		['C:\\dir\\file.rs','C:\\dir\\file.rs'],
		['\\\\server\\share','\\\\server\\share'],
		['//server/share','share'],
		['dir/foo/.','foo'],
	] {
		name := file_name_for_style(&pair[0],.unix) or { panic('missing Unix filename') }
		assert name == pair[1]
		$if !windows {
			assert (file_name(&pair[0]) or { panic('missing host filename') }) == pair[1]
		}
	}
}
