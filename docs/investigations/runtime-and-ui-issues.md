# Troubleshooting the runtime

Ask for the [`scenezoi_runtime` folder](../playing.md#report-a-problem). Start
with `release_version.cfg`, then find the session in `scene_history*.cfg`.
Use the run/session and timestamps to match observations. Take note of which
packs contributed definitions and which add-ons called the API. The diagnostics
capture those observations from SceneZOI's point of view. Confirm which mods
were enabled with the player.

| Symptom | Where to look |
| --- | --- |
| The eye does nothing or the view switches back | Check the [entry conditions](../playing.md#first-person-view), viewer and camera state in `playback_state.cfg`. Look for `first_person_started` and `first_person_view_changed` in the scene history. The latter records a different camera taking over. |
| A face appears inside the camera after changing clothes | Record the viewer, scene, outfit and whether navigation or the outfit menu triggered the change. Check the replacement head and hair in [FirstPerson](../../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/FirstPerson.lua). Compare looking down at the viewer’s collar with looking at another Zoi close up. [Camera contract](../tier1-contracts.md#first-person-camera) |
| The collar freezes or a gap opens at the chest in first person | Compare the equipped head asset and materials with the camera copy. Check the upper spine and clavicles on the body, hidden head and copy across several loops, especially lying sideways. If the hidden head stops following the body, check [HeadTick](../../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/HeadTick.lua). If a gap opens as the animation changes direction, check that the copy still evaluates in `TG_PostUpdateWork`. If the copy freezes, look for `first_person_neck_recovered` in `scene_history.cfg`. It records a completed replacement after the copy stopped accepting bone writes. |
| A protection question never appears | SceneZOI records the session. For the decision itself, ask privately for `SceneZOIPregnancy_77FD0233/pregnancy_runtime/history.cfg` under `Documents\inZOI\Mods\InGame` from Pregnancy 1.0.2 or newer. Match the session ID with the [Pregnancy report](https://github.com/acepleiades/SceneZOI-Pregnancy/blob/main/docs/development.md#investigate-a-missing-protection-prompt). |
| Two meshes for male genitals, or the body's own genitals still visible | Compare `appearance_resolved` with `attachment_coverage_ready`. The first identifies the selected slot, mesh and profile; the second confirms the replacement's hidden body section and LOD count after its patch is ready. An ordinary `add_attachment` prop does not claim that region or remove another replacement. [Replacement declarations](../appearance-variants.md#my-replacement-appears-beside-the-bodys-original-male-genitals) |
| A protection toggle pauses playback or briefly exposes the base body | Check `attachment_mesh_swapped` for the prewarmed commit and its host elapsed time. `attachment_mesh_swap_fallback` identifies why the compatible swap could not run. During navigation between compatible attachments, the existing coverage stays in place while the incoming mesh prepares. |
| Clicking works after first-person Exit, but keyboard controls appear dead | Start Solo Idle from the overhead view. Toggle the eye, switch Zois and return, then Exit with the eye on. Hold a movement key and check for steady movement, rotate the camera with the mouse, and open the native Game Menu with Esc. Repeat without the eye as a control. A restored view target and an input-restoration acknowledgement alone do not establish that keyboard shortcuts work. [First-person regression](../../tests/first-person.lua) |
| Scene controls stop responding while the game clock is paused | Check `panel_state.clock_paused` and the native scale in `playback_state`. Scene Mode deliberately locks input at scale 0; resume with the game's clock controls. Heartbeats and cleanup continue. [Playing](../playing.md) |
| Start is missing, or the picker never opens | Check launcher/host readiness and the Zoi registry. A missing native cfg key can fail the first handshake. A Lua reload needs a fresh acknowledgement, even if the UI stayed loaded. [Hot-update checks](../development.md#hot-update-readiness) · [Launcher test](../../tests/demo-entry.cjs) · [Actor registration](../../tests/actor-registration.lua) |
| The picker accepts the selection but the scene panel never opens | Follow the same `picker_id` in `scene_history.cfg` from `picker_selected` to `start_requested` or `start_rejected`. For debug selections including the viewer, `interaction_bag_id` and `queue_id` describe their native action at confirmation. A `picker_handoff` entry can show a busy panel, save guard, invalid selection, catalog error, changed control or a failed write. Treat `watching_selection`, `state_read_failed`, `catalog_limited` and `possession_limited` as interim reports. The UI retries rate-limited catalog and control reads up to three times while the host and request still match. It never resends Start. After five journal checks, `start_unobserved` means the UI reported a write without a matching Start. `no_ui_report` means no matching UI status was available. Compare `request_picker_id` and `state_picker_id` to see whether a later selection replaced it. Check for a later Start before concluding the request failed. [Handoff tests](../../tests/picker-handoff.lua) |
| A picker or add-on finds no matching scenes | Read the [match summary](../addons.md#why-a-search-matched-no-scenes) in `scene_history.cfg` for Solo and manual starts or `api_trace.cfg` for add-ons. Check the detected bodies and body ages against the failed role before asking the player to change furniture or reinstall packs. [Matching tests](../../tests/match-diagnostics.lua) |
| A hub opens but a scene button is missing | Compare [role and pair requirements](../group-support.md#which-zois-can-use-this-scene) for the full route, the launcher’s rating filter and any add-on restrictions. Check `get_navigation` in the running session. If a pack is missing, check its version and catalog warnings for [missing optional tracks](../authoring.md#optional-animation-assets). [Route tests](../../tests/pair-eligibility-routes.lua) |
| Confirming the debug picker shows inZOI's group tutorial instead of starting the scene | After a live mod update, check whether `selection_state.cfg` reports `cancelled` while the selected Zois have just formed a gameplay group. Finish any active sessions, reload both Lua environments, and retry the same pair. On a three-seat sofa, the next step is choosing seats. [Hot-update checks](../development.md#hot-update-readiness) |
| Preparation times out, including after Back | Read participant readiness and Exit entries in the same session. Check each wait sample's age and its simulation counters. Valid host retries advance committed, unready participants through the same policy, task-idle and overlay checks, including when native entity ticks are delayed. Both initial acquisition and later handoffs require an explicitly disabled local and resolved autonomy policy. The native activity-eligibility query can remain true with that policy off. [Participant regression](../../tests/participant-tasks.lua) |
| Session interrupted (diagnostic code `interrupted`) | Find `participant_release` before the session end. It identifies the Zoi, preparation or playback phase, and why the simulation released the participant. If the reason is a participant error, check `simulation_diagnostic` for the native failure. [Release tests](../../tests/session-unload.lua) |
| The actor is stuck or a bed remains occupied after Exit | Check the original state and restoration acknowledgements. The journal tracks participants and the specific furniture owner separately. Try movement or using the bed after Exit. [Save ownership](../tier1-contracts.md#save-and-load-ownership) · [Furniture leases](../../tests/furniture-lease.lua) |
| Normal play hitches regularly | Check whether anything is rescanning the full native Text table. Pack discovery belongs at B1 startup. [Discovery lifecycle test](../../tests/discovery-lifecycle.lua) |
| A held prop reappears when changing clothing | Appearance may reset visibility or recreate the carried object. Check the same prop during the handoff, playback and Exit. [Appearance tests](../../tests/appearance.lua) · [Native playback tests](../../tests/native.lua) |
| A clothing checkbox is off but the garment remains, or the list shows an old outfit | Compare `wardrobe_ready` entries in `scene_history.cfg`: captured item, enabled state, expected garment, client garment and rendered component. Entry capture happens after native task cleanup and the initial layout refresh, before scene undressing. A visible component can still have hidden material sections; pair the log with a screenshot. Snapshots are recorded on entry and acknowledged clothing changes, not every frame. |
| A session ends after nearby gameplay interrupts a montage | Check whether the owned track was interrupted on the same animation instance. B1 can reacquire it at the shared sample when a native avoidance animation takes the slot. [Native playback tests](../../tests/native.lua) |
| Attachment playback fails with `PlayAnimation` | Find `attachment_animation_failed` before the runtime error. It identifies the declared animation, attachment, participant, handoff stage and any readable native validity observations. Incoming clips are resolved and validated again immediately before native playback takes ownership. A Lua reference alone does not retain an Unreal asset through appearance preparation. [Attachment lifetime regression](../../tests/attachment-animation-lifetime.lua) |
| A face animation disappears during a scene change | Check `expression_animation_failed` for the participant, scene revision, expression context, asset path and whether the failure happened on start or replay. The expression retries while the scene continues. [Expression recovery tests](../../tests/expressions.lua) |
| Auto-mode picks an unexpected scene or runs too long | Read the initiating call in `api_trace.cfg`. Check its restrictions, goals, clock and end policy. An accepted API call only starts the asynchronous entry path. [Autonomous API](../addons.md#autonomous-scenes) · [Plan runtime tests](../../tests/plan-runtime.lua) |

For `participant_release` with `cause=lease_expired`, compare both sides of the
lease. The participant watchdog measures elapsed time since the latest received
renewal with the supported real-time wall clock. A native per-character tick delta can include
time before that renewal; subtracting that whole delta from a fresh lease could
expire it immediately. The watchdog does not use that accumulated delta. The
whole-second clock gets a rounding grace period before the six-second timeout
expires. A backward clock change rebases the deadline and is counted in the
diagnostic; it does not count as a received renewal.

`host_lease_diagnostic` gives each roster member's Prepare and Heartbeat
**send attempts**, the last kind and its age in unscaled host seconds, the
session's last/largest host tick delta, and the route's pending/attached state.
An attached route only confirms receiver installation; it does not prove that a
heartbeat reached or ran on the simulation side. These observations are kept in
memory and written when a participant unexpectedly releases.

`simulation_diagnostic` records the participant's received Prepare/Heartbeat
counts, tick count and accumulated tick time, last/largest delta, timeout and
wall-clock seconds since acquisition and the latest renewal. Missing renewals
despite recent host attempts point toward routing or simulation delivery.
Compare `tick_since_renew` with `elapsed`: a large accumulated delta with much
less actual time since renewal indicates the scheduling mismatch that the
real-time watchdog avoids. These fields narrow the investigation rather than
establish the cause of a reported interruption by themselves. Compare other
roster members and the same session's timestamps before blaming hardware, a
particular native task or another mod.

Preparation wait samples refresh at most once per wall-clock second while the
same phase persists. The timeout includes `seconds_since_report` rather than
presenting an old wait as a current observation. Its nested `simulation` sample
compares received Prepare/Commit/Heartbeat messages with native tick and progress
attempt counts, the age of the latest Commit, the last progress source, native
control identity, local and resolved autonomy observations, and the value last
sent to the autonomy component. Missing optional native reads are omitted; they
are not recorded as false. Compare these with `host_lease_diagnostic` on the preparation timeout to
distinguish a live disagreement from missing delivery or delayed native ticks.

During initial preparation, the host normally resends Commit after each
Prepare retry once the save and furniture barriers are ready. Compare
`commit_received` and `seconds_since_commit` with the other received-message
counts before attributing a wait to missing native ticks. A successful
Prepare-only retry test does not establish why a reported session timed out.

An isolated API audit reproduced an idle NPC whose local and resolved autonomy
were disabled while `IsAutonomyEnable()` still returned true. The game's own
autonomy setter confirmed the disabled policy and left that query true: it
describes activity eligibility, not whether the policy permits autonomous tasks.
The retained diagnostic field `autonomy_effective` is the literal result of that
query; compare `autonomy_resolved`, the local fields and task state to determine
whether SceneZOI has suppressed autonomy.

Notifications use the resolved option after changing or restoring the local value
and inheritance. Preparation requires local false, inheritance off and resolved
false, plus the existing queue cancellation, two stable idle observations and
montage/overlay settling. It no longer waits for activity eligibility to become
false, whether on initial acquisition or a later handoff. During playback the
same policy and queue guard continues to run. No aggregate native state is forced
or overridden, and Exit restores the original local value and inheritance.

The [old issue ledger](https://github.com/acepleiades/SceneZOI/blob/e0cb40d64bb8c313d5c7309c3c5605b231569892/docs/investigations/runtime-and-ui-issues.md)
has earlier reproductions and measurements for regressions that need more history.

## Deferred furniture menu follow-up

Scrolling to the bottom of the double-bed menu can briefly show **(Debug)
SceneZOI manual start** while Debug Start is off. The native list creates rows
as they scroll into view, and SceneZOI currently filters the row after it exists.

- [ ] Test removing only SceneZOI's furniture debug item before the game draws
  its row when Debug Start is off. Use the exact SceneZOI interaction ID so the
  check leaves other mods' entries alone. Avoid overriding shared game functions.

Verify the proposed change in game.

- With Debug Start off, open the double-bed menu and scroll up and down. The
  debug row should stay hidden even as rows scroll into view.
- With Debug Start on, reopen a supported furniture menu and verify the debug
  option appears and opens the picker.
- On the double bed and a sofa, confirm **Have Sex Here** keeps both icons and
  opens its picker. Check that native furniture actions still work.
