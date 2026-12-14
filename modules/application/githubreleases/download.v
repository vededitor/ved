// SPDX-License-Identifier: Apache-2.0
// Port of crates/github_releases/src/github_releases.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module githubreleases

import os
import json2
import sync.arc
import modules.network.httpclientcore

#flag -lcrypto
#include <openssl/evp.h>
#include <stdlib.h>

fn C.EVP_MD_CTX_new() voidptr
fn C.EVP_MD_CTX_free(voidptr)
fn C.EVP_sha256() voidptr
fn C.EVP_DigestInit_ex(voidptr, voidptr, voidptr) int
fn C.EVP_DigestUpdate(voidptr, voidptr, uint) int
fn C.EVP_DigestFinal_ex(voidptr, &u8, &u32) int
fn C.EVP_MD_CTX_copy_ex(voidptr, voidptr) int
fn C.mkdtemp(&char) &char

pub enum AssetKind { tar_gz tar_bz2 gz zip }
pub enum Compression { gzip bzip2 }
pub struct DownloadedAsset {
pub:
	kind AssetKind
	raw_binary ?string
}
pub struct GithubBinaryMetadata {
pub:
	metadata_version u64
	digest ?string
}
pub fn sha256_matches(actual &string, expected &string) bool { return actual.to_lower() == expected.to_lower() }
pub fn read_from_file(path &string) !GithubBinaryMetadata {
	content := os.read_file(*path) or { return error('reading metadata file at ${*path}: ${err.msg()}') }
	return json2.decode[GithubBinaryMetadata](content) or { return error('parsing metadata file at ${*path}: ${err.msg()}') }
}
pub fn (metadata &GithubBinaryMetadata) write_to_file(path &string) ! {
	content := json2.encode(metadata)
	os.write_file(*path, content) or { return error('writing metadata file at ${*path}: ${err.msg()}') }
}

pub interface ArchiveAdapter {
	decompress(kind Compression, bytes []u8) ![]u8
	unpack_tar(destination &string, bytes []u8, preserve_mtime bool) !
	extract_zip(destination &string, archive_path &string, seekable bool) !
}
pub struct UnavailableArchive {}
pub fn (adapter &UnavailableArchive) decompress(kind Compression, bytes []u8) ![]u8 { return error('archive decompression adapter unavailable') }
pub fn (adapter &UnavailableArchive) unpack_tar(destination &string, bytes []u8, preserve_mtime bool) ! { return error('tar extraction adapter unavailable') }
pub fn (adapter &UnavailableArchive) extract_zip(destination &string, archive_path &string, seekable bool) ! { return error('zip extraction adapter unavailable') }

pub struct ServiceStorage { client httpclientcore.Client archive ArchiveAdapter }
pub struct Services implements IClone { owner arc.Arc[ServiceStorage] }
pub fn new_services(client httpclientcore.Client, archive ArchiveAdapter) Services { return Services{owner: arc.new(ServiceStorage{client: client, archive: archive})} }
pub struct DownloadTask {
	services Services
	url string
	digest ?string
	destination string
	asset DownloadedAsset
}
pub fn download_server_binary(services Services, url &string, digest ?string, destination &string, kind AssetKind) DownloadTask {
	return spawn_download(services, url, digest, destination, DownloadedAsset{kind: kind})
}
pub fn download_server_raw_binary(services Services, url &string, digest ?string, destination &string, binary_file_name &string) DownloadTask {
	return spawn_download(services, url, digest, destination, DownloadedAsset{raw_binary: binary_file_name.clone()})
}
pub fn spawn_download(services Services, url &string, digest ?string, destination &string, asset DownloadedAsset) DownloadTask {
	return DownloadTask{services: services, url: url.clone(), digest: digest, destination: destination.clone(), asset: asset}
}
pub fn (task DownloadTask) run() ! {
	download_server_asset(&task.services, &task.url, task.digest, &task.destination, task.asset)!
}
fn staging_directory(parent &string) !string {
	template := os.join_path(*parent, '.tmp-github-download-XXXXXX')
	mut bytes := template.bytes()
	bytes << u8(0)
	result := unsafe { C.mkdtemp(&char(bytes.data)) }
	if result == unsafe { nil } { return error('creating staging directory in ${*parent}') }
	return unsafe { cstring_to_vstring(result) }
}
pub fn download_server_asset(services &Services, url &string, digest ?string, destination &string, asset DownloadedAsset) ! {
	response := services.owner.get().client.get(url, httpclientcore.AsyncBody{}, true).run() or { return error('downloading release from ${*url}: ${err.msg()}') }
	if response.status < 200 || response.status >= 300 { return error('downloading ${*url} failed with status ${response.status}') }
	if *destination == '/' || destination.len == 0 { return error('destination path has no parent: ${*destination}') }
	parent := os.dir(*destination)
	staging := staging_directory(&parent)!
	defer { os.rmdir_all(staging) or {} }
	staged := os.join_path(staging, 'download')
	if file_name := asset.raw_binary {
		os.mkdir(staged)!
		binary := os.join_path(staged, file_name)
		mut writer := FileWriter{file: os.create(binary)!}
		defer { writer.close() or {} }
		download_to_writer(&response.body.bytes, mut writer, digest, url)!
		os.chmod(binary, 0o755)!
	} else {
		download_and_extract(services, &response.body.bytes, digest, url, &staging, &staged, asset.kind)!
	}
	// `remove_dir_all` removes a symlink itself without following it, including dangling ones.
	if os.is_link(*destination) { os.rm(*destination)! }
	else if os.is_dir(*destination) { os.rmdir_all(*destination)! }
	os.rename(staged, *destination) or { return error('renaming ${staged} to ${*destination}: ${err.msg()}') }
}
pub fn download_and_extract(services &Services, body &[]u8, digest ?string, url &string, staging &string, staged &string, kind AssetKind) ! {
	// Buffer on the destination's volume rather than a possibly RAM-backed system temp dir.
	asset_path := os.join_path(*staging, 'asset')
	mut writer := FileWriter{file: os.create(asset_path)!}
	download_to_writer(body, mut writer, digest, url)!
	writer.close()!
	if kind != .gz { os.mkdir(*staged)! }
	stream_file_archive(services, &asset_path, url, staged, kind) or { return error('extracting ${*url} into ${*staged}: ${err.msg()}') }
}

