# Rank 16: dev-container adapter contracts

The `devcontainer` module translates the production prefix of
`crates/dev_container/src/devcontainer_manifest.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. Its [function map](devcontainer_translation_map.json)
accounts for all 80 source entries. The two Windows/non-Windows pairs share
platform-aware V implementations. All 158 production comments are retained in
`devcontainer/source_comments.v`, alongside adapted comments in the logic files.
The source's inline test module is excluded. No tests were written or run.

## Executable local logic

The translation performs configuration variable replacement; identity hashing;
build-type and base-image selection; local-feature traversal; feature ordering,
option and metadata merging; Dockerfile and shell-script generation; Compose
build/runtime override construction; project naming; command argument creation;
existing-container selection; UID update decisions; and lifecycle orchestration.
Calls between these functions are direct V calls.

`DevContainerManifest` owns its configuration, environment, paths, feature
descriptors, and retained Docker inspection. Borrowed receivers inspect values;
`mut` receivers update state. Retained data uses explicit clones, including
recursive JSON values. Optional fields retain the distinction between missing
configuration and present empty/false values. Rust `Arc<dyn ...>` service objects
become stable service IDs, carried on each host request.

The source's operational `async` functions become blocking `!` functions. Each
host call must finish its external operation before returning a result. This
preserves sequential ordering and source error branches, but it does not provide
Rust's async executor or cooperative suspension. A GUI embedding should dispatch
startup on its worker/executor and keep that host bound to the manifest's service
IDs. Do not treat request creation as successful external execution.

## Connecting a host

Set `Host.handler` to a callback of type:

```v
fn (request &devcontainer.HostRequest) !devcontainer.HostValue
```

The callback receives an owned request snapshot by reference. `Host.perform`
attaches filesystem, HTTP, Docker, and command-runner IDs and records the request
before invoking the callback. A callback that retains any payload must clone it.
Errors propagate through the translated source's existing error conversions and
fallback paths. Requests with missing handlers fail explicitly. Returning the
wrong `HostValue` variant also fails; no placeholder reports a fabricated Docker,
filesystem, OCI, parser, or process result.

Initialize `platform`, `temp_directory`, and `now_unix_ms` from the native host.
The source's Windows UID branch is a no-op; the non-Windows branch queries native
UID/GID and creates the translated update image as needed. `docker.new` selects
Docker or Podman, preserves the optional BuildKit preference, and returns the
actual backend ID, CLI name, and BuildKit capability. Every manifest operation
rebinds the host to its retained service IDs, so
sequentially sharing one host between manifests preserves resource identity.
The caller must synchronize concurrent access to a mutable host.

## External operations

| Request operation | Required input and result |
| --- | --- |
| `docker.new` | `text` CLI and optional BuildKit preference in `parameters`; return `HostDockerBackend` with actual capabilities |
| `fs.load`, `fs.load_bytes` | `path`; return `HostText` or `HostBytes`, preserving filesystem failures |
| `fs.write`, `fs.create_dir` | Destination and bytes where applicable; return `HostVoid` only after completion |
| `fs.is_dir`, `fs.is_file` | Path predicate; return `HostBool` |
| `fs.read_dir_items` | Recursive preorder including the requested root itself; return `HostEntries` with each full path and directory flag; directories precede descendants |
| `docker.inspect` | Image/container identifier in `text`; return `HostInspect` with image user, environment, labels, mounts and state |
| `docker.get_compose_config` | Ordered Compose `paths`; return `HostCompose`, preserving absent configuration |
| `docker.compose_build` | Ordered files, project name and optional services; `services_present` distinguishes absence from an empty list; return `HostVoid` |
| `docker.start_container` | Container ID; return `HostVoid` after native startup |
| `docker.find_process_by_filters` | Label filters in `paths`; return every matching `DockerPs` in `HostProcesses`; local code handles zero, one or multiple matches |
| `command.run` | Command program, arguments, environment and current directory; run through the injected command runner and return `HostOutput` |
| `command.output` | Direct native command used for host identity; return `HostOutput` independently of the injected runner |
| `docker.exec` | Container ID, workspace directory, remote user, environment and command; return `HostVoid` after native execution |
| `lifecycle.run` | Owned lifecycle script and local directory; execute the dependency's command sequence with the injected runner and return `HostVoid` |
| `oci.get_token` | Registry and repository path; return token in `HostText` |
| `oci.get_manifest` | Registry, path, token and version; return actual ordered layers in `HostOciManifest` |
| `oci.download_tarball` | Token, registry, path, digest, media type and extraction destination; download/extract with the native dependency and return `HostVoid` |
| `config.deserialize`, `config.deserialize_value` | Lenient source JSON text or substituted JSON tree; return schema-decoded `HostConfig` |
| `json_lenient.deserialize` | Source JSON text; return `HostJson`, retaining the dependency's accepted JSON syntax and numeric values |
| `feature.deserialize` | Feature JSON tree; return schema-decoded `HostFeature` |
| `yaml.first_document_mapping_keys` | YAML source; return the first document's top-level mapping keys in `HostStringList` |
| `regex.dockerfile_args` | Text plus exact pattern `(?:^|\s)(\w+)=`; return `HostAssignments` with UTF-8 byte offsets and captured keys |

The `fs.read_dir_items` adapter follows `crates/fs/src/fs.rs`: recurse in native
directory-stream order, skip errors yielded by individual stream items, and
propagate metadata, opening-directory, and recursive traversal errors. Include
the root even if it is a regular file.

`CommandOutput` retains success, stdout, stderr, exit status, and independent
UTF-8-validity flags. Use the source's decoding behavior: some paths require
valid UTF-8 and others use lossy decoding. `HostIoError.kind` must distinguish
missing files, paths that are directories, and other I/O errors; Compose project
name probing ignores only the first two kinds.

JSON schema decoding, YAML parsing, Regex capture matching, process execution,
OCI transport/extraction, and Docker operations originate in other Rust modules
or dependencies and remain explicit integration contracts. Their payloads carry
the data needed by the translated local decisions. The feature and mount pure
accessors, configuration validation, Compose JSON serialization, quoting, and
other small dependencies needed for those decisions are implemented locally.

## Compatibility details

Identity hashing uses Rust's zero-key SipHash-1-3 `DefaultHasher` algorithm and
the `0xff` string terminator. Labels sort by key before hashing. This is tied to
the pinned Rust implementation; `DefaultHasher` does not promise a stable
algorithm across future toolchains.

Generated Unicode classification and full case mappings come from the Rust
1.100.0 tables declared by the source toolchain. They preserve Unicode
alphanumeric identifiers, expanded uppercase/lowercase mappings and contextual
Greek sigma. [Unicode provenance](devcontainer_unicode.json) records the exact
source and hash; `scripts/generate_devcontainer_unicode.py` reproduces the data.

Dockerfile line processing retains Rust's LF/CRLF behavior, Unicode trimming,
ASCII keyword comparisons, target-stage selection and argument boundaries.
Path helpers use the compilation target’s path semantics, matching Rust
`std::path`: Windows builds recognize drive/UNC/verbatim prefixes; Unix builds
retain Windows-shaped names as ordinary filename characters. Components, roots,
parent/basename behavior, relative prefixes and invalid-UTF-8 failures are
preserved. Host and manifest platform defaults use the native OS; explicitly
overriding that field controls the translated UID and label branches without
changing the build target’s filesystem syntax.

Mount target replacement, environment overrides, user precedence, service lists,
project-name sources and metadata allowlists follow their source branches.
Generated UID/install/post-start scripts retain the source shell text. The
post-start marker updates only after all commands succeed. Command joining that
the source intentionally leaves unquoted remains unquoted; explicit shell and
Compose escaping occurs at the same source call sites.

## Compilation and practical scope

Build with `-ownership -enable-globals -nocache -no-parallel`, using the pinned
compiler and existing allocator patch described in the root README. The whole
module shared-library build compiles functions that the combined example does
not call. The combined example demonstrates pure configuration/metadata logic
without requiring native services.

Compilation, static inventories and example execution establish the recorded
coverage and build results. They do not establish runtime equivalence with all
upstream Docker, Compose, OCI, platform and failure scenarios. Native integration
still requires the adapters above; see [the validation record](devcontainer_validation.md).
