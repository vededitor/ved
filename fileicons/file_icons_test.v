// vtest vflags: -ownership
module fileicons

import icontheme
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
