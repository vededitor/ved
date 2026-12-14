# AI setting item ownership translation

All seven statuses, three sources, tooltip text, indicator choices, animations, builder operations, exact rendering order, layout/theme properties and all six component previews are translated. ASCII uppercase fallback avatars preserve the original behavior for non-ASCII first characters and empty labels.

Each builder consumes the prior item and transfers its element trees and `Arc` text owners into the next value. Rendering consumes the final item. Label strings use real shared owners; child element arrays own their children. There are no borrowed callback captures escaping a temporary builder.

`Element`, `Animation`, `Color`, and `Renderer` form the typed GPUI boundary. Rendering produces an ordered tree with exact style names and theme-relative color properties; an eventual native renderer must consume that tree. `MissingRenderer` returns an explicit unavailable error and never claims native drawing succeeded. Preview trees include all upstream example labels, icons, actions and error details.
