# Icon component boundaries

The rank851 port retains all twenty-eight functions. Sources and host animations
use shared owners; builders and render operations consume their wrappers, and
explicit clones retain the original allocations. The missing icons crate
provides the catalog, asset paths, display names and enumeration. Icon identities
and scalar style values remain copyable.

Typed render commands preserve SVG versus raster behavior, transformations,
unnamed-group hover styling, indicators and preview layout. Animation duration
retains the exact seconds/nanoseconds pair; milliseconds are only an explicit
convenience constructor. The host supplies theme values, density metrics,
native rendering and asset loading. Preload immediately releases its waiter,
while the host cache owns the actual image fetch, as in Rust.

The current unmodified compiler prematurely cleans up direct partial moves from
the animated wrapper. The port retains the two shared resources and destroys
the consumed wrapper before returning or invoking its mapping callback. Tests
check allocation identity, strong/weak lifetimes and exact native release counts.
These commands still require attachment to GPUI's native render/asset services.
