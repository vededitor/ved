// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module agentserverstore

// agent_server_store.rs:L119:C001
// /// An [`AgentServerCommand`] together with the lease on the installation it runs from.

// agent_server_store.rs:L123:C002
// /// Must be held for as long as the agent launched with `command` is running.

// agent_server_store.rs:L128:C003
// /// For a command that doesn't run from an installation that Zed removes.

// agent_server_store.rs:L137:C004
// /// Keeps an installed agent version from being removed while an agent is running from it.

// agent_server_store.rs:L138:C005
// ///

// agent_server_store.rs:L139:C006
// /// The lease is a shared lock on a file next to the version's directory, so it is

// agent_server_store.rs:L140:C007
// /// honored by every Zed process and released by the operating system if Zed crashes.

// agent_server_store.rs:L241:C008
// // A remote client launches agents itself, so this store never learns when they exit

// agent_server_store.rs:L242:C009
// // and keeps the lease of every version it resolved for one.

// agent_server_store.rs:L261:C010
// // Unmaintained

// agent_server_store.rs:L262:C011
// // ("qqcode", ""),

// agent_server_store.rs:L279:C012
// // Take the old settings

// agent_server_store.rs:L281:C013
// // If they had both installed, just remove the extension settings, leave theirregistry settings alone

// agent_server_store.rs:L285:C014
// // Insert the old settings, or write new ones so it is "installed" via the registry

// agent_server_store.rs:L370:C015
// // If we don't have agents from the registry loaded yet, trigger a

// agent_server_store.rs:L371:C016
// // refresh, which will cause this function to be called again

// agent_server_store.rs:L392:C017
// // Drain the existing versioned agents, extracting reconnect state

// agent_server_store.rs:L393:C018
// // from any active connection so we can preserve it or trigger a

// agent_server_store.rs:L394:C019
// // reconnect when the version changes.

// agent_server_store.rs:L502:C020
// // For each rebuilt versioned agent, compare the version. If it

// agent_server_store.rs:L503:C021
// // changed, notify the active connection to reconnect. Otherwise,

// agent_server_store.rs:L504:C022
// // transfer the channel to the new entry so future updates can use it.

// agent_server_store.rs:L615:C023
// // Send the current list of external agents downstream, but only after a delay,

// agent_server_store.rs:L616:C024
// // to avoid having the message arrive before the downstream project's agent server store

// agent_server_store.rs:L617:C025
// // sets up its handlers.

// agent_server_store.rs:L968:C026
// /// The archive URL points directly at an executable, per the ACP registry

// agent_server_store.rs:L969:C027
// /// schema: "URL to download archive (.zip, .tar.gz, .tgz, .tar.bz2, .tbz2,

// agent_server_store.rs:L970:C028
// /// or raw binary)".

// agent_server_store.rs:L978:C029
// // Installer formats explicitly rejected by the registry schema.

// agent_server_store.rs:L985:C030
// // Archive formats we cannot extract; treating them as raw binaries

// agent_server_store.rs:L986:C031
// // would produce a broken install.

// agent_server_store.rs:L1076:C032
// /// The checksum that GitHub published for a release archive, if it published one.

// agent_server_store.rs:L1141:C033
// // The `v_` prefix here must stay in sync with `versioned_archive_cache_dir`,

// agent_server_store.rs:L1142:C034
// // so we only ever remove directories that we created ourselves.

// agent_server_store.rs:L1151:C035
// // A stale version is renamed with this prefix before it is deleted, so that a version

// agent_server_store.rs:L1152:C036
// // is never left half-deleted under a name that still looks installed.

// agent_server_store.rs:L1182:C037
// /// Serializes taking and removing the leases in `base_dir` until the returned lock is

// agent_server_store.rs:L1183:C038
// /// dropped, so that a lease file is never removed between being opened and locked.

// agent_server_store.rs:L1194:C039
// /// Versions installed before the current one.

