// SPDX-License-Identifier: GPL-3.0-or-later
// Original documentation from crates/component/src/component.rs.
module componentpreview

// //! # Component
// //!
// //! This module provides the Component trait, which is used to define
// //! components for visual testing and debugging.
// //!
// //! Additionally, it includes layouts for rendering component examples
// //! and example groups, as well as the distributed slice mechanism for
// //! registering components.
// /// Private internals for macros.
// /// Implement this trait to define a UI component. This will allow you to
// /// derive `RegisterComponent` on it, in turn allowing you to preview the
// /// contents of the preview fn in `workspace: open component preview`.
// ///
// /// This can be useful for visual debugging and testing, documenting UI
// /// patterns, or simply showing all the variants of a component.
// ///
// /// Generally you will want to implement at least `scope` and `preview`
// /// from this trait, so you can preview the component, and it will show up
// /// in a section that makes sense.
// /// The component's unique identifier.
// ///
// /// Used to access previews, or state for more
// /// complex, stateful components.
// /// Returns the scope of the component.
// ///
// /// This scope is used to determine how components and
// /// their previews are displayed and organized.
// /// The ready status of this component.
// ///
// /// Use this to mark when components are:
// /// - `WorkInProgress`: Still being designed or are partially implemented.
// /// - `EngineeringReady`: Ready to be implemented.
// /// - `Deprecated`: No longer recommended for use.
// ///
// /// Defaults to [`Live`](ComponentStatus::Live).
// /// The name of the component.
// ///
// /// This name is used to identify the component
// /// and is usually derived from the component's type.
// /// Returns a name that the component should be sorted by.
// ///
// /// Implement this if the component should be sorted in an alternate order than its name.
// ///
// /// Example:
// ///
// /// For example, to group related components together when sorted:
// ///
// /// - Button      -> ButtonA
// /// - IconButton  -> ButtonBIcon
// /// - ToggleButton -> ButtonCToggle
// ///
// /// This naming scheme keeps these components together and allows them to /// be sorted in a logical order.
// /// An optional description of the component.
// ///
// /// This will be displayed in the component's preview. To show a
// /// component's doc comment as it's description, derive `Documented`.
// ///
// /// Example:
// ///
// /// ```
// /// use documented::Documented;
// ///
// /// /// This is a doc comment.
// /// #[derive(Documented)]
// /// struct MyComponent;
// ///
// /// impl MyComponent {
// ///     fn description() -> &'static str {
// ///         Self::DOCS
// ///     }
// /// }
// /// ```
// ///
// /// This will result in "This is a doc comment." being passed
// /// to the component's description.
// /// The component's preview.
// ///
// /// An element returned here will be shown in the component's preview.
// ///
// /// Useful component helpers:
// /// - [`component::single_example`]
// /// - [`component::component_group`]
// /// - [`component::component_group_with_title`]
// ///
// /// Note: Any arbitrary element can be returned here.
// ///
// /// This is useful for displaying related UI to the component you are
// /// trying to preview, such as a button that opens a modal or shows a
// /// tooltip on hover, or a grid of icons showcasing all the icons available.
// /// The ready status of this component.
// ///
// /// Use this to mark when components are:
// /// - `WorkInProgress`: Still being designed or are partially implemented.
// /// - `EngineeringReady`: Ready to be implemented.
// /// - `Deprecated`: No longer recommended for use.
// ///
// /// Defaults to [`Live`](ComponentStatus::Live).
