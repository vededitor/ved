// Port of crates/windows_resources/src/windows_resources.rs (rank 1349).
// Build helper used only from build scripts.
module windowsresources

import os
import strconv

fn git_sha() ?string {
	if sha := os.getenv_opt('ZED_COMMIT_SHA') {
		return sha
	}
	result := os.execute('git rev-parse HEAD')
	if result.exit_code != 0 { return none }
	return result.output.trim_space()
}

pub fn product_version() string {
	commit_sha := git_sha()
	pkg_version := os.getenv('CARGO_PKG_VERSION')
	mut metadata := os.getenv_opt('RELEASE_CHANNEL') or { 'dev' }
	if build_id := os.getenv_opt('GITHUB_RUN_NUMBER') {
		metadata += '.' + build_id
	}
	if sha := commit_sha { metadata += '.' + sha }
	return pkg_version + '+' + metadata
}

// Native embed_resource::compile adapter. The caller supplies its Windows
// resource compiler; no platform-specific tool is silently assumed available.
pub interface ResourceCompiler {
mut:
	compile_resource(path &string, manifest_optional bool) !
}

fn escape_path(path &string) string {
	return path.replace('\\', '\\\\')
}

pub fn resource_content(manifest bool, manifest_dir &string, channel &string, pkg_version &string, version &string) string {
	icon_filename, product_name := match *channel {
		'stable' { 'app-icon.ico', 'Zed' }
		'preview' { 'app-icon-preview.ico', 'Zed Preview' }
		'nightly' { 'app-icon-nightly.ico', 'Zed Nightly' }
		else { 'app-icon-dev.ico', 'Zed Dev' }
	}
	icon := os.join_path(*manifest_dir, '..', 'zed', 'resources', 'windows', icon_filename)
	icon_escaped := escape_path(&icon)
	mut manifest_line := ''
	if manifest {
		path := os.join_path(*manifest_dir, 'resources', 'manifest.xml')
		escaped := escape_path(&path)
		manifest_line = '1 24 "${escaped}"'
	}
	parts := pkg_version.split('.')
	mut numbers := []string{cap: 4}
	for i in 0 .. 4 {
		n := if i < parts.len { strconv.parse_uint(parts[i], 10, 16) or { u64(0) } } else { u64(0) }
		numbers << n.str()
	}
	file_version := numbers.join(',')
	// The resource paths can contain non-ASCII characters (e.g. when the
	// repository lives under a path with such characters). V strings are
	// encoded using UTF-8, but rc.exe decodes the .rc file using the ANSI code
	// page by default, which mangles those paths and makes it fail to find the
	// referenced files, so specify UTF-8 decoding.
	return '#pragma code_page(65001)
1 ICON "${icon_escaped}"
${manifest_line}

1 VERSIONINFO
FILEVERSION ${file_version}
PRODUCTVERSION ${file_version}
FILEFLAGSMASK 0x3fL
FILEFLAGS 0x0L
FILEOS 0x40004L
FILETYPE 0x1L
FILESUBTYPE 0x0L
BEGIN
    BLOCK "StringFileInfo"
    BEGIN
        BLOCK "040904b0"
        BEGIN
            VALUE "FileDescription", "${product_name}\\0"
            VALUE "FileVersion", "${*pkg_version}\\0"
            VALUE "ProductName", "${product_name}\\0"
            VALUE "ProductVersion", "${*version}\\0"
            VALUE "CompanyName", "Zed Industries, Inc.\\0"
            VALUE "LegalCopyright", "Copyright 2022 - 2025 Zed Industries, Inc.\\0"
        END
    END
    BLOCK "VarFileInfo"
    BEGIN
        VALUE "Translation", 0x0409, 1200
    END
END
'
}

pub fn compile(manifest bool, mut compiler ResourceCompiler) ! {
	manifest_dir := os.getenv_opt('CARGO_MANIFEST_DIR') or { return error('CARGO_MANIFEST_DIR is not set') }
	channel := os.getenv_opt('RELEASE_CHANNEL') or { 'dev' }
	pkg_version := os.getenv('CARGO_PKG_VERSION')
	version := product_version()
	content := resource_content(manifest, &manifest_dir, &channel, &pkg_version, &version)
	out_dir := os.getenv_opt('OUT_DIR') or { return error('OUT_DIR is not set') }
	rc_path := os.join_path(out_dir, 'zed_resources.rc')
	os.write_file(rc_path.clone(), content)!
	if toolkit_path := os.getenv_opt('ZED_RC_TOOLKIT_PATH') {
		rc_exe := os.join_path(toolkit_path, 'rc.exe')
		os.setenv('RC', rc_exe, true)
	}
	compiler.compile_resource(&rc_path, true)!
}