pub interface Writer {
mut:
	write(bytes &[]u8) !int
	flush() !
	close() !
}
pub struct FileWriter implements Owned, Drop {
mut:
	file os.File
	closed bool
}
pub fn (mut writer FileWriter) write(bytes &[]u8) !int { return writer.file.write(*bytes) }
pub fn (mut writer FileWriter) flush() ! { writer.file.flush() }
pub fn (mut writer FileWriter) close() ! {
	if !writer.closed { writer.file.close(); writer.closed = true }
}
fn (mut writer FileWriter) drop() { writer.close() or {} }

pub struct HashingWriter implements Owned, Drop { context voidptr }
pub fn new_hashing_writer() !HashingWriter {
	context := C.EVP_MD_CTX_new()
	if context == unsafe { nil } { return error('allocating SHA-256 context') }
	if C.EVP_DigestInit_ex(context, C.EVP_sha256(), unsafe { nil }) != 1 {
		C.EVP_MD_CTX_free(context)
		return error('initializing SHA-256')
	}
	return HashingWriter{context: context}
}
fn (mut hash HashingWriter) drop() { C.EVP_MD_CTX_free(hash.context) }
pub fn (hash &HashingWriter) poll_write(mut writer Writer, bytes &[]u8) !int {
	n := writer.write(bytes)!
	if n < 0 || n > bytes.len { return error('writer returned invalid byte count') }
	if n > 0 && C.EVP_DigestUpdate(hash.context, bytes.data, uint(n)) != 1 { return error('updating SHA-256') }
	return n
}
pub fn (hash &HashingWriter) poll_flush(mut writer Writer) ! { writer.flush()! }
pub fn (hash &HashingWriter) poll_close(mut writer Writer) ! { writer.close()! }
pub fn (hash &HashingWriter) hex_digest() !string {
	context := C.EVP_MD_CTX_new()
	if context == unsafe { nil } { return error('allocating SHA-256 result') }
	defer { C.EVP_MD_CTX_free(context) }
	if C.EVP_MD_CTX_copy_ex(context, hash.context) != 1 { return error('copying SHA-256') }
	mut result := []u8{len: 32}
	mut length := u32(0)
	if C.EVP_DigestFinal_ex(context, result.data, &length) != 1 || length != 32 { return error('finishing SHA-256') }
	return result.hex()
}
pub fn download_to_writer(body &[]u8, mut writer Writer, digest ?string, url &string) ! {
	hash := new_hashing_writer()!
	mut position := 0
	for position < body.len {
		end := if position + 8192 < body.len { position + 8192 } else { body.len }
		chunk := (*body)[position..end].clone()
		n := hash.poll_write(mut writer, &chunk) or { return error('saving downloaded contents from ${*url}: ${err.msg()}') }
		if n == 0 { return error('saving downloaded contents from ${*url}: write zero') }
		position += n
	}
	if expected := digest {
		actual := hash.hex_digest()!
		if !sha256_matches(&actual, &expected) { return error('${*url} asset got SHA-256 mismatch. Expected: ${expected}, Got: ${actual}') }
	}
}
pub fn stream_file_archive(services &Services, archive_path &string, url &string, destination &string, kind AssetKind) ! {
	match kind {
		.tar_gz { extract_tar_gz(services, destination, url, os.read_bytes(*archive_path)!)! }
		.tar_bz2 { extract_tar_bz2(services, destination, url, os.read_bytes(*archive_path)!)! }
		.gz { extract_gz(services, destination, url, os.read_bytes(*archive_path)!)! }
		.zip {
			mut seekable := true
			$if windows { seekable = false }
			services.owner.get().archive.extract_zip(destination, archive_path, seekable)!
		}
	}
}
pub fn extract_tar_gz(services &Services, destination &string, url &string, from []u8) ! {
	bytes := services.owner.get().archive.decompress(.gzip, from)!
	unpack_tar_archive(services, destination, url, bytes)!
}
pub fn extract_tar_bz2(services &Services, destination &string, url &string, from []u8) ! {
	bytes := services.owner.get().archive.decompress(.bzip2, from)!
	unpack_tar_archive(services, destination, url, bytes)!
}
pub fn unpack_tar_archive(services &Services, destination &string, url &string, bytes []u8) ! {
	// We don't need to set the modified time. It's irrelevant to downloaded
	// archive verification, and some filesystems return errors when asked to
	// apply it after extraction.
	services.owner.get().archive.unpack_tar(destination, bytes, false) or { return error('extracting ${*url} to ${*destination}: ${err.msg()}') }
}
pub fn extract_gz(services &Services, destination &string, url &string, from []u8) ! {
	bytes := services.owner.get().archive.decompress(.gzip, from)!
	mut file := os.create(*destination) or { return error('creating a file ${*destination} for a download from ${*url}: ${err.msg()}') }
	defer { file.close() }
	unsafe { file.write_full_buffer(bytes.data, uint(bytes.len)) } or { return error('extracting ${*url} to ${*destination}: ${err.msg()}') }
}
