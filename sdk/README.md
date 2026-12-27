# SceneZOI Lua SDK

Copy [lua/SceneZOIAddon/](lua/SceneZOIAddon/) into your mod's `workspace/lua/B2/`.
Follow [Hello SceneZOI](../docs/first-gameplay-addon.md) for the complete
B2 binding, first request and installed test. The
[add-on authoring guide](../docs/addon-authoring.md) explains how to wire
the same callbacks into your own project.
The client uses the versioned native-message API and
includes its own JSON codec.

Use `client:request` for calls such as `get_version`, `find_scenes` and
`start_autonomous_scene`. Tick each client once with real elapsed seconds.
Refresh its native owner from the current callback for that same Zoi. If the
host changes, negotiate again and reconcile your subscriptions and integrations.
[API reference](../docs/addons.md) · [Live controls](../docs/addon-controls.md) · [Goal-driven example](../docs/addon-authoring.md#start-a-goal-driven-scene-through-the-sdk)

For per-Zoi body and attachment choices, use the same generic request method:

```lua
client:request(owner, "appearance.inspect", "get_appearance_variants", {})
-- After the inspect response, choose an available compatible variant.
client:request(owner, "appearance.select", "set_appearance", {
    session_id = session_id,
    appearance = {
        [participant_id] = {
            attachment_variants = {body_region = "designer.anatomy_medium"},
        },
    },
})
```

The creating client uses `set_appearance` to set a base appearance. Handle the
inspect reply before choosing an ID. The same `client:request` method also
supports [temporary attachment overrides in other sessions](../docs/appearance-variants.md#temporary-attachment-variants-from-integrations)
and [buttons and toggles in the exterior Scene Mode dock](../docs/addon-controls.md#scene-mode-panel-actions).

Call `get_version` to discover the capabilities you use. Register `panel`
for exterior controls and `attachments` for temporary variants. Pass
`replace_existing = true` to keep the chosen attachment dormant on scenes
with an empty base slot. Subscribe to `panel_action_clicked` for actions
that your add-on handles on the same client.

On hosts with `features.participant_policies` and `features.panel_policy_actions`,
register `panel` and `attachments` to bind controls to a policy provided by
your add-on. The host handles the toggle and publishes the committed state
in events. Barrier Protection shows the grouped button and dial, the per-pair
controls, and the policy that swaps a compatible male genital attachment.
Pregnancy shows how another add-on can read that state and act on it. Check
`features.panel_action_presentation` to use a pack-owned icon, an explicit
dial or an adaptive group layout. With `features.participant_policy_toggle_scopes`,
the policy declares how each of its ON and OFF choices follows the pair.
[Panel declaration and SDK example](../docs/addon-controls.md#supply-your-own-icon-dial-and-group-layout) ·
[Policy declaration](../docs/addons.md#participant-action-policies) ·
[Barrier Protection source tour](../examples/addon/README.md#scenezoi-barrier-protection) ·
[Pregnancy source tour](../examples/addon/README.md#scenezoi-pregnancy)

With `features.participant_auto_rules == 1`, register `participant_auto_rules`
or use your existing `attachments` registration. Call
`set_participant_auto_rule` and `remove_participant_auto_rule` through
`client:request` to [customize AUTO](../docs/addons.md#customize-auto) on a
policy that opts in. The SDK renews the registration through `client:tick`.
Recreate active rules after reconnecting.

The SDK uses the [SceneZOI license](../LICENSE).

[Add a conversation to a scene](../docs/session-speech.md) with the optional `session_speech` capability.
