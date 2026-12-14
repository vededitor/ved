// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

// Complete indexed production-source comment ledger for devcontainer_manifest.rs.
// Adapted ownership and host-adapter comments also accompany the translated logic.

// devcontainer_manifest.rs:213
// // HOME is user-specific, and we will often not run as the image user

// devcontainer_manifest.rs:236
// // No closing `}` => malformed variable reference => paste as is.

// devcontainer_manifest.rs:251
// // Empty variable name => paste as is.

// devcontainer_manifest.rs:325
// /// Gets the base image from the devcontainer with the following precedence:

// devcontainer_manifest.rs:326
// /// - The devcontainer image if an image is specified

// devcontainer_manifest.rs:327
// /// - The image sourced in the Dockerfile if a Dockerfile is specified

// devcontainer_manifest.rs:328
// /// - The image sourced in the docker-compose main service, if one is specified

// devcontainer_manifest.rs:329
// /// - The image sourced in the docker-compose main service dockerfile, if one is specified

// devcontainer_manifest.rs:330
// /// If no such image is available, return an error

// devcontainer_manifest.rs:641
// // --- Phase 3: Generate extended Dockerfile from the inflated manifests ---

// devcontainer_manifest.rs:768
// // If we're not adding a uid update layer, then we should add env vars to this layer instead

// devcontainer_manifest.rs:1046
// // Normalize upfront so every downstream consumer of

// devcontainer_manifest.rs:1047
// // `DockerComposeResources.files` (compose fragment reads, project-name

// devcontainer_manifest.rs:1048
// // derivation, `docker compose -f` invocations, …) sees resolved paths.

// devcontainer_manifest.rs:1049
// // `dockerComposeFile` entries are joined verbatim with

// devcontainer_manifest.rs:1050
// // `config_directory`, so raw entries can carry `..` components.

// devcontainer_manifest.rs:1470
// // let mut extra_service_port_declarations: Vec<(String, DockerComposeService)> = Vec::new();

// devcontainer_manifest.rs:1494
// // If the main service uses a different service's network bridge, append to that service's ports instead

// devcontainer_manifest.rs:1622
// // After a successful build, inspect the newly tagged image to get its metadata

// devcontainer_manifest.rs:1742
// // Without a usable BuildKit, force the classic builder: the build's

// devcontainer_manifest.rs:1743
// // `FROM $BASE_IMAGE` references the locally-built features image, which

// devcontainer_manifest.rs:1744
// // only resolves from the daemon's image store under the classic builder.

// devcontainer_manifest.rs:1853
// // This path runs only when BuildKit is unavailable, so force the classic

// devcontainer_manifest.rs:1854
// // builder: the feature content image is consumed by a later multi-stage

// devcontainer_manifest.rs:1855
// // `FROM`, which requires it to live in the daemon's image store.

// devcontainer_manifest.rs:1909
// // --load is short for --output=docker, loading the built image into the local docker images

// devcontainer_manifest.rs:1912
// // BuildKit build context: provides the features content directory as a named context

// devcontainer_manifest.rs:1913
// // that the Dockerfile.extended can COPY from via `--from=dev_containers_feature_content_source`

// devcontainer_manifest.rs:1922
// // Build args matching the CLI reference implementation's `getFeaturesBuildOptions`

// devcontainer_manifest.rs:1989
// // Use an empty folder as the build context to avoid pulling in unneeded files.

// devcontainer_manifest.rs:1990
// // The actual feature content is supplied via the BuildKit build context above.

// devcontainer_manifest.rs:2109
// // We explicitly use "/" here, instead of PathBuf::join

// devcontainer_manifest.rs:2110
// // because we want remote targets to use unix-style filepaths,

// devcontainer_manifest.rs:2111
// // even on a Windows host

// devcontainer_manifest.rs:2138
// // We explicitly use "/" here, instead of PathBuf::join

// devcontainer_manifest.rs:2139
// // because we want the remote target to use unix-style filepaths,

// devcontainer_manifest.rs:2140
// // even on a Windows host

// devcontainer_manifest.rs:2502
// /// Matches `@devcontainers/cli`'s `getProjectName` in

