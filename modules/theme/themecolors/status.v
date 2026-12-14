// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/theme/src/styles/status.rs at 1ee5d079.
// The existing StatusColors and refinement adapter are reused.
module themecolors

import modules.theme.defaultcolors

pub struct DiagnosticColors {
pub:
    error Hsla
    warning Hsla
    info Hsla
}

fn status_color(color defaultcolors.Hsla) Hsla {
    return Hsla{h: color.h, s: color.s, l: color.l, a: color.a}
}

pub fn status_dark() StatusColors {
    return StatusColors{
        conflict: status_color(defaultcolors.red().dark().step_9())
        conflict_background: status_color(defaultcolors.red().dark().step_9())
        conflict_border: status_color(defaultcolors.red().dark().step_9())
        created: status_color(defaultcolors.grass().dark().step_9())
        created_background: status_color(defaultcolors.grass().dark().step_9().opacity(0.25))
        created_border: status_color(defaultcolors.grass().dark().step_9())
        deleted: status_color(defaultcolors.red().dark().step_9())
        deleted_background: status_color(defaultcolors.red().dark().step_9().opacity(0.25))
        deleted_border: status_color(defaultcolors.red().dark().step_9())
        error: status_color(defaultcolors.red().dark().step_9())
        error_background: status_color(defaultcolors.red().dark().step_9())
        error_border: status_color(defaultcolors.red().dark().step_9())
        hidden: status_color(defaultcolors.neutral().dark().step_9())
        hidden_background: status_color(defaultcolors.neutral().dark().step_9())
        hidden_border: status_color(defaultcolors.neutral().dark().step_9())
        hint: status_color(defaultcolors.blue().dark().step_9())
        hint_background: status_color(defaultcolors.blue().dark().step_9())
        hint_border: status_color(defaultcolors.blue().dark().step_9())
        ignored: status_color(defaultcolors.neutral().dark().step_9())
        ignored_background: status_color(defaultcolors.neutral().dark().step_9())
        ignored_border: status_color(defaultcolors.neutral().dark().step_9())
        info: status_color(defaultcolors.blue().dark().step_9())
        info_background: status_color(defaultcolors.blue().dark().step_9())
        info_border: status_color(defaultcolors.blue().dark().step_9())
        modified: status_color(defaultcolors.yellow().dark().step_9())
        modified_background: status_color(defaultcolors.yellow().dark().step_9().opacity(0.25))
        modified_border: status_color(defaultcolors.yellow().dark().step_9())
        predictive: status_color(defaultcolors.neutral().dark_alpha().step_9())
        predictive_background: status_color(defaultcolors.neutral().dark_alpha().step_9())
        predictive_border: status_color(defaultcolors.neutral().dark_alpha().step_9())
        renamed: status_color(defaultcolors.blue().dark().step_9())
        renamed_background: status_color(defaultcolors.blue().dark().step_9())
        renamed_border: status_color(defaultcolors.blue().dark().step_9())
        success: status_color(defaultcolors.grass().dark().step_9())
        success_background: status_color(defaultcolors.grass().dark().step_9())
        success_border: status_color(defaultcolors.grass().dark().step_9())
        unreachable: status_color(defaultcolors.neutral().dark().step_10())
        unreachable_background: status_color(defaultcolors.neutral().dark().step_10())
        unreachable_border: status_color(defaultcolors.neutral().dark().step_10())
        warning: status_color(defaultcolors.yellow().dark().step_9())
        warning_background: status_color(defaultcolors.yellow().dark().step_9())
        warning_border: status_color(defaultcolors.yellow().dark().step_9())
    }
}

pub fn status_light() StatusColors {
    return StatusColors{
        conflict: status_color(defaultcolors.red().light().step_9())
        conflict_background: status_color(defaultcolors.red().light().step_9())
        conflict_border: status_color(defaultcolors.red().light().step_9())
        created: status_color(defaultcolors.grass().light().step_9())
        created_background: status_color(defaultcolors.grass().light().step_9())
        created_border: status_color(defaultcolors.grass().light().step_9())
        deleted: status_color(defaultcolors.red().light().step_9())
        deleted_background: status_color(defaultcolors.red().light().step_9())
        deleted_border: status_color(defaultcolors.red().light().step_9())
        error: status_color(defaultcolors.red().light().step_9())
        error_background: status_color(defaultcolors.red().light().step_9())
        error_border: status_color(defaultcolors.red().light().step_9())
        hidden: status_color(defaultcolors.neutral().light().step_9())
        hidden_background: status_color(defaultcolors.neutral().light().step_9())
        hidden_border: status_color(defaultcolors.neutral().light().step_9())
        hint: status_color(defaultcolors.blue().light().step_9())
        hint_background: status_color(defaultcolors.blue().light().step_9())
        hint_border: status_color(defaultcolors.blue().light().step_9())
        ignored: status_color(defaultcolors.neutral().light().step_9())
        ignored_background: status_color(defaultcolors.neutral().light().step_9())
        ignored_border: status_color(defaultcolors.neutral().light().step_9())
        info: status_color(defaultcolors.blue().light().step_9())
        info_background: status_color(defaultcolors.blue().light().step_9())
        info_border: status_color(defaultcolors.blue().light().step_9())
        modified: status_color(defaultcolors.yellow().light().step_9())
        modified_background: status_color(defaultcolors.yellow().light().step_9())
        modified_border: status_color(defaultcolors.yellow().light().step_9())
        predictive: status_color(defaultcolors.neutral().light_alpha().step_9())
        predictive_background: status_color(defaultcolors.neutral().light_alpha().step_9())
        predictive_border: status_color(defaultcolors.neutral().light_alpha().step_9())
        renamed: status_color(defaultcolors.blue().light().step_9())
        renamed_background: status_color(defaultcolors.blue().light().step_9())
        renamed_border: status_color(defaultcolors.blue().light().step_9())
        success: status_color(defaultcolors.grass().light().step_9())
        success_background: status_color(defaultcolors.grass().light().step_9())
        success_border: status_color(defaultcolors.grass().light().step_9())
        unreachable: status_color(defaultcolors.neutral().light().step_10())
        unreachable_background: status_color(defaultcolors.neutral().light().step_10())
        unreachable_border: status_color(defaultcolors.neutral().light().step_10())
        warning: status_color(defaultcolors.yellow().light().step_9())
        warning_background: status_color(defaultcolors.yellow().light().step_9())
        warning_border: status_color(defaultcolors.yellow().light().step_9())
    }
}

pub fn (colors &StatusColors) diagnostic() DiagnosticColors {
    return DiagnosticColors{error: colors.error, warning: colors.warning, info: colors.info}
}
