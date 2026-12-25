# Scene runtime contracts

Read the part of this page that covers the lifecycle or resource you are
changing. See the [source map](architecture.md) for entry points.

## Ownership

| Owner | Responsibility |
| --- | --- |
| Runtime | Entry, preparation, requests, retries, watchdogs, navigation and Exit coordination |
| Session | Fixed participants/roles, original restoration snapshots, anchor/furniture context, speed and session lifetime |
| Binding | Explicit distinct Zoi-to-role assignments, actual appearance-body compatibility and independent control identity |
| Catalog | Validated native scene declarations, cross-pack links and asset loading before mutation |
| Playback / Clock | Owned montage bindings and one shared sampled animation clock on existing game instances |
| FirstPerson | Temporary camera, viewer-specific mesh exclusions, look input and indoor wall view for the controlled participant |
| HoverOutline | Outline width and cursor name opacity while a participant has focus |
| Subsystems | Optional node engines, explicitly retained session resources and independent retryable cleanup |
| Events | Deferred copied snapshots, isolated observers and best-effort native client notifications |
| UI | Acknowledged state and absolute session/revision-scoped requests, not restoration or animation ownership |
| B2 participant/furniture leases | Task interruption, original autonomy/inheritance, collision/position restoration and exclusive furniture reservation |

Playback keeps the game's animation instance and retires the montages SceneZOI
owns. While a participant is in a scene, the simulation checks interruptible
native montages before task cancellation and at short intervals during playback.
The client resolves each candidate to the game's animation declaration. Dedicated
upper-body layers, declared hand activity, and an interaction's explicit
self-targeted `PlayAnim` action identify task montages. The client cuts the
identified montage and the simulation stops the matching motion. Ordinary
postures can share a slot with task montages, so the slot alone is insufficient.
Leave Smart Zoi untouched. Membership and named-role assignments remain fixed
until Exit. Debug start supports one to three Zois with compatible authored roles,
including repeated body types. The bundled neutral library includes two solo
standing hubs and five male/female paired hubs (standing, single bed,
queen bed, sofa and shower booth). All seven declare `body_age: "Adult"`.

B2 checks each role's declared body age and growth stages during preparation,
again before the first commit and before reporting ready. For a group,
each participant checks inZOI’s `IsLovable` against every other participant.
A failed or unavailable result rejects a Suggestive or Explicit entry, including
a direct transition into one. A General entry can report ready with that
result, which filters later navigation. See the [simulation checks](../modkit/SceneZOI_93C44199/workspace/lua/B2/Zoi/SceneZOI.lua)
and [readiness regressions](../tests/support/participant-eligibility.lua).

The B1 actor registry maps each Zoi ID to its latest registered native actor.
An ending object removes that entry only if it still owns it; late or repeated
cleanup cannot erase a replacement object with the same ID. Unloading an actual
session participant still requests normal cleanup even if the registry now
contains a replacement. See [actor registration regressions](../tests/actor-registration.lua).

B2 leases disable autonomy before interruption, clear native waiting queues before cancelling current work, and wait for two idle callbacks before preparation. Cancellation is keyed by current queue identity, so a successor/new task is independently interrupted without repeatedly cancelling the same asynchronous exit. Task checks continue after readiness. Exit/failure/expiry restores the original autonomy value and inheritance through the existing retryable cleanup. Waiting tasks are cancelled, not serialized or replayed; there is no established supported queue-pause contract.

## Save and load ownership

Autosave is a global settings lease separate from the per-save participant journal. Only the session containing the controlled Zoi can suspend autosave. The lease transfers when control moves between sessions and restores the setting when control leaves all sessions. Initial acquisition reads the native autosave flag and persists `autosave_lease` before suspending an originally enabled setting. The native path writes the flag and saves settings without a full settings reapply. The existing CLI path remains a fallback for environments that lack the reflected setting. Normal/error completion and mod unload restore that owned enabled flag. Failed restores retry independently while idle and block new acquisition; boot recovers an outstanding persisted lease after an interrupted runtime. The interval and an originally disabled setting are never written. A released record cannot override later user preferences. The existing SDK provider remains active for manual saves and forced autosaves.

SceneZOI uses the supported UI SDK SaveState channel (`wf.state.scenezoiSaveJournal`). Each B2 participant first offers a primitive original-state record without taking ownership. B1 publishes a complete roster plus optional furniture owner/ID; the live controls view caches it and acknowledges that exact client/sequence/token before B1 can reserve furniture or commit participant autonomy/task/collision changes. Navigation and appearance edits never replace this entry record.