// devcontainer_manifest.rs:2503
// /// `src/spec-node/dockerCompose.ts`. See `derive_project_name` for the

// devcontainer_manifest.rs:2504
// /// full precedence. Using the devcontainer.json `name` field here

// devcontainer_manifest.rs:2505
// /// diverges from the reference CLI and creates duplicate compose

// devcontainer_manifest.rs:2506
// /// projects when the same folder is opened by both tools — see #54255.

// devcontainer_manifest.rs:2507
// ///

// devcontainer_manifest.rs:2508
// /// Async because the derivation reads both the workspace `.env` file

// devcontainer_manifest.rs:2509
// /// and the merged compose config — neither of which is available

// devcontainer_manifest.rs:2510
// /// synchronously.

// devcontainer_manifest.rs:2526
// // Mirrors the CLI's fragment re-parse (dockerCompose.ts 663-673):

// devcontainer_manifest.rs:2527
// // the whole readFile+yaml.load pair is wrapped in a single

// devcontainer_manifest.rs:2528
// // try/catch that swallows every failure. The comment there

// devcontainer_manifest.rs:2529
// // calls out `!reset` custom tags; the behavior is "on any

// devcontainer_manifest.rs:2530
// // failure, treat the fragment as not-declared and keep

// devcontainer_manifest.rs:2531
// // scanning." Propagating an I/O error here would diverge

// devcontainer_manifest.rs:2532
// // from that policy and fail the whole devcontainer flow for

// devcontainer_manifest.rs:2533
// // a fragment the CLI would have silently skipped.

// devcontainer_manifest.rs:2555
// // Mirrors the CLI: `getProjectName` only swallows `ENOENT`/

// devcontainer_manifest.rs:2556
// // `EISDIR` on the `.env` read. Any other error (permission

// devcontainer_manifest.rs:2557
// // denied, I/O failure, …) must surface so we don't silently

// devcontainer_manifest.rs:2558
// // fall back to a non-canonical project name and create a

// devcontainer_manifest.rs:2559
// // second compose project for the same repo.

// devcontainer_manifest.rs:2584
// // For docker-compose configs the build args live on the primary

// devcontainer_manifest.rs:2585
// // compose service rather than on dev_container.build.

// devcontainer_manifest.rs:2612
// // Replace from devcontainer args first, since they take precedence

// devcontainer_manifest.rs:2624
// // Insert the devcontainer overrides here if needed

// devcontainer_manifest.rs:2663
// /// Holds all the information needed to construct a `docker buildx build` command

// devcontainer_manifest.rs:2664
// /// that extends a base image with dev container features.

// devcontainer_manifest.rs:2665
// ///

// devcontainer_manifest.rs:2666
// /// This mirrors the `ImageBuildOptions` interface in the CLI reference implementation

// devcontainer_manifest.rs:2667
// /// (cli/src/spec-node/containerFeatures.ts).

// devcontainer_manifest.rs:2670
// /// Path to the generated Dockerfile.extended

// devcontainer_manifest.rs:2672
// /// Path to the features content directory (used as a BuildKit build context)

// devcontainer_manifest.rs:2674
// /// Path to an empty directory used as the Docker build context

// devcontainer_manifest.rs:2676
// /// The base image name (e.g. "mcr.microsoft.com/devcontainers/rust:2-1-bookworm")

// devcontainer_manifest.rs:2678
// /// The tag to apply to the built image (e.g. "vsc-myproject-features")

// devcontainer_manifest.rs:2763
// /// Replaces occurrences of `${KEY}` and `$KEY` in `line` with `value`.

// devcontainer_manifest.rs:2764
// /// Bare `$KEY` is only replaced when the character immediately after the key

// devcontainer_manifest.rs:2765
// /// is not a word character (`[A-Za-z0-9_]`), so `$RUBY_VERSION2` is not

// devcontainer_manifest.rs:2766
// /// partially consumed when expanding `$RUBY_VERSION`.

// devcontainer_manifest.rs:2801
// /// The compose service list for `build` and `up`. Per the devcontainer spec

// devcontainer_manifest.rs:2802
// /// `runServices` are *additional*, so the primary `service` is always prepended.

