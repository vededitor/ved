# Mermaid core adapters (rank 976)

The complete production theme, alpha-preserving CSS conversion and two-stage render_to_svg pipeline are translated. MermaidTheme owns its font and accent array; render_to_svg borrows both source and theme and returns owned SVG. Hsla and AccentColor are copyable scalar values. The native color representation is independent of Rust UI.

Ui2SvgRenderer supplies three explicit sibling callbacks: render_mermaid (the merman raster-safe renderer plus UI2 font measurement), postprocess (editor theme/accent SVG processing), and the re-exported text_color_for_background. Missing render/postprocess return errors; missing contrast color panics when explicitly called. No successful SVG is fabricated. The selected-file pipeline propagates errors without running later stages.

Default for MermaidTheme is guarded by test/test-support in the Rust source and is excluded from the production translation. Original production-section comments are preserved in source_comments.v. Behavior tests cover opaque/translucent colors, f32 rounding, two-stage order and error short circuiting; imported ownership fixtures cover independent clone and use-after-move rejection.
