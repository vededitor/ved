# AI onboarding ownership translation

All source-local production functions, including the nested preview helper, are translated. Status conversion preserves signing-in precedence. Rendering covers signed-out, signing-in, young account, Free, Trial, Pro, Business, VIP and Student states; stamps, text, layout, buttons and telemetry retain their source values.

Callbacks use actual shared `sync.arc.Arc` owners. Rendered action trees retain callbacks independently of the consumed builder. The sign-in callback retains the original client and transfers another Arc owner to `Host.spawn_sign_in`, whose contract is the source asynchronous optional-connect operation with detached error logging. `NativeCallback` has concrete Drop cleanup for native registrations.

`Element` is a complete owned rendering tree. Native GPUI rendering and sibling plan definition/young-account/card content are typed host boundaries: the renderer resolves `plan_definitions`, `young_account_banner`, and `agent_panel_onboarding_card` nodes. `MissingRenderer` and `MissingHost` report unavailable services instead of pretending integration. URL selection is typed so the connected host supplies its configured Zed endpoints.