The synchronous SDK save provider requests Exit for every active session with reason `saving` and returns the cached multi-session journal. The game can serialize some participant state before Exit finishes, so recovery relies on the journal captured at entry. During Save As, B2 can call `on_savegame` without a live Zoi. The callback returns an empty table and marks the lease for release. The next live update or host release restores the participant, allowing a native get-up to finish first. A successful participant release due to saving reports `saving` even if B2 replies before B1 sees the SDK request.

B1 indexes each incoming journal once, publishes the recovery snapshot and then acknowledges the load. A failed publication retries with the latest records. A failed acknowledgement retries separately so an already restored participant stays released. The same publication retry applies after the final session exits. A `save_bridge_retry` entry in the scene history identifies the affected key.

On SDK load delivery, controls block entry and submit the journal to B1. B2 restores each original collision/autonomy value and inheritance, position/rotation and mesh-merge flags, restores a suppressed grip when the same object is still held, removes only SceneZOI's exact temporary costume while preserving other outfit layers, puts back a work uniform if an older recovery record confirms it was borrowed, and removes Restricted occupancy only for the recorded furniture owner on the recorded object. Participant and furniture acknowledgements are independent; retries retain unfinished work and skip acknowledged owners. Unresolved records carry over in later saves until their resources are confirmed released or restored. Adding a new session preserves older records. The new session waits for the UI to acknowledge a readable journal before committing participant or furniture changes. Entries that overlap unrecovered resources are refused. No scene, interaction queue, attachment or animation is resumed.

This recovery requires SceneZOI to remain enabled on load. Exit, finish cleanup and save outside scene mode before removal. It does not retroactively repair saves made by older builds that lack a journal, and is not a claim about unrelated save-file corruption.

The B2 `release_owner` callback can receive a saved table during loading.
It requires a live owner with a positive entity ID matching the reservation
before releasing any slots. Journal recovery uses `restore_saved` separately.
See [furniture lease tests](../tests/furniture-lease.lua).

## Time and navigation

Animation advances by unscaled host delta × effective native game time scale × selected scene speed, during normal playback. A procedural completion response supplies its own
rate from the authored 1× baseline, while native game time still drives
the response and the session keeps its selected speed. Speeds are 0.50, 1.00, 1.50 and 2.00, default 1.00. Native pause freezes animation. Speed survives navigation and resets for a new session. Preparation holds do not accrue catch-up time. Heartbeats, Exit and cleanup remain independent of animation time.

