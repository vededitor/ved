# Global skill file boundaries

The rank 856 translation retains all twenty functions and thirty comments. It
reuses agentskills Skill, proto conversions, load errors and shared FsHandle.
Project and client handles retain native resources through Arc; requests and
returned load/create/trash tasks are consuming owners with cancellation cleanup.

The host starts a request before the public task is returned and supplies its
completion callback. Returned replies own all strings and result arrays. Load
errors preserve formatted context; create/trash operations unwrap only the first
RPC cause. Local global files use the local path style even for a collaboration
guest whose project uses a different remote style. Remote directory replies
capture the host path style when the request starts.

The untranslated sibling global_skill_paths implementation supplies LocalApi
canonicalization and file-operation callbacks. These are explicit placeholders:
canonicalization panics when unwired, and applying an operation returns an error.
The host must perform the original canonical/symlink checks and revalidate file
operations on the machine owning the filesystem. The V target preserves the
root/linked descendant guards and routes all four operation variants intact.

Native project-buffer text loading, metadata, directory enumeration, RPC and
executor integration remain host responsibilities. The behavior fixture checks
request timing and cancellation, local/remote path routing, unknown proto
variants, RPC error distinctions, directory filtering, remote joins and final
resource release. It does not claim to execute an attached remote server.