// agent_server_store.rs:L1196:C040
// /// Lease files without a version. They are left by a failed installation, or by a

// agent_server_store.rs:L1197:C041
// /// Zed build that removes versions without taking leases.

// agent_server_store.rs:L1199:C042
// /// Versions that an interrupted cleanup retired but didn't finish deleting.

// agent_server_store.rs:L1209:C043
// // These go first so that a version retired again doesn't collide with them.

// agent_server_store.rs:L1228:C044
// // A version that can't be retired must not keep the others on disk.

// agent_server_store.rs:L1238:C045
// // Launching an agent waits for the lock on the leases, and deleting a version can

// agent_server_store.rs:L1239:C046
// // take a while, so the versions are deleted only after the lock is released.

// agent_server_store.rs:L1244:C047
// /// Moves `version_dir` aside unless an agent is still running from it, and returns where

// agent_server_store.rs:L1245:C048
// /// it was moved to. The installation leases must be locked.

// agent_server_store.rs:L1263:C049
// // A lease file that stays behind is removed as an orphan by a later cleanup.

// agent_server_store.rs:L1304:C050
// /// The installation leases must be locked.

// agent_server_store.rs:L1310:C051
// // The version is being installed.

// agent_server_store.rs:L1313:C052
// // The version may have been installed since the lease files were listed.

// agent_server_store.rs:L1377:C053
// // Only remove directories that predate the current version's directory.

// agent_server_store.rs:L1378:C054
// // This avoids racing with a concurrent extraction of a different version

// agent_server_store.rs:L1379:C055
// // that finished after we cached the current version's mtime.

// agent_server_store.rs:L1476:C056
// // Taken before looking for the installation, so that a cleanup in another

// agent_server_store.rs:L1477:C057
// // process can't remove it between this check and the agent starting.

// agent_server_store.rs:L1480:C058
// // Not every file system supports locking. The agent still works without

// agent_server_store.rs:L1481:C059
// // a lease, and cleanup never removes a version it can't lock.

// agent_server_store.rs:L1491:C060
// // Installing replaces the version directory. If another connection or

// agent_server_store.rs:L1492:C061
// // Zed process installed this version at the same time, it would remove

// agent_server_store.rs:L1493:C062
// // the directory that the first agent is already running from.

// agent_server_store.rs:L1648:C063
// // Every project and connection calls this, and concurrent `npm install`s in the same

// agent_server_store.rs:L1649:C064
// // directory can leave packages half-extracted (e.g. without a package.json).

// agent_server_store.rs:L1734:C065
// /// Returns the first top-level package directory in `node_modules` that has no package.json.

// agent_server_store.rs:L1735:C066
// ///

// agent_server_store.rs:L1736:C067
// /// Node resolves such a package to `index.js`, so the agent fails to start with

// agent_server_store.rs:L1737:C068
// /// `ERR_MODULE_NOT_FOUND`. `npm install` doesn't repair this on its own when it trusts its

// agent_server_store.rs:L1738:C069
// /// hidden lockfile (`node_modules/.package-lock.json`) over the package folders.

// agent_server_store.rs:L1771:C070
// // npm keeps metadata and in-progress extractions in dot-prefixed entries.

// agent_server_store.rs:L1782:C071
// /// People are using min-release-age more frequently. Which means a fresh registry will likely have

// agent_server_store.rs:L1783:C072
// /// new package versions than the user can install.

// agent_server_store.rs:L1784:C073
// /// We set the version to now be a ceiling and not an exact pin instead. This allows npm to resolve

// agent_server_store.rs:L1785:C074
// /// the latest version it can find that satisfies the constraint. npm seems to check regularly enough

// agent_server_store.rs:L1786:C075
// /// that new versions are available. This does have a few downsides:

// agent_server_store.rs:L1787:C076
// /// - The user might have an older cached version of the package that satisfies the constraint, until