Task progress, decay, expression playback and audio scheduling follow the game
clock independently of the scene speed selector. Positive native slow motion
retains normal audio rate. [Facial blends and holds](expressions.md#engine-and-lifecycle)
also ignore procedural body slowdowns. See [tasks](scene-tasks.md),
[voices](voices.md) and [SFX](sfx.md).

Navigation validates/loads the destination before changing the outgoing pose. Existing zero-rate owned montages hold their shared sample through participant acknowledgements, resolved appearance, attachment readiness and arriving preparation. Revisions/counters reject stale work. At readiness, synchronized tracks switch together; original session snapshots are never recaptured. Target load failure leaves the current node intact; mutation/preparation failure requests normal cleanup.

Loops and [one-shot transitions](transitions.md) are supported. Transition nodes clamp at the final pose, lock manual navigation, freeze all tasks/decay and hand off to a declared compatible destination. Speed and Exit remain usable. No automatic transition choreography is invented.

## Outfits and appearance

Set `"preserve_swimwear": true` alongside `remove_slots` in an individual
role's `outfits` entry to skip recognized swimwear in those slots. It defaults
to false. The check uses the garment itself, so an ordinary shirt in a
Swimwear outfit can still come off. The flag never equips a swimsuit or
restores clothing removed earlier. See the [shower example](furniture.md#shower-booths).

Each participant lease captures original garment/accessory descriptions and ownership once. Automatic remove_slots directives accumulate in SceneZOI's sparse Script layer; omitted directives retain current state. A game work outfit (Job costume tag, newest Script layer) can be borrowed
and restored on Exit. Several outfits can share the Script reason. SceneZOI
removes only the costume ID it applied, preserving other Script layers. Manual
controls toggle the starting outfit and preserve original materials, transforms
and accessory data. Configured underwear gets its own control at entry, even
under trousers. When outerwear hides the resolved slot, SceneZOI captures the
garment from the starting outfit using the native order of its active layers.
A later node's explicit removal can override a manual restore. Exit removes
SceneZOI's layer and restores the outfit.

During preparation, an unchanged request can still have a different native
result. If the scene layer disappeared or a removed garment returned, B2
rebuilds only its own layer once per node revision and wardrobe state.
Normalized base underwear is exempt. Retrying the same node respects manual
edits. The `outfit_recovery` record in `scene_history.cfg` identifies the
participant and reason, with the first conflicting slot and garment IDs
when available.

If a garment persists after the repair, a conditional `when_undressed`
attachment with a body profile can prepare hidden when the live garment
matches B2's current result and the profile confirms coverage. Required
attachments, unconfirmed garments and uncovered regions still wait.

Requests, resolved appearance and session-entry originals are distinct. B2 acknowledges the game's resolved garment results, including native underwear normalization. B1 waits for those results, a stable game instance and optional material/body readiness. Outfit edits hold the current pose/time, then resume without restarting the node. Counters/revisions prevent stale acknowledgements; Exit discards pending UI retries and releases the original state through independent cleanup.

Coverage attachments are declared by content through coverage_attachment, body_profile and material_profile. Resolved garment coverage controls conditional attachments at entry, after manual outfit edits and during playback. If coverage changes after entry, the existing attachment updates its visibility at the same playback position. Scene transitions keep the outgoing visibility until the incoming appearance is ready. The shared male profile also reads the resolved underwear mesh's native covering regions. This handles underwear that covers the attachment while leaving its body-region mask clear. Custom profiles use their declared coverage bits. The retired attachment_extensions authoring field is rejected.

The shared male profile also treats worn swim bottoms and full swimsuits
as coverage, even when the game reports no covered regions. This applies
in every scene, independently of `preserve_swimwear`. A swim top alone
leaves the lower body unchanged.

Unmerged native bodies retain all 32 region sections. `ClothingCoverage` mirrors
the game's resolved `BodyFlags` mask before attachment guards run, including the
native whole-body exception. For covering male underwear or swim bottoms, the guard also masks
the crotch when the resolved garment leaves that bit clear. The shared coverage
patch follows the same resolved outfit. The guard maps native source slots
to the rendered body by slot name across every LOD. Clothing removal releases only owned masks; native
and other owners' hidden sections stay hidden. Body swaps recover the underlying
visibility before reapplying clothing and attachment masks in the same tick.
An unsupported or still-merged layout must never be treated as one editable body
region. Preparation waits for the native layout; incompatible optional body
variants fall back to a valid body with a diagnostic.

Retained attachments keep independent owner/component/material/body snapshots across navigation. Their tracks share the participant clock; unrelated non-covering edits can preserve visible playback through readiness. Covering or unknown edits retain hide-before-ready. Mesh rebuilds reassert required layout without recapturing originals. Parent native structs remain alive while borrowed fields are read. Missing readiness and partial cleanup must remain retryable.

Incoming attachment clips are resolved again by asset path immediately before
the component takes native ownership. A Lua reference alone cannot keep the
preflight asset alive through an appearance rebuild. The new asset's type and
duration are checked before changing the retained outgoing clip. A failed
handoff records `attachment_animation_failed` in the existing scene history,
including the attachment, participant, path and native operation, then follows
ordinary cleanup rather than reporting a successful switch.

Body variants change the existing B1 mesh component after native clothing has
settled. They keep the same Skeleton asset and animation instance. Neither B1
nor B2 receives a custom mesh in its saved body description. An invisible owned
component retains the current native mesh and skin materials: Lua references
alone cannot keep generated Unreal assets alive for restoration. Clothing
rebuilds replace that baseline; selected meshes are never captured as native.
Exit restores the latest native body and independently retries keeper cleanup.

The participant lease requests unmerged rendering only after the save-journal
acknowledgement. A changed merge request must send a native appearance refresh
even when the scene changes no clothing. Per-Zoi variant choices are session
state. Appearance edits hold the current pose and preserve clocks, tasks and
ongoing completion responses. Resolve a single body-region owner before loading
attachments, including retained resources. An integration may lease a compatible
variant in any session permitted by the integration contract. A lease with
`replace_existing = true` is eligible only when the resolved choice before
integration leases supplies a compatible attachment for that slot. Resolve this
again at navigation and appearance changes. Preserve the ordinary selection and
native visibility whenever the leased variant cannot become ready.
[Appearance variants](appearance-variants.md)

## Events and UI lifecycle

SceneZOI.Events.subscribe(name, callback) and unsubscribe(handle) operate within the framework B1 dispatcher; wildcard subscription observes all events. Each observer receives an independent plain snapshot. Deferred delivery retains queued notifications beyond the flush budget rather than discarding them. Independent add-ons receive copied lifecycle/task/routing events through the JSON SceneZOI.API.Event contract. The obsolete packed client bridge is removed; no durable cross-host replay is promised.

Separate session-scoped mailboxes carry navigation, speed, outfits, personality, Exit and heartbeat. Absolute requests, monotonic counters and node revisions prevent duplicates or stale work from changing a newer session. A separate preloaded launcher and persistent controls receiver retain host-generation readiness. The [participant picker](addons.md#choosing-participants) shares the controls view and keeps its own selection until confirmation. Debug start reads native group membership and never requests a departure. The existing `open_partner_picker` operation still uses the native window. The Hide tab preserves heartbeat; modal native blocking gates presentation/input without treating ordinary pause as modality.

The add-on action dock is positioned after the rightmost visible pane in Scene
Mode. It shares focus, visibility and input gating with the layout while
scrolling independently. Clicks are checked against the current session, node
revision, action ticket, rating and input state. SceneZOI handles policy-bound
actions and dispatches click events for add-on-managed actions to the owning
integration. Clearing or releasing the owner removes its actions. Successful
compatible in-place swaps commit the policy and presentation together. Events
published while the swap is pending carry the previously committed value.
[Scene Mode panel actions](addon-controls.md#scene-mode-panel-actions)

## Add-on sessions and restrictions

Independent B2 mods use native JSON messages through the versioned SDK. Acceptance
queues startup. SceneZOI leaves native group membership untouched in
foreground and background sessions, including mixed rosters. Add-ons
can [require a shared group or an ungrouped roster](addons.md#keep-a-shared-gameplay-group)
as a startup condition. If the condition fails, SceneZOI rejects the start
and leaves the current membership in place. Every start still requires UI
save-journal acknowledgement, technical eligibility and preparation.
Fixed participant roles, save protection and
normal cleanup retain the same owners as manual sessions. Only the creating
add-on/client owns navigation and `stop_session`; a registered integration with
interruption rights may request ordinary Exit through `request_stop`. The player
retains Exit.

One shared predicate handles metadata queries, random selection and session-owned
restrictions. The backend enforces restrictions for direct/UI navigation, automatic
transition chains and task-completion destinations, and publishes filtered controls.
The panel, `get_navigation` and the automatic planner share destination checks
within one session. The first lookup checks the full transition chain. A change
to the catalog, session restrictions, pair verdict or relevant participant
traits invalidates the affected results. The panel checks for trait changes
on its regular heartbeat when a route uses `growth_steps`. Each move gets a
fresh eligibility check before playback changes. See the
[navigation regressions](../tests/pair-eligibility-routes.lua).

The highest recognized action rating determines the scene rating. Unclassified
scenes cannot match an explicit rating filter. [Supported holds](scene-metadata.md#holding-a-body-region)
guide optional hand placement during playback. Metadata alone makes no
gameplay or consent decisions and cannot detect rendered content.

## Tests for lifecycle changes

Start with [actor registration](../tests/actor-registration.lua),
[participant tasks](../tests/participant-tasks.lua), [save recovery](../tests/save-bridge.lua),
and [furniture leases](../tests/furniture-lease.lua), depending on the change.
Check that Exit restores movement and furniture use in game. See
[release checks](validation/README.md) for the difference between fixture,
native and playback checks.

## Control focus and duplicate entry

While the controlled Zoi participates in a session, SceneZOI hides the native world hover outline and the name next to the cursor, including when the cursor is already over an object on entry. You can still click furniture or Zois to open their usual interaction menus. Switching control to a nonparticipant or leaving the session restores the previous outline width and name opacity. This applies in the normal camera and in first person, even when the SceneZOI panel is hidden.

Actual B1 controller identity, not the participant's captured entry-control trait, selects the focused session. The panel, task tray, input and autosave suspension follow that session. Changing control alone leaves the session running. If inZOI unloads a participant or the furniture during playback, the panel closes quietly. Session events and diagnostics retain the stop reason, and the recovery journal tracks unconfirmed releases. NPC-only picker starts and add-on background sessions have bounded lifetimes. Closed-panel input uses a currently registered world-context actor. A failed or missing controller lookup is not treated as a switch.

Busy entry is a native toast and rejection, including stale launcher/native/runtime requests. The active session's status mailbox is preserved; duplicate rejected commands do not repeatedly toast. Optional toast failures cannot end the existing session. last_stop records the initiating reason, last_exit records final and initiating results, and controller_range retains the latest bounded distance/readiness diagnostic. An older last_error is not evidence of a new failure.

## First-person camera

The `first_person` request identifies a session token, the controlled Zoi,
a rising serial number and the desired state. The panel reads the viewer,
state and acknowledgement from `playback_state`. Entry requires a running,
interactive scene in the overhead or shoulder camera. Pause and native
input blockers suspend panning.

The camera sits between the animated eye sockets and follows the facial
root. Look input rotates only this camera. Its 1 cm near clipping plane
applies only to this view. SceneZOI excludes the viewer’s head, hair and
facial hair from the view while retaining shadows for visible parts. A
camera-owned mesh shows the collar when it belongs to the hidden face.
Use the viewer's equipped head asset and live materials. Resolve an attached
appearance slot first, then the actor's Head component. If both are missing
or hidden, require a unique visible face with eye sockets and a matching
merged mesh or skin slot. Facial hair can have the same bones. Leave the
body and any separate visible Neck component in place. Skip the copy for
a separate neck or a face without neck bones.

Use the viewer's appearance components for glasses, earrings, masks, hair
accessories, piercings and separate hat meshes. Printed items can span
multiple sockets, so exclude only the pieces on the head or face. Leave
the combined outfit, body and other actors alone. Reconcile replacements
and removals during playback. Restore only exclusions and shadow flags
owned by this view. The outfit inventory never changes on camera entry.

The hidden head drives both the eye sockets and the display mesh. Keep its bones
updating even when offscreen. Recheck the tick policy during playback since
navigation or clothing changes can reset it on the same component. When an
outfit replaces the head, release the old component and follow the new one.
First person and fixed facial poses share this policy. The last user of the
head restores its prior setting.

Evaluate the display mesh in `TG_PostUpdateWork` so it consumes the pose
that B1 copied this frame. Keep its transform aligned with the source.
Clear the old skinned asset before binding a different one, since two
different skeletons can have the same bone count.

The display copy can independently stop accepting pose updates. Verify
the skull scale written to the copy, even if the component still ticks.
Keep the old collar visible until a hidden replacement has evaluated with
the skull collapsed. Discard a pending replacement if the head, asset or
visibility changes. A still pose, a pause or a loop boundary alone must
never trigger a replacement.

Switching viewer or session, losing the camera target or ending the session
releases the camera and its look input block. Restore the previous target only
while SceneZOI still owns the view. Restore the wall setting when the same HUD
returns and still shows the raised walls. Preserve a different wall setting
chosen by the player. [Camera tests](../tests/first-person.lua)

## Overhead presentation

SceneVisuals owns temporary hidden flags only on the fixed scene roster's selected-marker components. Outside-roster markers remain under ordinary game control. It does not deactivate native effects, replace assets or change global cheats/settings. New/replaced objects are covered; initial flags are preserved. Exit/error/mod unload restore independently, with failed cleanup retried while idle and positive invalidity retiring released objects. Optional presentation errors cannot abort gameplay/participant cleanup. Another owner changing a value after our final write wins over snapshot restoration. Retain `tests/scene-visuals.lua`; native rendered acceptance is separate.

While the controlled Zoi belongs to a session, SceneZOI temporarily hides native thought icons for everyone, including bystanders. The game exposes a separate pool of thought widgets without the thinking Zoi's ID. A portrait can show another Zoi. The existing focus check covers both active and pooled icons and leaves speech widgets and native icon lifetimes alone. Switching to a Zoi outside a session, exiting, saving or unloading restores the previous opacity. Background sessions alone have no effect. See `tests/thought-icons.lua`.

## Actor registration

A bound Zoi can initially have native Invalid ID (`-1`). Do not index that shared
sentinel: retry its registration until a valid ID is available, then stop retrying.
Retain the ID that was registered for teardown, since the native actor may have
already reset it. An ending actor removes only its own entry; actual session
participant-unload cleanup remains independent. See the
[callback regressions](../tests/actor-registration.lua).
