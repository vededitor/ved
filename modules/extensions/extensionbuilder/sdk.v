module extensionbuilder

import os

pub fn file_newer_than_deps(target &string, dependencies &[]string, host &Host) !bool {
	if !host.try_exists(target)! { return false }
	target_metadata:=host.metadata(target)!
	for dependency in dependencies {
		if !host.try_exists(dependency)! { continue }
		metadata:=host.metadata(dependency)!
		if target_metadata.modified_ns<metadata.modified_ns { return false }
	}
	return true
}

pub fn wasi_sdk_clang_path(directory &string, executable_suffix &string) string { return os.join_path(directory.clone(),'bin','clang'+executable_suffix.clone()) }

pub fn installed_wasi_sdk_version(directory &string, host &Host) ?string {
	path:=os.join_path(directory.clone(),'VERSION')
	contents:=host.read_text(&path) or {
		if !is_not_found(err) { message:='failed to read wasi-sdk version from "${path}": ${err}';host.log_warn(&message) }
		return none
	}
	if contents.len==0 { return none }
	first:=contents.split_into_lines()
	if first.len==0 { return none }
	return first[0].clone()
}
fn is_not_found(err IError) bool { if err is IoError { return err.kind==.not_found };return false }

pub fn wasi_sdk_platform(os_name &string, architecture &string) ?string {
	arch:=match *architecture { 'x86_64' {'x86_64'} 'aarch64' {'arm64'} else {return none} }
	platform:=match *os_name { 'macos' {'macos'} 'linux','freebsd' {'linux'} 'windows' {'windows'} else {return none} }
	return '${arch}-${platform}'
}

pub fn (builder &ExtensionBuilder) install_wasi_sdk_if_needed() !string {
	host:=builder.host.get()
	if sdk_path:=host.wasi_sdk_path {
		if sdk_path.len>0 {
			clang:=wasi_sdk_clang_path(&sdk_path,&host.executable_suffix)
			if metadata:=host.metadata(&clang) {
				if metadata.is_file { builder.info('using wasi-sdk from WASI_SDK_PATH: "${sdk_path}"');return clang }
			}
			builder.warn('WASI_SDK_PATH is set to "${sdk_path}" but clang was not found at "${clang}", falling back to download')
		}
	}
	directory:=os.join_path(builder.cache_dir.clone(),'wasi-sdk')
	clang:=wasi_sdk_clang_path(&directory,&host.executable_suffix)
	builder.update_wasi_sdk_if_needed(&directory,&clang) or {
		if metadata:=host.metadata(&clang) {
			if metadata.is_file {
				installed:=installed_wasi_sdk_version(&directory,host) or { 'unknown' }
				builder.warn('failed to install wasi-sdk ${wasi_sdk_version}.0, using cached wasi-sdk ${installed} from "${directory}": ${err}')
				return clang
			}
		}
		return err
	}
	return clang
}

pub fn (builder &ExtensionBuilder) update_wasi_sdk_if_needed(directory &string, clang_path &string) ! {
	host:=builder.host.get()
	if version:=installed_wasi_sdk_version(directory,host) {
		if version=='${wasi_sdk_version}.0' {
			if metadata:=host.metadata(clang_path) { if metadata.is_file { return } }
		}
	}
	platform:=wasi_sdk_platform(&host.os_name,&host.architecture) or { return error('wasi-sdk is not available for platform ${host.os_name}') }
	url:='${wasi_sdk_url}wasi-sdk-${wasi_sdk_version}/wasi-sdk-${wasi_sdk_version}.0-${platform}.tar.gz'
	builder.info('downloading wasi-sdk to "${*directory}"')
	temporary:=os.join_path(builder.cache_dir.clone(),'wasi-sdk-temp')
	host.remove_dir_all(&temporary) or {}
	host.create_dir_all(&temporary) or { return error('creating extraction directory: ${err}') }
	// Write the response to a temporary file
	archive:=os.join_path(builder.cache_dir.clone(),'wasi-sdk.tar.gz')
	host.download_to_file(&url,&archive,true)!
	builder.info('un-tarring wasi-sdk to "${temporary}"')
	// Shell out to tar to extract the archive
	spec:=ProcessSpec{command:'tar',args:['-xzf',archive.clone(),'-C',temporary.clone()]}
	output:=host.run(&spec) or { return error('running tar: ${err}') }
	if !output.success { return error('failed to extract wasi-sdk archive: ${output.stderr}') }
	builder.info('finished downloading wasi-sdk')
	// Clean up the temporary tar.gz file
	host.remove_file(&archive) or {}
	entries:=host.read_dir(&temporary)!
	if entries.len==0 { return error('no content') }
	inner:=entries[0].clone()
	host.remove_dir_all(directory) or { if !is_not_found(err) { return error('removing outdated wasi-sdk: ${err}') } }
	host.rename(&inner,directory) or { return error('moving extracted wasi directory: ${err}') }
	host.remove_dir_all(&temporary) or {}
}
