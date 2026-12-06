// SPDX-License-Identifier: GPL-3.0-or-later
module dapadapterregistry

import os

pub fn download_adapter_from_github(name DebugAdapterName, version AdapterVersion, file_type DownloadedFileType, delegate &DapDelegate) !string {
	filesystem := delegate.fs()
	fs := filesystem.get()
	root := fs.adapters_dir()!
	adapter_path := os.join_path(root, name.str())
	version_path := os.join_path(adapter_path, '${name.str()}_${version.tag_name}')
	if fs.exists(&version_path)! { return version_path }
	if !fs.exists(&adapter_path)! {
		fs.create_dir(&adapter_path) or { return error('Failed creating adapter path: ${err.msg()}') }
	}
	delegate.output_to_console('Downloading from ${version.url}...')!
	client := delegate.http_client()
	response := client.get().get(&version.url, true) or { return error('Error downloading release: ${err.msg()}') }
	if response.status < 200 || response.status >= 300 {
		return error('download failed with status ${response.status}')
	}
	delegate.output_to_console('Download complete'.to_owned())!
	match file_type.kind {
		.gzip_tar { fs.extract_gzip_tar(&version_path, &response.body)! }
		.zip, .vsix {
			zip_path := with_zip_extension(&version_path)
			fs.write_file(&zip_path, &response.body)!
			fs.extract_zip(&version_path, &zip_path) or { delegate.hooks.warn('ZIP extraction error: ${err.msg()}. Ignoring...') }
			remove_matching(fs, &adapter_path, &version_path, true)
		}
	}
	remove_matching(fs, &adapter_path, &version_path, false)
	return version_path
}

fn with_zip_extension(path &string) string {
	extension := os.file_ext(*path)
	return path[..path.len - extension.len] + '.zip'
}

fn remove_matching(fs &Fs, directory &string, keep &string, zip_only bool) {
	entries := fs.list_entries(directory) or { return }
	for entry in entries {
		if (zip_only && entry.ends_with('.zip')) || (!zip_only && entry != *keep) {
			fs.remove_entry(&entry) or { continue }
		}
	}
}
