// SPDX-License-Identifier: GPL-3.0-or-later
module githubreleaseapi

import sync.arc
import json
import net.urllib

pub const github_api_url='https://api.github.com'
pub const request_timeout_secs=10
pub struct GitHubLspBinaryVersion implements IClone {pub: name string; url string; digest ?string}
pub struct GithubReleaseAsset implements IClone {
pub:
 name string
 browser_download_url string
pub mut:
 digest ?string
}
pub struct GithubRelease implements IClone {
pub:
 tag_name string
 pre_release bool @[json:'prerelease']
 tarball_url string
 zipball_url string
pub mut:
 assets []GithubReleaseAsset
}
pub fn deserialize_sha256_digest(digest ?string) ?string {
 if value:=digest{return value.trim_string_left('sha256:')}
 return none
}
pub struct Request {
pub:
 url string
 timeout_secs int=10
 follow_redirects bool=true
 authorization ?string
}
pub struct Response {pub: status int; body string}
pub interface HttpClient {
 send(Request) !Response
}
pub fn github_api_request(url string,token ?string) Request {
 return Request{url:url,authorization:if value:=token{?string('Bearer ${value}')}else{none}}
}
fn get_body(url string,http &HttpClient,token ?string) !string {
 // Host must not forward authorization to a different origin on redirects.
 response:=http.send(github_api_request(url,token)) or {return error('error fetching latest release: ${err.msg()}')}
 if response.status>=400&&response.status<500{return error('status error ${response.status}, response: ${response.body}')}
 return response.body
}
fn normalize(mut release GithubRelease) {
 for i in 0 .. release.assets.len {release.assets[i].digest=deserialize_sha256_digest(release.assets[i].digest.clone())}
}
pub fn select_release(releases []GithubRelease,require_assets bool,pre_release bool) !GithubRelease {
 mut items:=releases
 items.reverse_in_place()
 for items.len>0 {
  mut release:=items.pop()
  if (!require_assets||release.assets.len>0)&&release.pre_release==pre_release{normalize(mut release);return release}
 }
 return error('finding a prerelease')
}
pub fn latest_github_release(repo &string,require_assets bool,pre_release bool,http arc.Arc[HttpClient],token ?string) !GithubRelease {
 body:=get_body('${github_api_url}/repos/${*repo}/releases',http.get(),token)!
 releases:=json.decode([]GithubRelease,body) or {return error('error deserializing latest release: ${err.msg()}')}
 return select_release(releases,require_assets,pre_release)
}
pub fn get_release_by_tag_name(repo &string,tag &string,http arc.Arc[HttpClient],token ?string) !GithubRelease {
 body:=get_body('${github_api_url}/repos/${*repo}/releases/tags/${urllib.path_escape(*tag)}',http.get(),token)!
 mut release:=json.decode(GithubRelease,body) or {return error('error deserializing GitHub release: ${err.msg()}')}
 normalize(mut release)
 return release
}
pub enum AssetKind {tar_gz tar_bz2 gz zip}
pub fn build_asset_url(repo &string,tag &string,kind AssetKind) !string {
 extension:=match kind{.tar_gz{'tar.gz'}.tar_bz2{'tar.bz2'}.gz{'gz'}.zip{'zip'}}
 // Tags can contain slashes; escape the entire filename as one path segment.
 filename:=urllib.path_escape('${*tag}.${extension}')
 return 'https://github.com/${*repo}/archive/refs/tags/${filename}'
}
