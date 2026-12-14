// Port of tooling/xtask/src/tasks/gpui/validation/apache_licensed.rs (Zed rank 1259).
module apachelicensecheck

import os

pub const apache_license = 'Apache-2.0'
pub const apache_license_file = 'LICENSE-APACHE'
// License files that contradict apache_license_file when present alongside it.
pub const conflicting_license_files = ['LICENSE-GPL', 'LICENSE-AGPL']

pub struct Package {
pub:
	name string
	manifest_path string
	license ?string
	in_workspace bool
}

pub struct LicenseViolation {
pub:
	package string
	message string
}

pub fn check_package(package &Package) []LicenseViolation {
	mut violations := []LicenseViolation{}
	if !package.in_workspace { return violations }
	directory := os.dir(package.manifest_path)
	if directory.len == 0 { return violations }
	if license := package.license {
		if license != apache_license {
			violations << LicenseViolation{package: package.name.clone(), message: 'expected license = "Apache-2.0", found "${license}"'}
		}
	} else {
		violations << LicenseViolation{package: package.name.clone(), message: 'missing license = "Apache-2.0"'}
	}
	path := os.join_path(directory, apache_license_file)
	if !os.is_link(path) || !os.exists(path) || os.file_name(os.real_path(path)) != apache_license_file {
		violations << LicenseViolation{package: package.name.clone(), message: '${apache_license_file} must be a symlink to ${apache_license_file}'}
	}
	for filename in conflicting_license_files {
		if os.exists(os.join_path(directory, filename)) {
			violations << LicenseViolation{package: package.name.clone(), message: '${filename} conflicts with ${apache_license_file}'}
		}
	}
	return violations
}

pub fn check(packages &[]Package) []LicenseViolation {
	mut violations := []LicenseViolation{}
	for package in packages {
		violations << check_package(&package)
	}
	return violations
}
