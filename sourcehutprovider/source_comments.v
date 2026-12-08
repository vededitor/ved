module sourcehutprovider

// Verbatim production comment inventory, anchored to the pinned Rust source.
// Rust source line 36:
// TODO: detecting self hosted instances by checking whether "sourcehut" is in the url or not
// Rust source line 37:
// is not very reliable. See https://github.com/zed-industries/zed/issues/26393 for more
// Rust source line 38:
// information.
// Rust source line 81:
// We don't trim the `.git` suffix here like we do elsewhere, as
// Rust source line 82:
// sourcehut treats a repo with `.git` suffix as a separate repo.
// Rust source line 83:
//
// Rust source line 84:
// For example, `git@git.sr.ht:~username/repo` and `git@git.sr.ht:~username/repo.git`
// Rust source line 85:
// are two distinct repositories.
