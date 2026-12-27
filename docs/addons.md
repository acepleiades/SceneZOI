# SceneZOI add-on API, version 1

Use this page to look up requests, replies, events and autonomous plans. For
setup and a first request, see [add-on authoring](addon-authoring.md) and the
[Lua SDK](../sdk/README.md). For an active scene, see [live controls](addon-controls.md).

Several sessions can run at once; see [concurrent and background sessions](#concurrent-and-background-sessions)
and [autonomous scenes](#autonomous-scenes). The [manual picker](group-support.md#solo-launcher-and-debug-picker)
is an opt-in debug tool. Add-ons supply gameplay decisions, content packs
supply declarations and SceneZOI owns playback and cleanup.

## Supported transport

Use native Lua user messages from an independent **B2** add-on. Copy the SDK under
`sdk/lua/SceneZOIAddon/` into your own
mod's B2 source tree. It includes its own JSON codec and never requires framework
Lua modules. Adapt the add-on ID to your namespace.

Create one client with `Client.new("author.addon", callbacks)`, then call
`client:request(owner, request_id, operation, arguments)`. Forward native
`on_lua_message` calls to `client:on_message(kind, content)` and call
`client:tick(real_seconds)` for retries/timeouts. `owner` is a loaded FB2Character.
Callbacks are `response(response)` and `event(event, instance_id)`.

B1 handles client UI/config work; the independent public SDK client runs in B2. B1 Lua must use the native player controller for possession:
`entity.get_possessed` is B2-only from Lua, despite being usable by UI JavaScript.

Requests travel as JSON in `SceneZOI.API.Request` via `send_to_client`.
Replies travel back through `SceneZOI.API.Response`; subscribed notifications use
`SceneZOI.API.Event`. These native messages are routed on the requester's entity.
SDK clients filter by add-on ID and client ID because other modules on that
entity can observe the same messages.

Request envelope:

```json
{
  "api_version": 1,
  "addon_id": "author.addon",
  "client_id": "client.unique_instance",
  "request_id": "start.first",
  "operation": "start_at_hub",
  "arguments": {
    "initiator": "20522",
    "participants": ["20522", "20526"],
    "session_restrictions": {"allowed_content_ratings": ["GENERAL"]},
    "context": {"purpose": "affectionate_encounter"}
  }
}
```

The SDK creates its own client ID and, after negotiation, supplies optional
`expected_instance_id` to reject stale-host mutations. Refresh native owner
wrappers without changing caller entity identity; see the authoring guide. IDs are lowercase identifiers beginning with
a letter; participant/furniture IDs are decimal **strings**. Requests are limited
to 64 KiB. Context is an inert JSON object limited to 4 KiB. Keep native objects,
functions and executable expressions out of messages.

Responses contain `api_version`, `instance_id`, `addon_id`, `client_id`,
`request_id`, `ok`, `code`, and either `result` or a diagnostic `message`.
Malformed envelopes that cannot be safely correlated are ignored. Correlate valid
replies by request ID. Retry the identical request with its original ID; the
host resends its cached response without repeating the operation. Reusing an ID
with a different payload returns `request_id_reused`. The host retains the most
recent 256 responses per runtime; the SDK retries each second and times out after
12 supplied real seconds. Use a fresh request ID for each new operation.

## Operations

| Operation | Arguments / result |
| --- | --- |
| `get_version` | Returns API version, runtime build, host instance, features, the single focused-session limit (`maximum_sessions: 1`) and the NPC-only session limit (`maximum_npc_sessions`). |
| `open_participant_picker` | Opens the [SceneZOI participant picker](#choosing-participants) for an ordered roster or named roles. Requires `candidate_ids`. |
| `cancel_participant_picker` | Send `picker_request_id` with the original open request ID from the same caller, using a fresh request ID for cancellation. |
| `open_partner_picker` | Optional `candidate_ids`. Opens the game's Zoi picker for the controlled Zoi and one partner. See [Choosing a partner](#choosing-a-partner). |
| `get_definitions` | Returns registered tags and actions, aliases, role descriptions, optional action `sexual_activity` metadata, task definitions and the rating enum. |
| `get_scene` | `scene_id`; returns library metadata, role requirements, furniture, authored navigation and `scene_identity` when supported. |
| `find_scenes` | Optional `search`, `participants`, `bindings`, `furniture_id`, `furniture_pair_id`; returns all matches and count. |
| `choose_random_scene` | Same inputs; returns one uniformly chosen match or JSON null, plus count. |
| `start_scene` | Required `scene_id`, `participants`, `initiator`; optional bindings, search, restrictions, furniture and context. |
| `start_random_scene` | Required participants/initiator; optional bindings, search, restrictions, furniture and context. |
| `start_at_hub` | Same, additionally requiring an installed `starting_hub`. |
| `start_autonomous_scene` | See [autonomous scenes](#autonomous-scenes). |
| `list_sessions` | Returns copied snapshots of every session and the current event cursor. |
| `renew_session` | Required `session_id`; renews an owner lease. Only its owner may call it. |
| `set_auto_mode` | Required `session_id`, `enabled`; switches a planned session between automatic and manual. Only its owner may call it. |
| `get_session` | Optional `session_id`; returns a copied snapshot/null and current event cursor. |
| `navigate_to_scene` | Required `session_id`, `scene_id`; only the creating add-on/client may command it. |
| `stop_session` | Required `session_id`, optional `display_reason`. Only the creating add-on/client can call it. See [ending a session](addon-controls.md#cooperation-between-independent-add-ons). |
| `queue_speech`, `get_speech`, `cancel_speech`, `finish_speech` | Schedule a native exchange, follow its ticket and release a decision hold. Requires host feature `session_speech = 1`. [Conversation guide](session-speech.md) |
| `subscribe` | Optional `events` list, default `["*"]`, and `scope` (`focused`, `owned`, `all`; default `focused`). Returns event cursor and a current snapshot; observe manual and add-on sessions. |
| `unsubscribe` | Removes this caller's subscription. |
| `get_request_status` | Required original `request_id`; inspect asynchronous start or picker progress. |
| `cancel_start` | Required original `start_request_id`; cancels a still-pending owned start. |


Extended operations are detailed in [the controls reference](addon-controls.md):

| Operations | Purpose |
| --- | --- |
| `validate_start`, `find_furniture`, `get_navigation` | Structured preflight, loaded supported furniture and host-filtered session choices. |
| `get_session_result` | Copied recent outcome/history and separate stop reason/cleanup barrier. |
| `register_integration`, `renew_integration`, `release_integration` | Explicit scoped observer rights and expiring ownership. |
| `request_stop`, `release_overrides`, `get_overrides` | Orderly interruption and caller-scoped release/inspection. |
| `set_speed`, `set_speed_multiplier` | Absolute selector and temporary composed speed factor. |
| `get_task_state`, `set_task_progress`, `modify_task_progress`, `set_task_controls` | Complete normalized tasks, real engine progress/rate/completion holds. |
| `set_voice_mute`, `get_expression_sets`, `get_facial_poses`, `set_expression_override`, `clear_expression_override` | Temporary participant voice/facial presentation. |
| `get_outfit_state`, `set_outfit_item`, `add_attachment`, `remove_attachment` | Acknowledged clothing and independently owned compatible props. |
| `get_appearance_variants`, `get_appearance`, `set_appearance`, `clear_appearance` | [Temporary per-Zoi body and attachment choices](appearance-variants.md). |
| `set_attachment_variant_override`, `clear_attachment_variant_override` | [Lease a registered attachment variant](appearance-variants.md#temporary-attachment-variants-from-integrations) in any compatible session. Optional `replace_existing: true` limits it to a slot with a compatible base attachment. |
| `set_participant_policy` | [Set a participant policy's mode](#participant-action-policies) as its owner or make a guarded change as an authorized delegate. |
| `set_panel_action`, `clear_panel_action` | [Place an add-on button or toggle to the right of Scene Mode](addon-controls.md#scene-mode-panel-actions). |

`get_scene` describes the library, including unrestricted authored edges. For
a menu in a running session, use `get_navigation {session_id}`. It shares
the panel’s checks for session restrictions, the fixed roster and the latest
native pair result. Each destination must be reachable through every
intermediate transition. The host rechecks the route on each move.
[Role and pair requirements](group-support.md#which-zois-can-use-this-scene)

Without participants, find/random operations search descriptive library data.
With participants they additionally check a complete distinct role assignment,
each role’s appearance body, any declared body age and growth stages, and
the furniture context. Furniture queries require participants and an available
loaded object. Startup checks reservations again.

A search or successful `validate_start` can still be followed by a rejection
during simulation preparation. For group sessions, B2 checks inZOI’s
`IsLovable` between every pair. If any check fails, a compatible GENERAL
start can proceed with a reduced menu. A SUGGESTIVE or EXPLICIT start
requires every pair to pass. [Preparation diagnostics](#why-a-search-matched-no-scenes)

Scenes marked `hide_if_tracks_missing` enter the catalog only when all required
animation and attachment assets pass the catalog checks. Discovery and random
selection use that catalog, as do preflight and all start modes, including
autonomous starts. A start request that names a scene excluded by this check
returns `no_matching_scenes`. Incoming navigation, task routes and dependent
transitions are also removed. Install external libraries before launching the
game. See [optional animation assets](authoring.md#optional-animation-assets).

Standard API starts require the currently controlled Zoi as initiator and roster
member. Background and autonomous starts can use any eligible loaded initiator
in the roster. The add-on supplies the complete roster directly. A roster of one
Zoi starts a solo scene, the same way as the menu's Solo start.

**Starting a session leaves each Zoi's native group intact.** You can cast
two members of a larger group, Zois in different groups or a mix of grouped
and ungrouped Zois. SceneZOI never removes members or disbands a group.
Your add-on decides whether an invitation fits the current activity.

`accepted: true` queues a start. SceneZOI checks any requested group
condition, starts the controls, checks for pending save recovery, prepares
the participants and confirms furniture reservations. Wait for
`session_started` or inspect status. A busy/no-match/invalid request does not
silently substitute another scene. Startup is bounded to 15 host real seconds.

### Keep a shared gameplay group

Check `get_version` for `features.preserve_groups_by_default == 1`.
On these hosts, omit `expected_group_id` when your interaction allows any
combination of groups. For example, a photographer can pose one guest
from each of two groups without splitting up either group. SceneZOI does
not require membership to stay the same between selection and startup.

Use `expected_group_id` only when membership itself matters to the activity.
Pass the same value to `validate_start` and the actual start. All four
start operations support these conditions.

| Required at startup | Feature to check | Argument |
| --- | --- | --- |
| Everyone must belong to one particular group, even if other members stay behind | `features.preserve_gameplay_group == 1` | `expected_group_id = "60"` for group 60. Use the positive decimal string from `tostring(owner:GetZoiGroupId().Value)`. |
| Everyone must be ungrouped | `features.require_ungrouped == 1` | `expected_group_id = "none"` |

Preflight validates the format. The simulation checks each participant's
membership at startup. A mismatch or unreadable membership fails the
guarded start with `session_start_failed` and `code = "gameplay_group_changed"`.
SceneZOI leaves any changes the player or game made in place.

**Older hosts** without `preserve_groups_by_default` can remove participants
from their groups when the field is omitted. If you support those versions,
use an available condition that covers the whole roster or defer the start
until the player updates. A single ID cannot describe two different groups.

Check availability and event duties before sending anyone to a venue.
SceneZOI does not pause native events or restart interrupted actions.

## Concurrent and background sessions

Several sessions can run at once, each with its own roster, clock, tasks and
cleanup. A participant or piece of furniture belongs to one session at a time.
A start that overlaps a participant is refused with `participant_busy`. A start
that overlaps reserved furniture is refused with `furniture_unavailable`. A failure
in one session leaves other sessions running.

Pass `background: true` to `start_scene`, `start_random_scene` or `start_at_hub` to
allow an eligible loaded Zoi, including an NPC, to initiate the session. The panel
appears when the player controls a participant. Placement and lifetime are
[optional background settings](#background-placement-and-lifetime).

### Start concurrent solo scenes

Solo scenes use a one-Zoi roster. To start one for a loaded NPC or while another
disjoint session runs, pass `background: true` on an ordinary start. Autonomous
starts already use the background path. This does not change foreground starts:
without the flag, an ordinary start still requires the controlled initiator.

First [wire the SDK](addon-authoring.md#wire-the-sdk), request `get_version`,
and check that the successful reply contains `result.features.background_sessions == 1`.
The examples below reuse that client to start a female NPC and a male NPC.
Replace the IDs with compatible loaded Zois; replace the bundled idles with your
installed solo scenes when ready.

The SDK's `owner` argument is the loaded Zoi carrying the API message. It is
separate from `arguments.initiator`, which identifies the Zoi starting the session.
The message carrier need not join the roster. Do not add the controlled Zoi to
every roster just because it sends the requests. Both starts can use the same
SDK client and loaded owner:

```lua
client:request(owner, "solo.female", "start_scene", {
    scene_id = "scenezoi.solo_idle_female",
    initiator = "20526", participants = {"20526"},
    bindings = {female = "20526"}, background = true,
    lifetime = {deadline_seconds = 120},
})
client:request(owner, "solo.male", "start_scene", {
    scene_id = "scenezoi.solo_idle_male",
    initiator = "20524", participants = {"20524"},
    bindings = {male = "20524"}, background = true,
    lifetime = {deadline_seconds = 120},
})
```

The rosters are disjoint, so both starts can proceed. Each request has its own
ID: correlate its `session_started` or `session_start_failed` event with that ID,
and keep a separate `session_id` for each scene. `accepted: true` only confirms
that a start was queued. Ending one session does not end the other.

A participant already reserved by a session still returns `participant_busy`;
reserved furniture still returns `furniture_unavailable`. The panel follows
whichever participant the player controls. An NPC-only scene can play without
showing a panel.

### Background placement and lifetime

| Field | Meaning |
| --- | --- |
| `placement` | `max_start_distance_m` (0-100, default 15) from each participant to the anchor, checked before the roster is held and again before playback. `exit`: `restore` (default) or `stay`, which applies only to ordinary Exit on floor the game reports as walkable. |
| `lifetime` | Exactly one of `deadline_seconds` or `lease_seconds` (renew with `renew_session`). Explicit values range from 1 to 7,200 seconds. The default background deadline is 600 seconds, including for NPC-only sessions. A timed plan defaults to the greater of 600 seconds and `duration × 1.5 + 60`, capped at 7,200 seconds. The deadline and the 7,200-second ceiling count time spent without a panel, including game pauses. A lease runs even with the panel visible. A lapsed lease ends with `owner_expired`. A deadline or ceiling ends with `lifetime_expired`. |

Sessions without a household participant count against `maximum_npc_sessions`
from `get_version` (currently 15). A household scene does not count against that
cap, even when its participant is not controlled. The cap is known once the
roster has been checked, so it reports `session_limit` through
`session_start_failed`.

A standing scene that would stand within 2 metres of another moves to the nearest
walkable floor, up to 6 metres away. If there is none, a background start ends with
`placement_unavailable`. Furniture does not move: busy furniture is simply busy.

The panel, task tray, input and autosave suspension belong to the session of the
**controlled Zoi**. Switching to a participant of another session switches them;
switching to a Zoi outside every session hides the panel while the other sessions
keep playing. Manual household sessions continue while unfocused.
`get_session` without an ID returns the focused session. `list_sessions` returns
all sessions.

Subscriptions take an optional `scope`: `focused` (default, matching earlier
behavior), `owned` or `all`. An add-on's own sessions bypass the focus filter. Keep the relevant event names
in your subscription. If the original endpoint unloads, delivery can fall back
to the controlled Zoi when that endpoint is available.

Ending a session reports the outcome for each participant in `restoration`:
`restored`, `released_on_unload` or `deferred_recovery`. A save ends every session.

**Migration.** `controller_too_far` is no longer emitted: control can move anywhere
without ending a session. `get_version` keeps `maximum_sessions: 1` for add-ons that
read it, and describes the player's single focused session. Check
`features.background_sessions` before using `background`.

## Autonomous scenes

Call `get_version` and check `features.autonomous_scenes` before using
`start_autonomous_scene`. Check `features.autonomous_stages` when using stage
counts or selectors. The operation uses background entry automatically and
starts with Auto-mode enabled, whether or not a participant is controlled.

To build a plan that favors foreplay before coitus, see the
[staged goal example](addon-authoring.md#plan-an-encounter-from-foreplay-to-coitus)
and the [HZoi Gameplay request](https://github.com/acepleiades/HZoi-Gameplay/blob/main/docs/autonomous-scene-start.md).
HZoi Gameplay uses staged Auto-mode for player invitations as well as NPC starts.

Supply `initiator` and `participants` as decimal string IDs for loaded Zois.
Include the initiator in the roster. Optional `bindings` pin named roles and
`furniture_id` selects supported furniture. A [shower booth](furniture.md#shower-booths)
uses just this ID and reserves the whole booth. For a sofa, also pass the
`furniture_pair_id` returned by `find_furniture` to choose an exact adjacent
pair. Without it, the first available pair ID alphabetically is selected.
Preflight and discovery do not reserve the pair; startup rechecks its seats.
Disjoint pairs on the same sofa can host separate sessions. See
[sofa profiles and placement](furniture.md#sofa-authoring-and-placement).
Use `scene_id` to pin the initial
node, or let SceneZOI select an eligible entry. `search` filters entry candidates.
`restrictions` applies throughout the session, including authored transitions,
completion routes and manual takeover. `auto_restrictions` adds another filter
while Auto-mode is on. `placement` and `lifetime` use the
[background start fields](#concurrent-and-background-sessions).

| Plan field | Meaning |
| --- | --- |
| `goals` | Up to 16 `{participant_id, task_id, completions}` entries. Use an installed task ID from `get_definitions` and a roster member's ID. Each participant/task pair can appear once. `completions` is an integer from 1 to 100, defaults to 1, and counts new completions in this session. |
| `end_policy` | `{type:'goals'}` (default with goals), `{type:'duration', seconds, clock}` with 1–7,200 seconds and `clock` set to `game` (default) or `real`, or `{type:'addon'}`. Required without goals. |
| `post_completion_stay_seconds` | Optional time at Normal game speed, from 0 to 7,200 seconds. Fractional values are allowed and the default is 0. For the `goals` end policy, the timer starts when all goals and required stages are met. It follows inZOI's native time controls, runs alongside authored completion responses, and pauses when the game is paused or Auto-mode is off. |
| `skip_post_completion_stay_after_manual` | For the `goals` end policy, set `true` to waive the stay when the last outstanding goal completes while Auto-mode is off. Default `false`. Check `features.autonomous_manual_completion_exit` before passing it. |
| `task_progress_multiplier` | 0.1-5, default 1. Scales positive task rates under the plan. |
| `stages` | A positive integer or `{min, max}`, up to 16. Default 1. Chosen once and returned in the accepted response. |
| `stage_progress` | With goals, use `"fastest"` to advance stages on the most advanced goal or `"slowest"` to use the least advanced goal (default). Check `features.autonomous_stage_progress` before passing it. |
| `required_stages` | Up to 16 `{stage?, match}` entries. Each scene query in `match` must match a loop that actually plays under Auto-mode. Omit `stage` to match any stage. A numbered stage must exist for every possible count. |
| `stage_preferences` | Up to 16 ordered `{from?, to?, match}` entries that rank eligible loops. `from` defaults to 0 and `to` defaults to 1. The first stage is at fraction 0 and the last at 1, evenly spaced. A one-stage plan is at 0. |
| `stage_priorities` | Optional list of 1–16 `{stage, matches}` entries. Each stage is a unique integer that must exist for every possible stage count. The 1–16 ordered scene queries in `matches` specify which loops to prefer first and which to try next. Stages without an entry use general selection. Check `features.autonomous_stage_priorities`. |
| `variety_groups` | Up to 256 entries mapping scene IDs to group IDs, using the same lowercase identifier format. Use a shared group ID for loops representing the same position or activity. Scenes without a group use their own scene ID. Used with `stage_priorities`. |
| `auto_restrictions` | Optional [scene search criteria](#search-and-session-restrictions) for automatic entry, navigation, transitions and task-completion routes. Lifetime restrictions also apply. Check `features.autonomous_auto_restrictions`. |
| `auto_speed` | `true` or omitted uses 1.0× in a one-stage plan and steps from 0.5× to 2.0× across multiple stages. Set `false` to keep manual speed control, or supply `{start, finish, minimum?}`. `start` and `finish` range from 0.5 to 2.0. Each stage selects the nearest player preset to its interpolated speed. Ties select the faster preset. Task rates use game time. |

Set `minimum` to one of the four presets (0.5, 1.0, 1.5 or 2.0) to keep
Auto-mode at or above that speed. With four stages, `{start: 0.5, finish: 2,
minimum: 1}` gives 1.0×, 1.0×, 1.5× and 2.0×. This only affects the speed
preset while Auto-mode is on. The stage thresholds still come from the plan.
Check `features.autonomous_auto_speed_minimum` before passing `minimum`.

### Timed start with bundled content

[Hello SceneZOI](first-gameplay-addon.md) uses this request in a complete
ModKit add-on. Follow it for the binding, installation and in-game checks.

This example plays the bundled female solo idle for 20 seconds of real playback.
Replace `20522` with the ID of a compatible loaded Zoi. Pass the object as
`arguments` to `start_autonomous_scene`.

```json
{
  "initiator": "20522",
  "participants": ["20522"],
  "scene_id": "scenezoi.solo_idle_female",
  "restrictions": {"allowed_content_ratings": ["GENERAL"]},
  "end_policy": {"type": "duration", "seconds": 20, "clock": "real"},
  "auto_speed": false
}
```

To preflight, send the same arguments to `validate_start` with
`start_mode: "start_autonomous_scene"`. Check `result.valid`. A successful
preflight leaves the roster and furniture available to other starts.

### Acceptance, progress and results

1. Check `reply.ok` and `reply.result.accepted`. The accepted result contains
   `start_request_id`, the selected `scene_id`, `autonomous: true`, the chosen
   `stages`, and `route_uncertain: true` if the bounded search could not prove a
   route. Proven incompatibility can return `goal_unreachable` or
   `required_stage_unavailable`. Lifetime restrictions stay in force.
2. Correlate `session_started` or `session_start_failed` by the original
   `request_id`. `session_started` provides the `session_id` for subsequent
   operations. Use `get_request_status` with the original request ID to recover
   status, or `get_session` with a known session ID to inspect playback.
3. On `session_ended`, inspect `plan.outcome`, the goal and stage results, and
   `result_facts.stop_reason` and `result_facts.cleanup_complete`. If you missed
   the event, query `get_session_result` with the session ID while the host still
   retains the result.

On hosts with `features.autonomous_joint_goal_routes`, goal preflight checks that
one route can complete all goals. For example, two mutually exclusive branches
that each finish a different goal cannot establish a viable route. A bounded
search or a conditional completion route can still report `route_uncertain` in
preflight and start replies. When candidates match the same number of required
stages, a proven route takes priority over an uncertain one.

The planner finds a path through the pack's navigation links. It starts the
destination as soon as it is ready, playing every one-shot transition on the
chosen path in order. Loops used only to connect the path, such as an idle menu,
are skipped. For example, `stages: 4` with `stage_progress: "fastest"` makes stages two through four
due at 25%, 50% and 75% of the leading goal. The stage also selects the
automatic speed preset. A goal-based end still waits for every goal.
Use `stage_preferences` with scene metadata to favor opening loops at
`from: 0, to: 0` and closing loops at `from: 1, to: 1`.

Use `stage_priorities` when the order of those choices matters. For each stage,
the planner tries the first query that has a reachable loop with a viable route
to the outstanding goals. Eligible loops matching none of the queries are a
fallback. Within the best available tier, it favors groups that have yet to play.
Only loop playback counts toward its group. Scene IDs
distinguish loops by default. For example, pass
`"variety_groups": {"author.loop_a": "author.position_a", "author.loop_b": "author.position_a"}`
to count both alternatives as the same position. The current loop is eligible
too, so it can continue when it is the only suitable choice in that tier.
The goals can finish before the final stage is reached. Add
`required_stages` only when a matching loop must play to satisfy the plan.
Connect your activities with navigation links. If you want Auto-mode to play
a transition between two activities, put the one-shot on the shortest navigation
path between them. A shorter direct link can bypass it.

A goal's progress is its completed count plus the current meter fraction,
divided by its requested count. A goal
at 100% still needs the task engine's completion event to count as satisfied.
The goal uses the current scene's task definition. If a new scene resolves the
same task ID to another definition, the meter keeps its percentage and
completions already counted. The destination determines how the task progresses
and what happens on completion. A neutral hub can connect to different valid
providers without choosing one for the entire plan.
[Task definitions across packs](scene-tasks.md#choose-which-definition-a-scene-uses)

Stages move forward in order. A timed plan without goals divides its duration
evenly across stages. Both plan clocks pause during preparation, game pause and
manual takeover. The real clock ignores game speed and the game clock follows
it. Transitions count toward elapsed playback and finish before planned Exit.
Background deadlines and owner leases run independently of the plan clocks.

### End policies and safety stops

| Ending | Stop reason | `plan.outcome` |
| --- | --- | --- |
| Goals and required stages met, responses resolved, and any stay elapsed | `ok` | `goals_met` |
| Duration elapsed (unmet goals stay reported) | `ok` | `duration_elapsed` |
| Add-on plan: goals met | none yet | Publishes `plan_goals_met` once, holds the loop and freezes fulfilled tasks until `stop_session`. |
| Add-on stays at the milestone without stopping | `owner_expired` | `wait_expired` after 300 seconds of active waiting |
| Nothing advanced for 90 seconds, including a completion hold that never lifts | `no_progress` | `no_progress` |
| Caps or restrictions left no route | `goal_unreachable` or `required_stage_unavailable` | same |
| Auto-mode resumed on a restricted loop and could not reach an eligible one | `scene_restricted` | same |
| Playback budget of 7,200 seconds | `playback_budget_exceeded` | same |

Copied snapshots carry `plan` with `auto_mode`, `state`, `outcome`, `goals`
(`participant_id`, `task_id`, `requested`, `completed`, `progress`, `satisfied`),
`required_stages` (ordered results with `stage` when specified and `met`),
`stage`, `stage_count`, `real_seconds` and `game_seconds`. Plan events are
`plan_goals_met`, `plan_stage_changed` and `plan_auto_mode_changed`.

With `end_policy.type: "addon"`, the owner can call `stop_session` at any time.
An add-on plan without goals stays in stage one. If using `lifetime.lease_seconds`,
call `renew_session` before it lapses. The SDK's automatic integration renewal
covers `register_integration` only.

A timed plan runs out its duration even if nothing is advancing, and reports what it did not reach.
Authored completion responses finish before the plan moves on, publishes
`plan_goals_met` or ends. Set `"post_completion_stay_seconds": 6` for a
six-second stay at Normal game speed after all goals and required stages are
met. Fast-forward shortens the wait in real time. SceneZOI's animation speed
buttons have no effect on the timer. Responses tracked by the plan can keep
the scene active longer. Check `get_version.features.autonomous_post_completion_stay`
before sending this field to an older framework. Explicit stops and lifetime
limits still take effect during the stay.

With `skip_post_completion_stay_after_manual: true`, resuming Auto-mode
after completing the last outstanding goal in manual mode waives the stay.
Active authored responses and transitions still settle before exit. A timer
already in progress before Auto-mode was disabled resumes normally.

A session with a plan shows an **Auto-mode** toggle in its panel, and an owner can
call `set_auto_mode` with `session_id` and `enabled`. While it is on, manual and
`navigate_to_scene` navigation is refused with `navigation_locked`. Off keeps the
node, tasks, goals and restrictions, and suspends automatic navigation, automatic preset selection,
the task progress multiplier, automatic holds on fulfilled tasks, the plan clock and
planned Exit. The current speed preset carries over and the speed buttons become available. While the plan selects the speed, the panel shows that preset and `set_speed` returns `speed_locked`. Stage credit is earned only
under Auto-mode. Turning it back on re-evaluates from the current state.

If Auto-mode resumes on a loop rejected by `auto_restrictions`, task progress
pauses on that loop while the planner looks for an eligible destination.
A manual transition rejected by those criteria returns `scene_restricted`
when the owner attempts to re-enable Auto-mode. Retry after the transition
finishes. If the criteria block an automatic task-completion redirect, its
ordinary completion effects can still play.

SceneZOI verifies technical eligibility. The add-on that starts an autonomous scene
decides who agrees to what, including age and consent rules for its content.

## Search and session restrictions

`search` selects the initial scene. `session_restrictions` is a separate,
session-owned copy controlling every scene that may play afterward.
Autonomous starts can also pass `auto_restrictions`, which applies only while
Auto-mode is on.

These fields use the same criteria:

| Field | Meaning |
| --- | --- |
| `allowed_content_ratings` | Any listed enum value; an empty list matches nothing. Unclassified scenes are excluded whenever this field is supplied. |
| `required_tags` | Every listed scene tag is required. |
| `any_tags` | At least one listed scene tag, when the list is nonempty. |
| `excluded_tags` | None of these scene tags may occur. |
| `required_actions`, `any_actions`, `excluded_actions` | Equivalent tests against registered action types. |
| `participant_tags` | Role-name map with `required_tags`, `any_tags`, `excluded_tags` for each specified role. |
| `action_filters` | Every filter must match an action record; specify `type` and optional `actor`, `target`, `performer` role names. |
| `starting_hub_only` | If true, restrict matching to starting hubs. Usually belongs in initial search, not lifetime restrictions. |

Use [factual pose descriptors](scene-metadata.md#describe-the-pose-not-a-culturally-named-position)
to interpret a layout. For example, require `on_top`, `straddling_partner` and
`facing_away` on a declared receiving role, together with a `vaginal_sex` action
targeting that role. Add `performer` only when the depicted movement requires it.
Roles vary between packs: inspect each action's target, then that role's tags;
do not assume the role is literally named `female` or `receiving`. An add-on can
derive its own position label or register its own namespaced tag. Core does not
expand named-position labels into inferred facts.

Aliases normalize consistently for scene references and queries. Authored
dictionary IDs and aliases use the documented lowercase underscore format.
Unknown names in queries are errors. SceneZOI warns about and skips [missing actions and tags](scene-metadata.md#missing-scene-actions)
when it resolves the catalog. Rating limits, positive requirements and exclusions are combined.
No-match stays no-match; restrictions are never relaxed. Hubs do not bypass them.
The supplied hubs themselves have GENERAL hug actions and an affectionate tag.

Restrictions cover visible navigation, add-on direct navigation, automatic
transition destinations (including chains), random selection and task-completion
routes. A blocked manual/API route preserves the current scene. A transition
leading to a blocked destination is excluded before entry. Membership and role
assignments remain fixed; incompatible target roles/furniture still fail.

Ratings describe declared actions. They do not automatically classify or filter
manual outfit changes, saved voice choices, exposed attachments or other cosmetic
presentation. Content authors must describe rating-relevant activities accurately.

## Choosing participants

Check `get_version` for `features.participant_picker == 1`. Send
`open_participant_picker` from the controlled Zoi while the clock is running
and no other picker or focused scene is active. Opening, cancelling and
confirming leave native groups and autonomy settings intact. Confirmation
returns IDs. The add-on decides whether to send an invitation or start a session.

Use `mode = "roster"` for a selection in click order. For example, if only
two partners qualify for an invitation, include the initiator and those two
Zois in `arguments`. Here the first Zoi is controlled and must stay selected.

```json
{
  "mode": "roster",
  "candidate_ids": ["20522", "20526", "20530"],
  "self": "required",
  "min": 2,
  "max": 2,
  "confirm": "Invite"
}
```

- Supply up to 1,024 distinct decimal ID strings. Only loaded candidates
  appear. An empty list stays empty. The category tabs never add candidates.
  By default, add-ons can include distant loaded Zois.
- For roster mode, check `features.participant_picker_proximity == 1` and
  set `nearby = true` to share the [debug picker's](group-support.md#solo-launcher-and-debug-picker)
  proximity rule. It uses the game's Basic group radius, including visitors
  at the viewer's current site and members of the viewer's group regardless
  of distance. Only supplied IDs can appear. Your add-on still controls
  eligibility and ghost handling. SceneZOI checks proximity again on confirmation.
  If fewer than `min` selectable participants remain on opening, the picker
  closes without showing a list and returns `outcome = "unavailable"` with
  `code = "no_candidates"`. The caller can then display its own notice.
- `min` and `max` count everyone, including the viewer if selected. Use
  1 through 32. With `self = "required"` the viewer must be in the list
  and comes first. With `"optional"` the viewer can be deselected. With
  `"excluded"` omit the viewer from `candidate_ids`.
- `initial_ids` seeds the roster. Include the required viewer first if
  supplying it. Optional viewers start unselected unless seeded.
- Both modes accept localized `title` and `confirm` text and a `disabled`
  map from candidate ID to a localized reason. Omit candidates you want
  hidden. Portraits and relationship details depend on available game data.

The picker reads level names from the game's localized relationship table.
A missing entry falls back to the category or a neutral placeholder.
Spouses and relatives use Family. For other pairs, the native `IsLovable`
result controls whether Romance can appear on a card or contribute to the
Love tab. This affects presentation only. The caller still decides who can
be selected.
The profile button opens the game's own relationship window when available.
It uses the controlled Zoi as the viewer even when that Zoi has been
deselected. Inspecting a profile never submits a pick or passes private
profile data to the requesting add-on.

Use `mode = "roles"` when each seat has a meaning. The viewer policy is
expressed through the slots. For example, a dance add-on could fix the
leader and let the player choose a partner.

```json
{
  "mode": "roles",
  "candidate_ids": ["20522", "20526", "20530"],
  "slots": [
    {"role": "lead", "label": "Lead", "locked_id": "20522"},
    {"role": "follow", "label": "Follow", "candidate_ids": ["20526", "20530"]}
  ]
}
```

Supply 1 to 32 distinct roles. Each slot uses the full list unless you
supply a subset. Each Zoi can fill only one role. An optional `scene_id`
requires exactly that scene's roles and narrows each slot by its authored
requirements. Still validate the complete start, including pair rules,
availability, placement and current gameplay conditions.

An accepted request enters `picking`. Listen for `participant_picker_finished`
with the original `request_id` or read the completed result through
`get_request_status`. Outcome `confirmed` supplies `participants` in roster
or slot order, plus `bindings` keyed by role in roles mode. Treat `cancelled`
and `unavailable` as no selection. An immediate rejection such as `game_paused`
does not produce a finish event.

**Before starting playback**, check the invitation rules again. The picker
never reserves Zois or furniture. If the activity requires a particular
group, [specify that condition at startup](#keep-a-shared-gameplay-group).

## Choosing a partner

For an interaction that asks the player to pick one other Zoi, check
`get_version` for `features.partner_picker == 1`, then send
`open_partner_picker` from the controlled Zoi. This operation still uses inZOI's native group selection window. The initiator must be out of any gameplay
group to open it. The controlled Zoi is included automatically, even when
the native window displays only partner candidates.

The response acknowledges that opening was requested. Wait for
`partner_picker_finished` with the original `request_id` before sending
an invitation or starting a scene. `code: "selected"` supplies the chosen
`partner_id`. `"cancelled"` means the picker closed without a valid pair.
`"picker_unavailable"` means the native picker could not complete. The
result goes directly to the requesting add-on. This operation leaves
existing gameplay groups intact.

If the game clock is paused, the request returns `game_paused` with a
localized `message` that you can show to the player. No picker opens and no
finish event follows. Send a new request after the player resumes.

With `features.partner_picker_candidate_filter == 1`, provide
`candidate_ids` as an array of eligible entity IDs. If the player chooses
an ID outside this list, the finish event returns `"partner_ineligible"`
without a partner ID. The native window controls which tiles it displays.

## Events and ownership

The [gameplay mod Q&A](gameplay-mod-ideas.md#listen-to-sessions-from-any-add-on)
shows how to use these events for pregnancy, STIs, settlements and supernatural
encounters, including when to observe a session started by another mod.

Snapshots include session `id`/public event `session_id`, event name/index, node ID
and `node_kind`, revision, phase, participants/roles/body/control identity, speed,
applicable task details, resolved tags/actions and calculated `content_rating`. Add-on starts also
include `addon_id`, originating `request_id`, copied context and restrictions.
No mutable session/native objects cross the interface. JSON empty arrays and null
values retain their types through copied notifications.

On hosts with `features.session_start_origin`, `start_origin` describes how the
session started and stays fixed when control, navigation or Auto-mode changes.

| Field | Meaning |
| --- | --- |
| `source` | `manual_picker` for the built-in debug picker, `solo_launcher` for the built-in Solo launcher, or `addon` for a public API start. The picker remains `manual_picker` when the player picked only other Zois and the scene starts in the background. |
| `operation` | `start` for either built-in launcher. Add-on starts retain the public operation, such as `start_scene` or `start_autonomous_scene`. |
| `initiator_id` | The validated initiator's entity ID as a string. |
| `background` | Whether startup used the background route. |
| `planned` | Whether startup created a SceneZOI playback plan. An add-on can use a plan for a player-directed encounter. |

`addon_context` remains caller-supplied. An add-on that starts both player and
autonomous encounters can use its own context to identify those paths. The
framework can identify the start route and the plan, while the originating add-on
knows why the encounter began. Add-on identifiers are not an authentication boundary.
[HZoi Gameplay's invitation origin and stage context](https://github.com/acepleiades/HZoi-Gameplay/blob/main/docs/autonomous-scene-start.md) ·
[How Pregnancy uses that context](../examples/addon/README.md#scenezoi-pregnancy)

On hosts with `features.scene_identity`, `get_scene` and session snapshots report
`scene_identity.owner` and `scene_identity.fingerprint` for the current declaration.
The owner comes from the loaded pack envelope. The fingerprint is
`fnv1a64:` followed by 16 lowercase hex digits. It covers the authored node
serialized as UTF-8 with sorted object keys, original array order, no optional
whitespace, and `%.17g` numbers. It is computed before resolving metadata,
localization, attachment choices and hub extensions. Use it to compare the loaded
declaration with a reviewed version. It is a non-cryptographic content check and
does not cover the packaged animation or other binary assets.

The public stream follows the existing deferred runtime dispatcher:
`session_preparing`, `session_started`, `node_entered`, `node_leaving`,
`node_preparing`, `playback_speed_changed`, `game_clock_changed`,
`outfit_changing`, `outfit_changed`, `appearance_changing`, `appearance_changed`, `task_completed`, `task_route_selected`,
`task_route_failed`, `transition_completed`, `addon_control_changed`, `plan_goals_met`, `plan_stage_changed`,
`plan_auto_mode_changed`, `session_ending`, `session_ended`.
The speech queue also delivers `speech_changed` to the client that submitted
the exchange. [Speech ticket events](session-speech.md#ownership-interruptions-and-retries)
`session_start_failed` can occur before a session exists and carries its request
ID/code/message rather than a session snapshot. Starters are subscribed by default
if they have not already registered a subscription.

For an add-on-managed action, `panel_action_clicked` goes only to the client
that registered the action and subscribed to that event. Read `session_id` and
`panel_action.action_id` from the event. Use `set_panel_action` to publish a
new toggle state after handling the click.
[Scene Mode panel actions](addon-controls.md#scene-mode-panel-actions)

Started means playback readiness, not request acceptance. Ended follows the
ordinary cleanup barrier or its bounded timeout; inspect its `code` (for example
`restore_timeout`) and `result_facts.cleanup_complete` before assuming the
participant/furniture/owned-engine barrier succeeded. Ending records intent. World teardown/process exit may
prevent a final notification. Delivery is best effort with no durable event replay.
Opening Create a Zoi can end a session through the existing `saving` guard or the
`character_editor` fallback. Both use ordinary cleanup; integrations should treat
them as interruptions and allow a new session after returning to gameplay.
Opening Esc or pausing time alone does not end a session.
Re-register subscriptions after a runtime/host-instance change. Context IDs identify
the caller and prevent accidental control conflicts; they are not a security
boundary against other executable mods. The player's Exit always remains available.

Stable error codes include `unsupported_api_version`, `unknown_operation`,
`invalid_request`, `request_id_reused`, `request_not_found`,
`session_already_running`, `session_not_found`, `session_not_owned`,
`session_not_ready`, `initiator_not_controlled`, `no_matching_scenes`,
`furniture_unavailable`, `incompatible_furniture`, `navigation_locked`,
`participant_busy`, `participant_too_far`, `session_limit`, `goal_unreachable`,
`required_stage_unavailable`, `participant_not_found`, `task_not_found`,
`session_has_no_plan`, and `scene_restricted`. A queued start can later report `start_failed`;
`transport_timeout` is generated by the SDK. Diagnostic messages are for debugging,
not branching. Starting/playing does not imply consent: the integration owns its
gameplay decision while framework technical checks remain mandatory.

## Runtime diagnostics

Ask players for their existing `scenezoi_runtime` ZIP and a description of
what happened. The files survive a restart and can be read directly after
extraction.

- `release_version.cfg` contains the SceneZOI release number written by the
  runtime on startup. New history and API trace entries include the release
  number for their own run.
- `scene_history.cfg` retains the most recent 256 entries, up to 128 KiB.
  It tracks startup and unload, manual and add-on scene lifecycles, participant
  acknowledgements, furniture reservations, Auto-mode decisions, and cleanup
  and save recovery outcomes.
  Preparation entries identify the wait for each participant, such as the saved
  snapshot, furniture, the overlay cut, a pending interaction cancellation
  or confirmation that tasks are idle. When available, an interaction wait includes the native queue
  and action identifiers. `participant_post_exit` compares the captured and
  observed movement modes and collision settings and samples horizontal
  displacement for up to three seconds. `no_movement_observed` means the Zoi
  stayed within the measurement threshold with no movement-disabled mode read
  at the end. A stationary Zoi may simply be idle. A new reservation or an
  unloaded actor ends the observation early.
- `mod_inventory.cfg` reports mounted UI mods, disabled UI-only mods, loaded
  packs, declared and playable scene counts, sampled scene exclusion reasons,
  and add-on IDs seen by the API. A missing content namespace can mean that
  the pack is absent, disabled, or failed to load.
- `environment_history.cfg` keeps the last 16 inventory snapshots, up to
  128 KiB. Match the `environment_id` on a failure to the inventory from when it
  happened. For early startup events, match the `run_id` and timestamp.
- `api_trace.cfg` is always enabled. It keeps the newest 512 add-on API
  records, up to 128 KiB, across game restarts and Lua reloads. This includes
  successful polls, lease renewals, retries, and rejected messages.

The diagnostics folder is
`Documents\inZOI\Mods\InGame\SceneZOI_93C44199\scenezoi_runtime`.
SceneZOI saves queued entries about once per second and flushes them on normal
unload. A crash can lose entries still in memory.

Scene history, environment history, and API traces use one plain-text record
per line. The current mod inventory uses one field per line. Numbered
`api_trace_*.cfg` files from older versions are still readable. You can remove
them manually when you no longer need that history.

API trace entries include a timestamp and sequence number. Call entries record
the add-on ID, client ID, request ID, host instance, receiving Zoi's game ID,
operation, selected arguments, and reply status. `replayed` marks a cached
retry. `dispatched` records whether the host's reply dispatch succeeded locally.
Rejected messages include a reason and the decoded IDs when available.

Start with the first refusal or failure in the scene history. Use the run ID,
add-on ID, and request ID to find the originating call. Follow the session ID
through cleanup and any later recovery. The `record_index` orders records from
the same run across files. API entries include selected fields and samples of
large result lists. The files can contain participant, furniture, and scene
IDs. Arbitrary add-on context and raw rejected payloads are omitted.

### Why a search matched no scenes

Find the original call (`replayed=false`) in `api_trace.cfg`. For
`validate_start`, check `result.valid` and `result.code` even when the API call
itself succeeded. An empty search or a start rejected with `no_matching_scenes`
includes a `match` summary. For Solo or manual starts, look for
`picker_unavailable` in `scene_history.cfg`. Check `entry_mode`, `selected_ids`
and any `unloaded_ids` first. A busy or unloaded participant can prevent
matching from running at all.

- `participants` shows each Zoi's ID, resolved appearance body (`male` or
  `female`) and body age. The body age may appear as a native enum number.
- `total` counts playable catalog entries. `rejected` counts each scene once
  at the first check that excluded it. For example, `actions=27, furniture=15,
  growth_step=3` means three scenes reached role assignment and all three
  failed the life-stage requirement. Check `furniture_kind` for the actual
  search location. `ground` means no furniture and `any` means an unrestricted
  location search without a roster.
- `role_examples` shows one scene and its unfilled role per role failure.
  Compare each Zoi's `by_id` result with the required body and body age.
  A `growth_step` reason identifies a failed `growth_steps` rule. The
  summary omits the Zoi's actual growth stage and mesh name.
  `fits` describes that role alone. A `role_conflict` means a suitable
  Zoi could not be assigned without leaving another role unfilled. A
  `pinned_id` identifies a Zoi explicitly requested for that role.
- For a named start, `requested_rejection` explains the requested scene.
  If it says `not_in_catalog`, check the pack and excluded assets in the
  matching environment snapshot. `restrictions` and `auto_restrictions`
  refer to filters applied after the initial search.

If matching succeeded but preparation failed, look for `participant_rejected`
in `scene_history.cfg` and match the session, revision and participant ID.
In that record, `body_type` means a failed body-age check, `eligibility`
means a failed growth-stage requirement, and `not_lovable` means the native
pair check did not pass for the requested route.

### Check a failed or incomplete request

Check both the API reply and the later outcome. A queued start can fail during
preparation; recover its status with `get_request_status` using the original
request ID. After playback, inspect `get_session_result` or `session_ended`
before applying rewards or other gameplay consequences. Ending and successful
cleanup do not establish that the intended activity occurred.
[Outcome fields](addon-controls.md#observation-and-outcomes)

| Reply or symptom | What to check |
| --- | --- |
| `initiator_not_controlled` | Use the controlled initiator for a foreground start, or `background: true` for an eligible NPC. |
| `participant_busy` | A requested Zoi is already reserved by another pending or active session. Use a disjoint roster or wait for cleanup. |
| `furniture_unavailable` | The object may be occupied, unavailable or reserved. Discover supported furniture again; a previous search was not a reservation. |
| `no_matching_scenes` | Read the [match summary](#why-a-search-matched-no-scenes) to see which conditions ruled out scenes. For player starts through your add-on, [show your own message](addon-authoring.md#handle-a-start-with-no-matching-scene). |
| `goal_unreachable`, `required_stage_unavailable` | Check that the task rates and caps let every participant finish on a single reachable route. Review navigation, completion redirects and any stage you made mandatory. |
| `scene_restricted`, or a menu has no activity choices | Check `get_navigation`, the session filters, the native pair result and the stage requirements along the route. An eligible hub can lead to a hidden destination. |
| `session_not_owned` | Use the creating add-on and client for owner-only controls. Observing a session or controlling one of its Zois does not transfer ownership. |
| `session_not_ready` | Wait for preparation or the current clothing/appearance change to finish before sending another change. |
| A selection call succeeds but the default mesh appears | Read the appearance result, readiness and runtime warnings. An optional variant may have fallen back; a resolved declaration alone does not prove the rendered mesh changed. See [appearance variants](appearance-variants.md). |

Keep the original request ID for an identical retry and use a new ID for a new
operation. For a player report, preserve the whole diagnostics folder so the
request, preparation, applied changes and cleanup can be followed together.

## Compatibility and examples

API version 1 is the public native-message contract. Internal Lua module paths,
UI mailboxes and the manual picker protocol are not an external API. Query version
and features before relying on them. Additional optional response fields may be
added within version 1; unknown response fields should be ignored. Unsupported
request versions fail explicitly.

See the [authoring guide](addon-authoring.md) for setup and
a [query using real content metadata](addon-authoring.md#query-real-content-declarations).
The [HZoi Gameplay authoring notes](https://github.com/acepleiades/HZoi-Gameplay/blob/main/docs/gameplay-authoring.md)
walk through a shipped add-on from the native invitation to the SceneZOI result.
Source regressions cover registry conflicts,
one-sided/mutual actions, copied JSON types, restricted API/UI/automatic/task routes,
startup acknowledgement, ownership, retries and failure isolation. The validation
report separates those checks from actual separate-package native evidence.

### Participant action policies

An enabled add-on can supply a `participant_policy` declaration to calculate a
participant-local switch during scene preparation. Register the declaration
with `kind = "participant_policy"` in the pack manifest's `data_files`. The
host resolves it before selecting attachments or dispatching playback and
task events. This avoids a race between a B2 observer's reaction and another
add-on's contact checks.

A schema 1 declaration contains `id` (namespaced to the pack),
`addon_id` (the add-on ID authorized to change it), `body` (`male` or `female`),
`rating` (a SceneZOI content rating), `actions` (a map of canonical action IDs
to `actor` or `target`), and `variant_id` (a registered body-region attachment
variant). Use the directed action roles to choose who wears the attachment.
Each matched participant starts in AUTO. By default, occupying the selected
side of a listed action in a scene of that rating switches the policy on.
Use [automatic rules](#customize-auto) to narrow the default or let gameplay
mods change it.

The policy's `visible` field becomes true at the first matching rating and
stays true through that session. A bound panel action can also declare
`content_rating` to show only in scenes of that rating. A selected variant
uses the normal replace-only skeleton, fit, clothing and fallback rules.

SceneZOI 1.8.5 introduced this API. Discover support with
`features.participant_policies`. A registered client with `attachments`
whose add-on ID matches the declaration can send
`set_participant_policy {session_id, policy_id, participant_id, mode}`.
Modes `on` and `off` hold a manual value for that participant's session.
`auto` recomputes the value from the current scene. A compatible same-scene
mesh swap can return `phase = "pending"` while its hidden replacement warms
up. `addon_control_changed` can arrive while the prior value is still committed.
A successful handoff emits `appearance_changed`. A warm-up that fails or is
canceled keeps the prior state. Compare the copied policy value across events
to learn when it changed.

The public `participant_policies[policy_id]` snapshot contains `visible` and
`participants[participant_id]` rows with `on`, `auto`, `name` and optional
`visual_status`. `visible` gates control display. Read `on` from the event
that describes the activity or completion, such as `node_entered` or
`task_completed`. Use `get_session` for the latest state. A missing policy or
participant row means the state is unavailable.

A committed change made with a bound panel toggle can include
`player_change` on the wearer's row. Its `participant_id` is the Zoi the
player controlled at the click. `toggle` identifies `enabled` or `auto`,
`mode` is the resulting `on`, `off`, or `auto` request, and
`previous_on` is the prior committed state. For example, a player
controlling a partner can turn off another Zoi's policy. Read this receipt
after commit and deduplicate by the wearer's `policy_revision`. An owner
API write or automatic policy change clears the receipt.

An optional `player_scope` scopes a policy's bound panel controls to the
wearer's current partner. The
declared action directions identify the partner. Starting with SceneZOI
1.9.1, a two-participant session can use the other Zoi when the scene matches
the policy's rating and has no policy action. The buttons are unavailable
when the contact is ambiguous or the controlled Zoi is outside the pair.
Returning to AUTO clears the manual choice for that pair and restores its
automatic defaults.

With `features.participant_policy_toggle_scopes == 1`, the policy author can
choose this behavior independently for **on** and **off**. For example, a
dance add-on can make a manual OFF carry throughout the duet, while an ON
chosen during warm-up lasts only until the pair starts dancing.

```json
"player_scope": {"pair_actions": ["dance"], "on": "by_action", "off": "pair"}
```

The values below apply to manual clicks. `pair_actions` must contain action
IDs in the policy's own `actions` map.

| Value | On an action listed in `pair_actions` | On another policy action or an eligible two-Zoi lead-in |
| --- | --- | --- |
| `pair` | Remember the choice for this pair | Remember the choice for this pair |
| `by_action` | Remember the choice for this pair | Apply the choice during eligible lead-ins and policy actions outside the list. It becomes dormant on a listed action. |

Declare both `on` and `off` when using `player_scope`. For a migration from
SceneZOI 1.9.1 that keeps the same behavior, use `on = "pair"` and
`off = "by_action"`. Publish the updated policy with the matching host.
Policies that omit `player_scope` keep their participant-wide controls.

For these controls, `player_change.scope.other_id` identifies the partner.
An action-limited choice also includes `scope.action` identifying the
original action. Deduplicate these receipts by their session-local
`player_change.id`. The standalone `player_change` receipt describes the
current scene visit. An action-limited choice during a lead-in uses
`scope.lead_in = true`. Stored decisions carry their receipt in
`pair_scopes[other_id].player_change` or
`action_scopes[other_id].player_change`, even when inactive.
`active_pair_scopes[other_id]` and `active_action_scopes[other_id]` identify
the choices that determine the currently committed state. A delegate's
pair-scoped choice replaces that pair's restricted choice. The normal
automatic state applies when a scene's contacts have conflicting or
incomplete choices for one wearer.

`on` is the simulated gameplay state. If the replacement skeleton differs,
the participant can still have `on = true`, with
`visual_status = "skeleton_mismatch"`. SceneZOI keeps the next compatible
attachment. `"selected"` means the policy's variant won selection. Clothing
and native component readiness still determine whether it renders.

#### Customize AUTO

A pack can choose which actions switch a policy on automatically. A gameplay
mod can then change AUTO for a particular Zoi, pair or session if the policy
allows it. A player’s manual choice keeps its usual scope.

**Declare the defaults.** SceneZOI 1.17.0 adds two optional fields to
`participant_policy`. Older hosts skip declarations containing unknown fields.
This example assumes a pack named `festival` with a registered, compatible
`body_region` variant named `festival.badge_mesh`.

```json
{
  "schema_version": 1,
  "id": "festival.badge",
  "addon_id": "festival",
  "body": "female",
  "rating": "GENERAL",
  "variant_id": "festival.badge_mesh",
  "actions": {"dance": "actor", "hug": "target"},
  "auto_on": ["dance"],
  "auto_rules": true
}
```

For a matching wearer, AUTO starts ON when dancing and OFF when receiving a
hug. Both actions still support manual controls. Set `auto_on` to any list
of up to 32 distinct keys from `actions`. An empty list starts every action
OFF. Omitting the field starts every supported action ON. The separate
`auto_rules` switch accepts rules from registered clients and defaults to
false. The policy’s rating and wearer requirements still apply.

**Add a temporary rule.** Suppose a festival mod wants a guest to wear a
badge when someone hugs them. Check that `get_version` returns
`features.participant_auto_rules == 1`. Register the capability once on
your [SDK client](../sdk/README.md) and wait for a successful reply. If
you already registered `attachments`, you can skip this registration.
Re-registering clears existing rules and other effects.

```lua
client:request(owner, nextId(), "register_integration", {
    capabilities = {"participant_auto_rules"},
})
```

Call these handlers when a guest arrives and leaves. Pass the current
native owner for the same client and the guest’s decimal Zoi ID as a string.
Here `nextId()` supplies a fresh request ID for each operation.

```lua
local function arrive(owner, zoiId)
    client:request(owner, nextId(), "set_participant_auto_rule", {
        policy_id = "festival.badge", rule_id = "guest." .. zoiId,
        wearer_id = zoiId, actions = {"hug"}, mode = "on", priority = 100,
        flags = {"festival.guest"},
    })
end

local function leave(owner, zoiId)
    client:request(owner, nextId(), "remove_participant_auto_rule", {
        policy_id = "festival.badge", rule_id = "guest." .. zoiId,
    })
end
```

Use `participant_id` in place of `wearer_id` if either Zoi’s attendance
should turn the badge on for the hug’s target. To limit the rule to one
pair in one session, supply `wearer_id`, `partner_id` and `session_id`.

| Set request field | Meaning |
| --- | --- |
| `policy_id`, `rule_id` | Required identifiers. An integration owns up to 256 rules per policy. Reusing the same rule ID on that integration replaces its entire definition. |
| `mode`, `priority` | Required `"on"` or `"off"` and integer 1–1000. The highest matching priority wins. |
| `actions` | Optional list of 1–32 distinct supported actions. Omit to match every supported action. |
| `wearer_id`, `partner_id`, `participant_id` | Optional positive decimal strings. The first two refer to directed roles. The third matches either side. All supplied filters must match. |
| `session_id` | Optional live session. Any named Zois must belong to it. Omit to cover current and future sessions. |
| `flags` | Optional list of 1–16 distinct identifiers for cooperating add-ons. Use namespaced IDs. |

Policy IDs, rule IDs, action keys and flags start with a lowercase letter
and can contain up to 96 characters. The remaining characters can be
lowercase letters, digits, dots, underscores or hyphens. Wearer and partner
must be different Zois. Supplying an either-side filter for a third Zoi is
invalid.

**Resolve competing rules.** A matching rule takes precedence over a
[pair default](#suggest-a-pairs-automatic-default) and the pack default.
Manual choices and explicit agreements still apply within their scopes.
SceneZOI ranks matching rules separately for each wearer, partner and action.

1. Compare priority first. A higher number wins even if the rule is broader.
2. Count one point for a session filter, one per distinct Zoi and one for
   limiting the action list to a proper subset. More points win.
3. If tied, prefer a rule with no either-side filter, then fewer actions,
   then ON. Compare add-on IDs and finally rule IDs in ascending order.
   Redundant Zoi filters count only once. A fixed wearer and a different
   either-side Zoi count as a directed pair.

For example, a priority 200 OFF rule for the whole festival beats the
guest’s priority 100 ON rule. Removing it restores the guest’s rule.
A wearer with multiple simultaneous AUTO contacts uses ON if any requires
it. The existing [group agreement rules](#delegate-a-policy-change) still apply.

**Read the result.** Both requests return
`{applied=true, changed=boolean, rule_id=...}` on success. Setting an
identical rule or removing an absent rule returns `changed=false`. Removing
a rule takes only `policy_id` and `rule_id` and affects only your registration.
A missing policy or one with rules disabled returns
`participant_policy_unavailable`. A missing registration or capability
returns `capability_not_granted`.

After a rule changes, the host reevaluates affected sessions, including
background sessions, at the next safe playback update.
It emits `appearance_changed` when the effective state or predictions change.
Several updates can produce one event. A pending mesh swap keeps the prior
decision in playing events. **For gameplay outcomes, read the wearer’s
`on` value from the event that describes the action.** An automatic update
creates no player click or agreement.

An opted-in policy reports `auto_rules=true`. Its wearer row can also
include `auto_by_partner[partnerId][action]`, even during a lead-in or
under a manual choice. This entry predicts the registered rule or pack
default for that contact. It excludes manual choices, agreements and pair
defaults. Two-Zoi sessions include every supported action. Groups include
matching rules for current partners and flagged entries for any partner.
Treat a missing entry as unknown.

```lua
local function badgeState(event, wearerId, partnerId)
    local policy = (event.participant_policies or {})["festival.badge"]
    local wearer = policy and policy.participants[wearerId]
    if not wearer then return nil end
    local actions = (wearer.auto_by_partner or {})[partnerId]
    local hug = actions and actions.hug
    if not hug then return wearer.on end
    local guest = (hug.flags or {})["festival.guest"] == true
    return wearer.on, hug.on, guest
end
```

The helper returns the current state, the prediction for a hug and the
guest flag. Missing values are `nil`. The winning rule supplies `addon_id`
and `rule_id`. The guest flag from the ON rule stays true even while the
higher priority OFF rule wins. SceneZOI combines flags from **all**
matching rules. The cooperating mods define their meaning.
A prediction change can advance the wearer’s `policy_revision` even if
`on` stays the same. Recheck the latest revision before submitting a
[delegated decision](#delegate-a-policy-change).

**Clean up.** Session end discards rules scoped to that session.
`release_overrides` clears only the caller’s session-specific rules for
that session. Broader rules remain until removed or the integration ends.
Releasing, replacing or losing a registration discards all its rules.
Recreate applicable rules after reconnecting.

[Integration lifetime](addon-controls.md#cooperation-between-independent-add-ons) ·
[Barrier Protection examples](https://github.com/acepleiades/SceneZOI-Barrier-Protection/blob/main/docs/auto-rules.md)

#### Delegate a policy change

On hosts with `features.participant_policy_delegation`, a policy owner can list
up to 16 add-on IDs in the declaration's optional `delegates` array. The same
list appears in `participant_policies[policy_id].delegates`. A delegate must
register the `attachments` capability and can request `on` or `off`, which pins
that wearer's mode for the session. The owner retains all three modes and
ownership of policy controls. Packages that declare `delegates` require a host
that supports the field.

A delegate uses `set_participant_policy` with the usual session, policy, wearer
and mode, plus these values from the same playing snapshot.

| Request field | Snapshot value |
| --- | --- |
| `expected_revision` | The session's `revision`. |
| `expected_policy_revision` | The wearer's `policy_revision`. |
| `expected_on` | The wearer's `on`. |
| `expected_auto` | The wearer's `auto`. |

`participant_policy_conflict` means one of those values has changed since the
snapshot. Read the fresh state and reevaluate before sending a new request. A
pending swap or appearance refresh blocks another delegate change with
`session_not_ready`. The policy owner's control for the same wearer can
replace an in-flight delegated mesh swap before it commits.

A successful request can return `phase = "pending"` until the attachment is
ready. Wait for the playing snapshot of the same session and node to show the
requested `on` and `change = {addon_id, request_id}` on that wearer. Use a
request ID unique within your integration. The receipt identifies a committed
delegate change. An owner change clears it, including an owner reasserting the
same value. An automatic mode change advances the wearer’s revision and can
clear that receipt. A change to AUTO predictions alone preserves the
agreement. Discard pending requests on navigation or session end.

If `features.participant_policy_action_scope == 1`, a delegate can add
`scope = {action = "<registered policy action>", other_id = "<participant ID>"}`.
The same scope is visible on the wearer's row after commit. The decision
applies only when the wearer and the named participant match the policy
action's directed roles. If the current node lacks that action, uses a
different partner, or has a competing action for the same wearer, the
policy resolves normally for that node. This lets an add-on agree on a
change during a lead-in while preserving the current action's policy.
Check the exact receipt and scope for that agreement, then read `auto`
and `on` on the destination's playing snapshot for the effective state.
The owner can replace the scope with its ordinary controls.

If `features.participant_policy_pair_scope == 1`, a delegate can use
`scope = {other_id = "<participant ID>"}` to record a choice for that wearer
and partner across the session. The host looks up the wearer's role for
each registered policy action. A pair choice can therefore follow the same
Zois between scenes even when the wearer changes from the acting role to the
receiving role.

A second partner can have a separate choice. When the wearer has several
simultaneous policy contacts, every contact must have an identifiable partner
with the same stored mode. A missing binding, missing agreement, or conflicting
mode leaves the wearer on AUTO for that node. With `player_scope`, a
matching two-Zoi lead-in can also use a stored choice for the pair.

The wearer's `pair_scopes[other_id] = {mode, change = {addon_id, request_id}}`
contains the committed decision and receipt, including while the pair is
dormant. `active_pair_scopes[other_id] == true` marks each pair whose decision
currently applies. Read `on` and `auto` from the relevant playing event for
the effective value. Another pair-scoped write adds or updates one partner's
choice. An ordinary owner write clears the wearer's explicit pair choices.

#### Suggest a pair's automatic default

On hosts with `features.participant_policy_pair_default == 1`, an authorized
delegate can send `scope = {other_id = "<participant ID>", default = true}`
and `mode = "on"` or `"off"`. Supply the same four expected values as an
explicit delegate write. A default can be set from the first playing
snapshot with a wearer row, even while the policy controls are hidden.
Apply it during a lead-in so the next matching scene starts with the
desired state.

SceneZOI checks the manual wearer mode and explicit scope choices first.
It uses a pair default when the wearer is on AUTO, the scene binds the two
Zois in a policy action and no [registered AUTO rule](#customize-auto)
matches that contact. If concurrent contacts disagree or any contact lacks a
compatible choice, SceneZOI resolves AUTO using registered rules and pack
defaults. An owner’s participant-wide ON or OFF holds until AUTO is selected
again.

Check `pair_defaults[other_id] = {mode, change = {addon_id, request_id}}`
for a committed receipt. `active_pair_defaults[other_id] == true` indicates
that the default currently applies. A mode supplied entirely by defaults
keeps `auto = true`, with `on` reporting the effective value. When a write
leaves the effective state unchanged, the existing policy revision and
explicit change receipt stay in effect. Defaults last until the session ends.

Each participant can also carry `autonomy_at_entry` on session snapshots.
This is the native resolved autonomy toggle sampled before SceneZOI
suspends native interactions for playback. It is fixed for that session.
Use the participant's current native options for other eligibility checks.
If the field is absent, there is no pre-scene reading for that participant.

**SceneZOI Barrier Protection** is a working example of this contract.
Start with the policy and pack manifest, then follow the variant and Lua
controls that use it. SceneZOI Pregnancy reads the committed policy on
completion events and uses an explicitly authorized delegated change when
the pair confirms an agreement.
[Barrier Protection source tour](../examples/addon/README.md#scenezoi-barrier-protection) ·
[Pregnancy source tour](../examples/addon/README.md#scenezoi-pregnancy)