// devcontainer_manifest.rs:2803
// /// `None` (no `runServices`) lets compose operate every service.

// devcontainer_manifest.rs:2819
// /// Resolves a compose service's dockerfile path according to the Docker Compose spec:

// devcontainer_manifest.rs:2820
// /// `dockerfile` is relative to the build `context`, and `context` is relative to

// devcontainer_manifest.rs:2821
// /// the compose file's directory.

// devcontainer_manifest.rs:2846
// /// Destination folder inside the container where feature content is staged during build.

// devcontainer_manifest.rs:2847
// /// Mirrors the CLI's `FEATURES_CONTAINER_TEMP_DEST_FOLDER`.

// devcontainer_manifest.rs:2850
// /// Escapes regex special characters in a string.

// devcontainer_manifest.rs:2862
// /// Sanitize a string for use as a Docker Compose project name, matching

// devcontainer_manifest.rs:2863
// /// `@devcontainers/cli`'s `toProjectName` (modern Compose branch): lowercase

// devcontainer_manifest.rs:2864
// /// the input and strip any character outside `[-_a-z0-9]`.

// devcontainer_manifest.rs:2873
// /// Derive the Docker Compose project name, mirroring `getProjectName` in

// devcontainer_manifest.rs:2874
// /// `@devcontainers/cli`'s `src/spec-node/dockerCompose.ts`. Precedence:

// devcontainer_manifest.rs:2875
// ///

// devcontainer_manifest.rs:2876
// /// 1. `COMPOSE_PROJECT_NAME` from the local environment.

// devcontainer_manifest.rs:2877
// /// 2. `COMPOSE_PROJECT_NAME` from the workspace `.env` file.

// devcontainer_manifest.rs:2878
// /// 3. The top-level `name:` field of the merged compose config, but only

// devcontainer_manifest.rs:2879
// ///    when at least one compose fragment explicitly declared `name:`.

// devcontainer_manifest.rs:2880
// ///    Compose injects a default `name: devcontainer` into its merged

// devcontainer_manifest.rs:2881
// ///    output whenever no fragment declared one — that default must NOT be

// devcontainer_manifest.rs:2882
// ///    treated as a user-provided name, so rule 4 applies instead.

// devcontainer_manifest.rs:2883
// /// 4. Basename of the first compose file's directory, appending

// devcontainer_manifest.rs:2884
// ///    `_devcontainer` only when that directory is

// devcontainer_manifest.rs:2885
// ///    `<workspace_root>/.devcontainer`.

// devcontainer_manifest.rs:2886
// ///

// devcontainer_manifest.rs:2887
// /// The caller is responsible for computing `compose_name_explicitly_declared`

// devcontainer_manifest.rs:2888
// /// by scanning the original compose fragments for a top-level `name:` key

// devcontainer_manifest.rs:2889
// /// (the reference CLI does the same). This keeps the helper a pure function

// devcontainer_manifest.rs:2890
// /// of its inputs.

// devcontainer_manifest.rs:2891
// ///

// devcontainer_manifest.rs:2892
// /// All branches pass through `sanitize_compose_project_name` — the CLI's

// devcontainer_manifest.rs:2893
// /// final normalization step.

// devcontainer_manifest.rs:2924
// // Matches the CLI's `configDir/.devcontainer` branch: use the

// devcontainer_manifest.rs:2925
// // *workspace root's* basename with the `_devcontainer` suffix,

// devcontainer_manifest.rs:2926
// // NOT the `.devcontainer` dir's basename.

// devcontainer_manifest.rs:2938
// /// Classify an anyhow error from `Fs::load` as "file does not exist" vs a

// devcontainer_manifest.rs:2939
// /// real I/O failure. Used on the `.env` read in `project_name()`, where the

// devcontainer_manifest.rs:2940
// /// CLI's `getProjectName` catches only `ENOENT`/`EISDIR` and rethrows

// devcontainer_manifest.rs:2941
// /// everything else; any other error must propagate so callers can surface

// devcontainer_manifest.rs:2942
// /// the problem instead of silently falling back to a non-canonical project

// devcontainer_manifest.rs:2943
// /// name. (The fragment-rescan loop uses a different, broader swallow —

