// Zed crates/gpui_linux/src/linux/wayland/cursor.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module waylandcursor

pub const default_cursor_icon_name = 'default'
pub struct CursorImage {
pub:
	buffer u64
	width u32
	height u32
	hot_x u32
	hot_y u32
}
pub struct LoadedTheme {
pub:
	theme u64
	name ?string
	scaled_size u32
}
// Native Wayland/V UI host retains connection and shared memory handles;
// the cursor owns its surface and currently loaded theme.
pub interface CursorHost {
mut:
	create_surface() u64
	load_theme(connection u64,shm u64,name ?string,size u32) !u64
	get_cursor(theme u64,name &string) ?CursorImage
	set_buffer_scale(surface u64,scale int)
	set_cursor(pointer u64,serial u32,surface u64,hot_x int,hot_y int)
	attach(surface u64,buffer u64)
	damage(surface u64,width int,height int)
	commit(surface u64)
	warn(message &string)
}
pub type ReleaseHandle = fn (u64)
fn noop(_ u64) {}
pub struct Cursor implements Drop {
	connection u64
	shm u64
mut:
	loaded_theme ?LoadedTheme
	size u32
	scaled_size u32
	surface u64
	release_theme ReleaseHandle = noop
	release_surface ReleaseHandle = noop
}
pub fn new(connection u64,shm u64,size u32,mut host CursorHost,release_theme ReleaseHandle,release_surface ReleaseHandle) Cursor {
	mut cursor:=Cursor{connection:connection,shm:shm,size:size,scaled_size:size,surface:host.create_surface(),release_theme:release_theme,release_surface:release_surface}
	cursor.set_theme_internal(none,mut host)
	return cursor
}
pub fn (mut cursor Cursor) drop() {
	if theme:=cursor.loaded_theme {cursor.release_theme(theme.theme)}
	cursor.loaded_theme=none
	if cursor.surface!=0 {cursor.release_surface(cursor.surface);cursor.surface=0}
}
fn (mut cursor Cursor) set_theme_internal(name ?string,mut host CursorHost) {
	if theme:=cursor.loaded_theme {
		if theme.name==name && theme.scaled_size==cursor.scaled_size {return}
	}
	mut load_name := ?string(none)
	if value := name { load_name = value.clone() }
	theme:=host.load_theme(cursor.connection,cursor.shm,load_name,cursor.scaled_size) or {
		message:='Wayland: Failed to load cursor theme: ${err.msg()}'
		host.warn(&message)
		return
	}
	if previous:=cursor.loaded_theme {cursor.release_theme(previous.theme)}
	cursor.loaded_theme=LoadedTheme{theme:theme,name:name,scaled_size:cursor.scaled_size}
}
pub fn (mut cursor Cursor) set_theme(name string,mut host CursorHost) {cursor.set_theme_internal(name,mut host)}
fn (mut cursor Cursor) set_scaled_size(size u32,mut host CursorHost) {
	cursor.scaled_size=size
	mut name:=?string(none)
	if theme:=cursor.loaded_theme {if value:=theme.name {name=value.clone()}}
	cursor.set_theme_internal(name,mut host)
}
pub fn (mut cursor Cursor) set_size(size u32,mut host CursorHost) {
	cursor.size=size
	cursor.set_scaled_size(size,mut host)
}
pub fn (mut cursor Cursor) set_icon(pointer u64,serial u32,names &[]string,scale int,mut host CursorHost) {
	if scale<=0 || u64(cursor.size)*u64(scale)>u64(0xffffffff) {return}
	cursor.set_scaled_size(cursor.size*u32(scale),mut host)
	theme:=cursor.loaded_theme or {message:='Wayland: Unable to load cursor themes';host.warn(&message);return}
	mut image:=?CursorImage(none)
	for i in 0 .. names.len {
		if candidate:=host.get_cursor(theme.theme,&(*names)[i]) {image=candidate;break}
	}
	if image==none {
		default_name:=default_cursor_icon_name
		if candidate:=host.get_cursor(theme.theme,&default_name) {
			image=candidate
			message:='wayland: Unable to get cursor icon ${*names}. Using default cursor icon: ${default_name}'
			host.warn(&message)
		} else {
			name:=theme.name or {'default'}
			message:='wayland: Unable to fallback on default cursor icon ${default_name} for theme ${name}'
			host.warn(&message)
			return
		}
	}
	buffer:=image or {return}
	host.set_buffer_scale(cursor.surface,scale)
	host.set_cursor(pointer,serial,cursor.surface,int(buffer.hot_x)/scale,int(buffer.hot_y)/scale)
	host.attach(cursor.surface,buffer.buffer)
	host.damage(cursor.surface,int(buffer.width),int(buffer.height))
	host.commit(cursor.surface)
}
