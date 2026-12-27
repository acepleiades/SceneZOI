# Add-on controls and outcomes

These controls extend the version-1 native-message contract. Negotiate `get_version.features`: `explicit_bindings`, `preflight`,
`furniture_discovery`, `exact_furniture_search`, `furniture_pairs`, `session_results`, `integration_leases`, `live_controls`,
`presentation_overrides`, `facial_poses`, `head_attachments`, `appearance_variants`,
`attachment_variant_overrides`, `panel_actions`, `panel_action_layouts`,
`panel_policy_actions`, `participant_policies`, `participant_auto_rules`, `addon_data`, and `events: 2`.
For background starts and automatic navigation, see the
[session and plan API](addons.md#concurrent-and-background-sessions).

For bodies and skeletal attachments selected per Zoi, see
[appearance variants](appearance-variants.md). These temporary choices remain
independent of clothing edits and the permanent body stored in the save.

## Starting and finding

`find_scenes`, `choose_random_scene` and all start operations accept optional
`bindings: {"giving": "20522", "receiving": "20526"}`. Bindings pin declared
roles to selected participants, independently of control status and body type.
Partial bindings are permitted; remaining roles use the same compatibility solver.
The selected participants must still form a complete distinct eligible roster.
Unknown roles cannot match a scene; an incompatible or duplicate assignment does
not silently get swapped. Search results return the actual complete assignment.

`validate_start` accepts the corresponding start arguments, optionally
`start_mode: "start_scene" | "start_random_scene" | "start_at_hub" | "start_autonomous_scene"`.
The default
is direct when `scene_id` is present, otherwise a hub. It returns `valid`, the
matched scene, bindings, and `anchor_participant_id`, or a stable failure `code` and diagnostic `message`.
It checks current eligibility, control, recovery/busy gates, restrictions and
furniture availability. For an [optional group condition](addons.md#keep-a-shared-gameplay-group),
preflight validates the format and startup checks actual membership.
Preflight does not reserve participants or furniture, load animation assets
or create a session. Startup rechecks eligibility and may still fail.
With the `preflight_start_distance` feature, pass `check_start_distance: false`
to defer the background distance check while the participants walk to the venue.
Roster, role, route, and furniture checks still apply. Run the default validation
after arrival. Actual starts always check distance.

`find_furniture` takes `origin_id`, optional `radius_m` (default 25, maximum 1000),
`scene_id`, `include_unavailable`, `participants` and `furniture_id`. If
`get_version` reports `exact_furniture_search: 1` and the player already chose
an object, pass its entity ID as a string in `furniture_id`. SceneZOI applies
the same radius, scene and availability checks. An unloaded or out-of-range
object produces an empty result. Omit the ID to search nearby furniture or
when using a host that lacks the feature.

Results contain `furniture_id`, `distance_m`, `profile`, `available` and
`status` (`available`, `occupied`, `unknown`). A [shower booth](furniture.md#shower-booths)
has `profile.kind == "shower.booth"` and a single reservation for the
whole object. Pass its `furniture_id` without a seat pair.

Sofas return
one row per adjacent sitting pair, including `furniture_pair_id` and `sitting_spots`.
Pass both furniture IDs to the start call to retain that pair. Pass the intended
`participants` to discovery when they may already occupy the selected seats;
SceneZOI can prepare their seats without interrupting other Zois. It searches
loaded objects supported by enabled furniture declarations, using the existing
three-second occupancy cache. Unknown/stale status is never called available.
It does not reserve objects; occupancy and transform checks still run on entry.

`get_navigation {session_id}` returns current authored edges that pass lifetime
restrictions, fixed role assignment and furniture compatibility, plus `locked`.
Edges can include the optional authored `priority`. The in-game panel applies
[its display order](authoring.md#order-the-navigation-buttons) to the buttons.
Use this operation to get the host's eligible choices. The backend still validates every
actual route. Navigation and `stop_session` remain exclusive to the creator/client;
the player's controls always remain available.

## Observation and outcomes

`subscribe` now returns `event_cursor` and a consistent current `session` snapshot
or JSON null. `get_session` also returns the cursor. Notifications include a host
cursor and per-session `event_index`; snapshots include that index. Notifications
already represented by a subscription snapshot must not be processed twice.
The SDK handles this comparison and duplicate events. No durable replay is promised.

`get_session_result {session_id}` returns `result` or null for the last **32** ended
sessions in this host instance. Snapshots/results include `result_facts`:

- `stop_reason` records the initiating reason. `stop_origin` records framework or
  add-on identity/reason. `cleanup_code` separately records the final barrier result,
  including `restore_error`/`restore_timeout` when applicable.
  `cleanup_complete` describes the participant/furniture/owned-engine barrier;
  independent global autosave/overhead restoration may still retry while idle.
  If inZOI unloads a participant or the furniture during playback, SceneZOI
  closes the session quietly. Look for `participant_unloaded` or
  `furniture_changed`, respectively. Moving furniture can also produce
  `furniture_changed`, so check the [unload diagnostics](../tests/session-unload.lua)
  before treating it as a normal unload.
  `participant_unloaded` with `cleanup_complete=false` can mean that SceneZOI
  queued restoration of the unloaded Zoi or their furniture for when they return.
- `playing_seconds` is host real time actually playing while game time advances;
  `playing_game_seconds` scales that time by the native game multiplier.
  Preparation, pause and cleanup count toward neither. `animation_seconds` is
  the independent animation clock and can be affected by speed modifiers.
- `visited_scenes` retains the latest 128 visits with their durations, including
  entered zero-duration visits. `played_scenes` retains the first 64 distinct
  scenes actually sampled and up to 16 directed actions per scene. Descriptive
  action summaries omit arbitrary extension blobs. `history_truncated` signals
  either limit. `peak_content_rating` spans actual playback, including content
  visited before returning to a GENERAL hub.
- `task_state` contains every task for every participant, including hidden/zero
  values, definition maximum, percentage, completion count and live controls.

Ended results are copied facts, not gameplay success or consent decisions.
Integrations decide rewards, consequences and once-only persistence themselves.
Teardown/process exit can prevent a final event/result. Host restart clears this
bounded store; it is not a save database.

The SDK calls optional `instance_changed(previous, current)` on a detected host
change, clears stale cursors/lease state and retires uncertain pending requests
with `host_changed`. Requests sent after negotiation carry `expected_instance_id`;
a different host rejects them before applying a mutation. Re-negotiate, subscribe
and explicitly register again. Do not blindly retry an uncertain gameplay reward.

## Cooperation between independent add-ons

Before writing modifiers, call `register_integration {capabilities:[...]}`.
Recognized capabilities are `interrupt`, `speed`, `tasks`, `presentation`,
`outfits`, `attachments`, `panel` and `participant_auto_rules`. Use
[`participant_auto_rules`](addons.md#customize-auto) to contribute automatic
settings to policies that opt in. This capability grants only
`set_participant_auto_rule` and `remove_participant_auto_rule`. An existing
`attachments` registration also permits both operations. Reading or
subscribing grants no capabilities.

Registration binds the add-on, client and entity. It expires after **12
seconds of real time** without renewal. Use `renew_integration {}` to refresh
it. The supplied SDK renews every two real seconds.
Tick the SDK with real elapsed time even while gameplay is paused. If a long
load causes renewal to return `integration_not_registered`, register again and
re-establish the controls you still need from the current session snapshot.

`release_integration {}` unregisters and releases that caller's modifiers/effects.
Re-registering replaces its capabilities and releases its previous effects.
`release_overrides {session_id}` releases effects and modifiers for that
session while retaining registration. This includes AUTO rules with that
`session_id`. Rules that cover multiple sessions stay active. Lease expiry
clears all of the integration’s rules and effects, including after unload.
The host supports up to 64 registrations in total and 32 attachments per
session. These controls coordinate trusted executable mods. They provide
no anti-cheat protection, security boundary or per-command prompt.

`request_stop {session_id, reason, display_reason?}` needs `interrupt` (or creator
identity). Use it to end a session after a gameplay event, such as a spectator
walking in. Supply a stable ID in `reason`, for example `witness_sighting`. The
creator can also end its own session with `stop_session {session_id, display_reason?}`.

If `get_version` reports `features.stop_session_display_reason`, either operation
can supply a short explanation for the player in `display_reason`. Use one line
of localized plain UTF-8 text (up to 512 bytes). Include the final punctuation.
For example, send “Jaewoo and Minah decided to stop after someone walked in on
them.” SceneZOI adds the localized “Session ended” prefix. Calls that omit the
text show a generic add-on ending message.

After successful cleanup, the open panel shows the message and closes ten real
seconds after it appears. SceneZOI shows it when the player controls a participant
both when the add-on stops the session and when cleanup finishes. Endings that
happen in the background stay silent when the player switches back to a participant.
The player can dismiss the message sooner.
A cleanup failure shows the technical notice until the player dismisses it.
The message is for display only. The caller and machine reason remain available
in `stop_origin` with ordinary ending and ended events.

Successful integration control/release operations emit `addon_control_changed`
while a session remains active, with copied
`integration {addon_id,client_id,operation}`. Setting or removing an AUTO
rule can affect multiple sessions. Listen for `appearance_changed` on each
affected session instead. Interruption outcomes use the ordinary
ending/ended events. Speed changes retain
their ordinary speed event; task completions come exclusively from the task engine.

## Live controls

All operations below require the current `session_id`. Participant IDs are decimal
strings, not role names. Modifying progress/speed/outfits/attachments requires
playing readiness; reads may inspect preparation/cleanup.

| Operation | Additional arguments and behavior |
| --- | --- |
| `set_speed` | `speed_index` 1–4 selects 0.5, 1, 1.5, 2. Explicit last command wins with player controls. Requires `speed`. |
| `set_speed_multiplier` | `multiplier` 0.1–2. Per-caller temporary factor for ordinary playback. Combined factors clamp to 0.1–2 and apply again after a completion motion response. The player's selector keeps its preset. Requires `speed`. |
| `get_task_state` | Copied `definitions` used by the current scene and participant rows, including `base_rate`, combined `rate_multiplier`, `player_rate_multiplier`, `addon_rate_multiplier`, `effective_rate` and completion hold. The player factor applies only to positive base rates; see [settings](settings.md#task-progress). `get_definitions` lists task IDs across packs. Use `get_task_state` to inspect the active definition when packs disagree. [Task provider order](scene-tasks.md#choose-which-definition-a-scene-uses). |
| `set_task_progress` | `participant_id`, `task_id`, `value` within 0–maximum. Requires `tasks`. |
| `modify_task_progress` | `participant_id`, `task_id`, `amount` within ±maximum; resulting progress clamps to 0–maximum. Requires `tasks`. |
| `set_task_controls` | `participant_id`, `task_id`, optional `rate_multiplier` 0–10 and/or `completion_hold` boolean. Per-caller factors combine and clamp to 0–10, before the player's separate 0.1–5 positive-progress factor. Zero freezes accumulation/decay. Any active hold blocks completion. These controls follow the participant and task ID across scene changes. Requires `tasks`. |

Setting progress to the maximum schedules ordinary engine completion on the next
positive playing tick. It never manufactures an event, response, animation or route.
While held, progress stays at the maximum with no completion/reset; release permits
one ordinary completion. Paused/preparing/transition/cleanup ticks cannot complete.
Releasing one integration cannot clear another's hold or mute. Task values persist
through node changes within the same session; they are not stored as preferences.

## Temporary presentation

| Operation | Additional arguments and behavior |
| --- | --- |
| `set_voice_mute` | `participant_id`, `muted` boolean. Any caller's mute suppresses that participant's framework voice and queued completion voice responses. It does not mute other audio engines or another mod's audio. Requires `presentation`. |
| `get_expression_sets` | Available set/context data. No requirement that an optional content pack is installed. |
| `get_facial_poses` | Installed inert facial-pose definitions, with body-specific bone targets. |
| `set_expression_override` | `participant_id`; an `expression_set`/`context` pair, a `facial_pose` ID, or both. Sets/poses must exist and match appearance body; contexts must exist in the set. Omitted instruction fields are not inherited from the scene. Most recent active override for that participant wins. Uses the existing owned facial engine, leaving saved preferences unchanged. Requires `presentation`. |
| `clear_expression_override` | `participant_id`; releases only this caller's expression override. |
| `get_outfit_state` | Participant item IDs, enabled state and readiness phase from the existing outfit engine. |
| `set_outfit_item` | `participant_id`, `item_id`, `enabled` boolean. Queues the existing acknowledged appearance/readiness path. Latest per-item override wins; releasing it exposes the next override or the captured session baseline. A player clothing edit supersedes add-on overrides for that item. Requires `outfits`. |
| `add_attachment` | `participant_id`, caller-local `effect_id`, `attachment {mesh,component?,socket,reference_bone,animation?}`. Existing owned skeletal-attachment engine; no arbitrary body/material/physics patch. `component` selects `body` (default) or `head`. Animated assets must match node duration; incompatible navigation retires them with a diagnostic. Requires `attachments`. |
| `remove_attachment` | `effect_id`; retires only that caller's component, with retryable cleanup. |
| `set_attachment_variant_override`, `clear_attachment_variant_override` | Apply or release one [registered attachment variant selection](appearance-variants.md#temporary-attachment-variants-from-integrations) under the caller's lease. Requires `attachments`. |
| `get_overrides` | Caller-owned modifiers, attachment phases (`pending`, `active`, `releasing`) and retained errors. Accepted creation is not proof of native readiness. |

Clothing acknowledgements use an internal native counter independent of UI command
IDs. Waiting for `playing`/outfit readback is required. Exit uses the original
session outfit snapshot, including failure/save recovery; temporary controls never
save personality, voice or outfit preferences. Attachments warm up hidden, and
failed cleanup retains ownership/retries independently after a bounded Exit timeout.

Optional effect assets can fail later in native loading/playback. Inspect
`get_overrides.errors`, participant `expression_error`/`facial_pose_error`/`voice_error`, ordinary events
and end cleanup code. An accepted effect command is not visual acceptance.

## Scene Mode panel actions

If `get_version` reports `features.panel_actions`, register an integration
with `panel` and subscribe to `panel_action_clicked`. Choose `scope = "all"`
when your control applies to manual sessions or sessions from other add-ons.
For an active session, use `set_panel_action` to add or update a button in the
dock attached to Scene Mode.

```lua
request(owner, "set_panel_action", {
    session_id = session_id,
    action_id = "my_addon.protection",
    label = "Use protection",
    content_rating = "EXPLICIT",
    pressed = protection_enabled,
    enabled = true,
})
```

Pass a localized, one-line, plain-text `label` of up to 120 UTF-8 bytes.
SceneZOI allows up to eight registered actions in the default dock per session.
Omit `pressed` for a regular button. Supply a boolean for a toggle. `enabled` defaults to `true`, and
omitting `content_rating` makes the control eligible at any rating. A supplied
rating must match the active node's declared `GENERAL`, `SUGGESTIVE`, or
`EXPLICIT` rating. Scene Mode places the actions in a separate dock outside
the right edge of its layout, beyond any open task meters, customization or
scene settings. Its scrolling is independent of navigation. The dock moves
and hides with Scene Mode and follows the currently focused session. Actions
appear during ordinary playback and stay registered as the session navigates.
Pausing, collapsing the panel or opening a blocking game menu prevents activation.

If `get_version` reports `features.panel_action_layouts`, use `dock = "bottom"`
to align actions with the bottom right of the full layout. The original
top-right dock remains available. The bottom dock can hold up to 128 actions
per session and scrolls independently. These actions stay visible and disabled
during scene preparation. To put several controls under the same
Zoi name, give them the same `group_id` and plain-text `group_label`. SceneZOI
hides the group label when there is only one group. Use two distinct
`action_id` values inside each group.

With a boolean `pressed`, pass `show_state = true` to show **ON** or **OFF**.
The active button is pink and the inactive button is gray. A bottom action
can use its own icon and an adaptive group layout. Its `label` supplies
the tooltip and accessible name.
[Custom icons and layouts](#supply-your-own-icon-dial-and-group-layout)

For an add-on-managed action, the registered client receives its clicks. Match the event's
`session_id` and `panel_action.action_id`, apply your gameplay rule, then send
the new `pressed` value with `set_panel_action`. The add-on owns the checked
state. Call `clear_panel_action {session_id, action_id}` to remove the control
early. Session end and integration release or expiry remove it automatically.

With `features.panel_policy_actions`, a client with `panel` and `attachments`
can bind a bottom-dock control to a participant policy owned by its add-on.
Pass `policy_control = {policy_id, participant_id, toggle}` with the other
`set_panel_action` arguments. Supply a boolean `pressed` when using
`show_state = true`. SceneZOI displays the checked state from the bound policy.
Use `toggle = "enabled"` to flip the current value and pin it in manual mode.
With `toggle = "auto"`, turning Auto off pins the current value, and turning
it back on recomputes the value from the current scene and any applicable
[AUTO rules](addons.md#customize-auto).

SceneZOI handles the bound click and publishes the committed policy state.
The button can show immediate feedback while it waits for confirmation and
blocks another click until the result settles. Subscribe to policy snapshots
for gameplay decisions. The `panel_action_clicked` callback applies to
add-on-managed actions.
[Participant action policies](addons.md#participant-action-policies)

**SceneZOI Barrier Protection** gives each wearer a button and an AUTO dial
with a shared group ID. It registers them when the policy's `visible` field
becomes true. It passes `content_rating = "EXPLICIT"` for each
control, so the dock shows them only during explicit scenes. The policy can
retain pair choices while the controls are hidden.
[Barrier Protection button code](https://github.com/acepleiades/SceneZOI-Barrier-Protection/blob/v1.3.0/workspace/lua/B2/Components/SceneZOIBarrierProtection.lua#L21-L43)

### Supply your own icon, dial and group layout

Check for `features.panel_action_presentation == 1`. Register a `panel_icon`
in the pack manifest's `data_files`, for example
`{"kind":"panel_icon","file":"icons/star.json"}`. Give the icon an ID in the
pack's namespace and a single SVG path on a **48 × 36** canvas.

```json
{
  "schema_version": 1,
  "id": "dance_badge.star",
  "path": "M24 0L30 12H46L33 21L38 36L24 26L10 36L15 21L2 12H18Z"
}
```

SceneZOI fills the path in white with the even-odd fill rule. Use up to
1,024 ASCII characters of path commands and coordinates, starting with
`M` or `m`. An optional `rotation` in degrees (−180 to 180) turns the
art around the center. Package the JSON alongside the add-on's other
declarations. When porting a 1.9.1 control, replace the old `condom` shorthand
with your own icon ID and request each control's style and group layout.

The following fragment uses the existing `set_panel_action` operation.

```lua
request(owner, "set_panel_action", {
    session_id = session_id, action_id = "badge." .. participant_id,
    label = "Dance badge", dock = "bottom", pressed = enabled, show_state = true,
    icon = "dance_badge.star", control_style = "icon_toggle",
    group_id = "dancer." .. participant_id, group_label = name, group_layout = "adaptive",
})
```

Give the companion control another action ID,
the same group, `control_style = "dial"`, a localized label and a boolean
`pressed`. Omit its icon. A policy-bound control also supplies the existing
`policy_control` fields. A lone adaptive group uses no surrounding panel.
Multiple adaptive groups get a fixed-width scrolling panel that follows
Scene Mode's height. Omitting `group_layout` uses the ordinary dock.

## Session conversations

Queue ordered native bubbles with priority and optional task holds. The creator can submit speech directly. Observers register `presentation`. [Conversation guide and API](session-speech.md)

## Inert metadata and SDK helpers

Optional `addon_data` is supported on scenes, action records, tag definitions and
action definitions. Optional `participant_addon_data` maps declared roles to the
same namespace object. Example:

```json
{
  "addon_data": {"author.speech": {"mood": "warm", "weight": 0.5}},
  "participant_addon_data": {"receiving": {"author.effects": {"contact": "waist"}}}
}
```

Each namespace includes an author/add-on separator (`author.addon`) and contains
an object of inert JSON values. Each `addon_data` record is limited to 8 KiB,
eight nested levels and 1024 values. Unknown namespaces pass through uninterpreted;
there is no code evaluation, asset loading, automatic position inference or effect
execution. Existing authors can add annotations to their records; this version
does not add a separate third-party annotation-patch system.

SDK helpers consume copied public data:
`Client.roles(snapshot)` maps each role to a Zoi ID. `Client.actions(snapshot,id?)`
resolves actor, target and performer IDs. `Client.partners(snapshot,id,type?)` returns
all distinct applicable partners. `Client.task(snapshot,id,task_id)` returns the
normalized row; `Client.navigation(get_navigation_result)` respects host locking;
`Client.data(record,namespace)` reads extension data. Callers use canonical action
types from definitions/query results. No helper assumes a universal partner, gender
or an excitement task named by the framework.

Additional error codes include `capability_not_granted`, `integration_not_registered`,
`invalid_capability`, `integration_limit`, `attachment_limit`, `participant_not_found`,
`task_not_found`, `outfit_item_not_found`, `effect_already_exists`,
`expression_set_not_found`, `expression_context_not_found`, `incompatible_expression_set`,
`restore_pending`, `host_changed`. Branch on codes; messages remain diagnostic.

## Add-ons these contracts enable

Use these patterns to decide which operation your add-on needs.

| Add-on family | Framework integration |
| --- | --- |
| Romance, comfort, kissing, morning encounters | Find GENERAL actions/posture, bind the intended giver/receiver, find furniture, preflight and start, retain affectionate-only navigation limits. |
| Crime, relationship, religion, survival, trainers/merchants, experience | Subscribe or resync; inspect participants/context/actions and factual outcome; own persistence, witnesses, dialogue, payment, rewards and cooldowns in the add-on. Request ordinary interruption when its rules require it. |
| Endurance, fatigue, arousal, edging | Register generic task definitions; read normalized state, adjust progress/rates, hold/release completion per participant without fabricating completion events. |
| Expressions, tongues, undressing | Temporary facial contexts, independently owned compatible skeletal props and acknowledged clothing controls; restoration does not overwrite saved preferences. |
| Protection and consistent anatomy across packs | Use [an exterior Scene Mode toggle](#scene-mode-panel-actions) for a player choice and [a replacement-only attachment lease](appearance-variants.md#temporary-attachment-variants-from-integrations) to apply a compatible mesh. |
| Fluids, sweat, overlays, opacity, inflation, physics | Use action/partner/completion events and task state to drive the add-on's own native effects. Generic attachments are available; framework does not invent unsupported material, morph, cloth or physics interfaces or supply anatomy. |
| Director | Inspect host-filtered destinations and metadata; creator commands ordinary navigation/speed. Observation alone cannot seize another integration's navigation. |

For setup and testing, see [add-on authoring](addon-authoring.md).


### Refresh native owner wrappers

Keep a client's caller entity identity stable while refreshing its native wrapper
from current game callbacks. Call `client:refresh_owner(owner)`, or pass the fresh
owner as the optional second argument to `client:tick(real_seconds, owner)`.
Only matching entity IDs update stored pending-request/renewal references; another
Zoi cannot take over the caller. This matters when one Lua environment is reloaded
while an add-on in the other environment survives. A host-instance change still
requires explicit version negotiation, subscription and integration registration.