// devcontainer_manifest.rs:2944
// /// the CLI wraps its fragment read+parse in one try/catch that ignores

// devcontainer_manifest.rs:2945
// /// every failure.)

// devcontainer_manifest.rs:2955
// /// Extract `COMPOSE_PROJECT_NAME` from a `.env` file's contents. Matches

// devcontainer_manifest.rs:2956
// /// the subset of dotenv syntax that `@devcontainers/cli`'s regex parser

// devcontainer_manifest.rs:2957
// /// recognizes: a bare `COMPOSE_PROJECT_NAME=value` line (no `export` prefix,

// devcontainer_manifest.rs:2958
// /// no quoting, no line continuation). Comment lines are skipped.

// devcontainer_manifest.rs:2972
// /// Detect whether a compose-file fragment declares a top-level `name:` key.

// devcontainer_manifest.rs:2973
// /// Matches the reference CLI's approach: parse the fragment as YAML and check

// devcontainer_manifest.rs:2974
// /// for a `name` key on the root mapping. This handles all valid styles —

// devcontainer_manifest.rs:2975
// /// block mappings, quoted keys (`"name":`), flow-style root mappings, anchors,

// devcontainer_manifest.rs:2976
// /// etc. On parse failure we fall through (return `false`), matching the CLI's

// devcontainer_manifest.rs:2977
// /// own behavior when fragment parsing errors.

// devcontainer_manifest.rs:2988
// /// Extracts the short feature ID from a full feature reference string.

// devcontainer_manifest.rs:2989
// ///

// devcontainer_manifest.rs:2990
// /// Examples:

// devcontainer_manifest.rs:2991
// /// - `ghcr.io/devcontainers/features/aws-cli:1` → `aws-cli`

// devcontainer_manifest.rs:2992
// /// - `ghcr.io/user/repo/go` → `go`

// devcontainer_manifest.rs:2993
// /// - `ghcr.io/devcontainers/features/rust@sha256:abc` → `rust`

// devcontainer_manifest.rs:2994
// /// - `./myFeature` → `myFeature`

// devcontainer_manifest.rs:3016
// /// Generates a shell command that looks up a user's passwd entry.

// devcontainer_manifest.rs:3017
// ///

// devcontainer_manifest.rs:3018
// /// Mirrors the CLI's `getEntPasswdShellCommand` in `commonUtils.ts`.

// devcontainer_manifest.rs:3019
// /// Tries `getent passwd` first, then falls back to grepping `/etc/passwd`.

// devcontainer_manifest.rs:3030
// /// Determines feature installation order, respecting `overrideFeatureInstallOrder`.

// devcontainer_manifest.rs:3031
// ///

// devcontainer_manifest.rs:3032
// /// Features listed in the override come first (in the specified order), followed

// devcontainer_manifest.rs:3033
// /// by any remaining features sorted lexicographically by their full reference ID.

// devcontainer_manifest.rs:3059
// /// Generates the `devcontainer-features-install.sh` wrapper script for one feature.

// devcontainer_manifest.rs:3060
// ///

// devcontainer_manifest.rs:3061
// /// Mirrors the CLI's `getFeatureInstallWrapperScript` in

// devcontainer_manifest.rs:3062
// /// `containerFeaturesConfiguration.ts`.

// devcontainer_manifest.rs:3123
// /// Parses a `FROM` instruction into its image and optional stage alias,

// devcontainer_manifest.rs:3124
// /// skipping flags like `--platform=...`. Returns `None` for non-`FROM` lines.

// devcontainer_manifest.rs:3172
// // Appending ` AS {alias}` to a line ending in a `\` continuation would

// devcontainer_manifest.rs:3173
// // corrupt the instruction, so leave the Dockerfile unmodified.

// devcontainer_manifest.rs:3216
// // Follow alias chains (`FROM base AS development`) to a concrete image.

// devcontainer_manifest.rs:3217
// // Docker only resolves names to stages defined earlier in the file, so

// devcontainer_manifest.rs:3218
// // resolving strictly backwards is correct and cannot cycle.

// devcontainer_manifest.rs:3262
// // This should come from spec - see the docs