// agent_server_store.rs:L1788:C077
// ///   npm checks for updates again.

// agent_server_store.rs:L1789:C078
// /// - The registry args/env may not be valid for the resolved version.

// agent_server_store.rs:L1790:C079
// ///

// agent_server_store.rs:L1791:C080
// /// This is a best-effort attempt to install a version that works without overriding the user's

// agent_server_store.rs:L1792:C081
// /// security settings, as the args don't change often. The registry will need to support this better

// agent_server_store.rs:L1793:C082
// /// at some point, but until then, this is a best-effort workaround that hopefully solves the issue

// agent_server_store.rs:L1794:C083
// /// for most users.

// agent_server_store.rs:L1795:C084
// ///

// agent_server_store.rs:L1796:C085
// /// We use npm's hyphen-range syntax (`0.0.0 - <version>`, equivalent to `<=<version>`) instead of

// agent_server_store.rs:L1797:C086
// /// the more compact `<=<version>` form because on Windows, `npm` is `npm.cmd` (a batch file run by

// agent_server_store.rs:L1798:C087
// /// cmd.exe), and the quotes our shell builder emits are PowerShell string-literal syntax that PS

// agent_server_store.rs:L1799:C088
// /// strips during parsing. PS only re-adds CRT-style transport quotes around native command args

// agent_server_store.rs:L1800:C089
// /// containing whitespace, so `package@<=0.25.3` reaches cmd.exe bare and the unquoted `<` is

// agent_server_store.rs:L1801:C090
// /// interpreted as input redirection. See zed-industries/zed#55921.

// agent_server_store.rs:L1884:C091
// /// The default mode to use for this agent.

// agent_server_store.rs:L1885:C092
// ///

// agent_server_store.rs:L1886:C093
// /// Note: Not only all agents support modes.

// agent_server_store.rs:L1887:C094
// ///

// agent_server_store.rs:L1888:C095
// /// Default: None

// agent_server_store.rs:L1890:C096
// /// Default values for session config options.

// agent_server_store.rs:L1891:C097
// ///

// agent_server_store.rs:L1892:C098
// /// This is a map from config option ID to the default value for that option.

// agent_server_store.rs:L1893:C099
// ///

// agent_server_store.rs:L1894:C100
// /// Default: {}

// agent_server_store.rs:L1896:C101
// /// Favorited values for session config options.

// agent_server_store.rs:L1897:C102
// ///

// agent_server_store.rs:L1898:C103
// /// This is a map from config option ID to a list of favorited value IDs.

// agent_server_store.rs:L1899:C104
// ///

// agent_server_store.rs:L1900:C105
// /// Default: {}

// agent_server_store.rs:L1904:C106
// /// Additional environment variables to pass to the agent.

// agent_server_store.rs:L1905:C107
// ///

// agent_server_store.rs:L1906:C108
// /// Default: {}

// agent_server_store.rs:L1908:C109
// /// The default mode to use for this agent.

// agent_server_store.rs:L1909:C110
// ///

// agent_server_store.rs:L1910:C111
// /// Note: Not only all agents support modes.

// agent_server_store.rs:L1911:C112
// ///

// agent_server_store.rs:L1912:C113
// /// Default: None

// agent_server_store.rs:L1914:C114
// /// Default values for session config options.

// agent_server_store.rs:L1915:C115
// ///

// agent_server_store.rs:L1916:C116
// /// This is a map from config option ID to the default value for that option.

// agent_server_store.rs:L1917:C117
// ///

// agent_server_store.rs:L1918:C118
// /// Default: {}

// agent_server_store.rs:L1920:C119
// /// Favorited values for session config options.

// agent_server_store.rs:L1921:C120
// ///

// agent_server_store.rs:L1922:C121
// /// This is a map from config option ID to a list of favorited value IDs.

// agent_server_store.rs:L1923:C122
// ///

// agent_server_store.rs:L1924:C123
// /// Default: {}
