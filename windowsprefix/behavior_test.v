// vtest vflags: -ownership
module windowsprefix
fn test_disk_and_unc() {
	drive:='c:\\foo'
	p:=parse_prefix(&drive,false) or {panic('missing drive')}
	assert p.kind==.disk && p.drive==65+2
	unc:='\\\\host\\share\\file'
	u:=parse_prefix(&unc,false) or {panic('missing UNC')}
	assert u.kind==.unc && u.server=='host' && u.share=='share'
}
fn test_verbatim_disk() {
	path:='\\\\?\\C:\\foo'
	p:=parse_prefix(&path,false) or {panic('missing verbatim drive')}
	assert p.kind==.verbatim_disk && p.drive==67
}
