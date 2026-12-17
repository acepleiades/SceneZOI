# Scene settings

The cog is the fourth scene tool, after Outfit Management, Personality
Management and the first-person eye. It opens Scene Settings in the same attached panel. Only one of
these panels is open at a time; task-tray ordering, resizing, compact mode,
native-menu blocking and Exit behavior are shared.

Click a number once to select it. Type the new value and press Enter or
move to another field to save. Keep the game clock running while editing.

## Task progress

Female Task Progress Rate and Male Task Progress Rate appear above the volume
controls. Both accept whole percentages from **10 to 500**, default **100**:

- 50% adds progress at half the authored rate.
- 100% preserves the authored rate.
- 200% adds progress at twice the authored rate.
- 10% adds progress at one tenth the authored rate.
- 500% adds progress at five times the authored rate.

The participant's captured **appearance body type** selects the control. Role
names, biological gender, control status and participant order do not select it.
Each participant retains independent progress. These global preferences persist
across scenes, saves and game restarts (`scenezoi_settings`, key `task_rates`),
independently of the existing `audio` preferences. Previously saved task rates
below 10% load at 10%, preserving the other valid settings. Changes affect the next
eligible task update without resetting accumulated progress.

**Effective positive rate = authored rate × player percentage / 100 × combined
add-on rate multiplier.** The player setting affects positive accumulation only;
authored negative rates and omitted-task decay retain their existing rates.
Explicit zero rates still hold. Caps, pause/preparation/transition guards,
completion holds, reset/events and direct API progress edits keep their existing
semantics. An already-ready task can still complete on the next eligible tick
at the minimum player rate; this is a rate control, not a completion hold.

## Audio volume

| Control | Applies to |
| --- | --- |
| Sound Effects | Scene continuous/contact emitters and task-completion sound effects |
| Female Voice Sets | Continuous voices and one-shot responses from sets declared with `body: female` |
| Male Voice Sets | Continuous voices and one-shot responses from sets declared with `body: male` |

Each control accepts whole percentages from **0 to 200**, default **100**. Drag
the slider and release to apply, use arrow keys (Page Up/Down steps by ten;
Home/End selects the limits), or type an exact number and press Enter or leave
the field. Saving starts on release/commit, rather than writing every drag frame.
The controls show loading, saving and storage failures. Preparation, navigation,
a paused game clock and Exit prevent conflicting edits.

These are global player preferences, saved across sessions and game restarts
in SceneZOI's configuration (`scenezoi_settings`, key `audio`). They do not
depend on a particular content pack or selected participant. Other settings and
personality preferences are preserved. They are not restored to 100 on Exit.

The engine receives **authored volume × fade × user percentage / 100**. A change
updates existing owned components, including paused ones, and subsequent sounds.
It does not restart clips, alter pitch, discard a fade or clear an add-on's mute.
Female/male routing follows the selected voice set's declared body, independent
of role, participant order and player control. Authored JSON volume fields keep
their existing 0–1 limits; content authors should balance assets at 100%.

200% is a 2.0 gain multiplier, not a promise of twice the perceived loudness.
Unreal exposes a float [AudioComponent volume multiplier](https://dev.epicgames.com/documentation/unreal-engine/API/Runtime/Engine/UAudioComponent).
The final output also depends on the recording, attenuation and the game's audio
mix; boosting already loud audio can cause distortion or limiting. SceneZOI
changes only its owned components, leaving ordinary game sounds and game-wide
audio/background preferences untouched.

## First Person Camera Sensitivity

Below **Audio Volume**, adjust **Right-click drag** to change how far you
look in [first-person view](playing.md#first-person-view) for the same mouse
movement. At **50%** you turn half as far as at the **100%** default.
At **200%** you turn twice as far, up to the same viewing limits.

The slider and number field accept whole percentages from **25% to 250%**.
The setting applies to both mouse axes. The right stick and the normal game
camera keep their own speeds. Release the slider or confirm the number to
apply the change immediately. SceneZOI saves it for future sessions and
game restarts in `scenezoi_settings/camera.cfg`.

## Hand Placement

Below **First Person Camera Sensitivity**, **Adjust hand placement** is on
by default. In scenes with supported holds, SceneZOI adjusts a nearby hand
to fit the Zoi being held. Turn it off to return to the animated pose. You
can change these settings during a scene. The pack author must declare
[the matching hold](scene-metadata.md#holding-a-body-region) for the
adjustment to apply. Wrist grips always keep their original pose.

| Setting | Default | Range | When it applies |
| --- | --- | --- | --- |
| Base clearance | 3 mm | 0–15 mm | Every adjusted hold, including bare skin and thin fabric |
| Extra clothing clearance | 15 mm | 0–30 mm | Added once where thicker clothing covers the contact area |

The default target over a thick top is **18 mm** from the estimated body
surface. If fingers clip in several outfits, try raising the base by a
millimeter. If hands float only over clothing, lower the extra clearance.
Set either value to zero to remove that allowance. Setting both to zero
keeps hand adjustment active.

SceneZOI estimates coverage from the outfit and recalculates when clothing
changes. Tight layers such as stockings usually need only the base clearance.
The target is approximate. Poses, individual fingers and fabric folds can
still produce small gaps or overlaps. SceneZOI stores all three preferences
in `scenezoi_settings/hand_placement.cfg`.

## Debug manual start

Choose **Solo SceneZOI Session** below **AI Emote** on the controlled Zoi,
then click the cog to open Scene Settings. This launcher allows only `GENERAL` scenes for
the entire session, including navigation. Enable **SceneZOI manual start** under **Debug**
to replace the solo launcher with **(Debug) SceneZOI manual start** on the
controlled Zoi and supported available furniture. Turn the toggle off to restore the solo
launcher. The default is off. The setting persists in `scenezoi_settings` under
`debug_start`.

## Storage location

SceneZOI uses the game's supported `uimod.cfg_load` / `uimod.cfg_save` commands.
They accept a mod ID, section, key and value; they expose no base-directory
override. The game chooses the cfg directory. SceneZOI does not construct an
`InGame` output path or implement a second filesystem backend.

On the tested retail build, the package is installed at
`Documents/inZOI/Mods/SceneZOI_93C44199/`, while cfg output is under
`Documents/inZOI/Mods/InGame/SceneZOI_93C44199/`:

| Subdirectory | Purpose |
| --- | --- |
| `scenezoi_settings/` | Global camera, hand placement, audio, task-rate and debug start preferences |
| `scenezoi_personality/` | Per-Zoi expression preferences |
| `scenezoi_voice/` | Per-Zoi voice preferences |
| `scenezoi_runtime/` | Runtime transport, status and diagnostics |

For an unresponsive or dark panel, share the [runtime folder](playing.md#report-a-problem). `panel_state.cfg` records the native input blocker, pending
read age/status and last received click for the current UI session.
`input_restore.cfg` distinguishes deferred editor/modal focus from completed or
failed restoration. A retained diagnostic snapshot is not a complete event log.

This data directory may exist without a `mod_manifest.json`; it is not another
installed copy. Removing the package alone can leave preferences and diagnostic
state behind. Updates should preserve the data. A completely fresh test must
back up and clear both the package and its separate cfg data while the game is
closed and scene cleanup is complete. See [the developer workflow](development.md#package-location-and-persistent-data).

## Implementation and verification

`Settings.lua` owns bounded, versioned preference storage and session-scoped
request acknowledgements. Task rates, audio, camera sensitivity, hand placement
and manual start each have separate storage and request counters. SceneZOI saves changes
before applying them to the session. Stale
session/revision packets cannot change the saved values; malformed records fall
back atomically to defaults. `SoundNative.lua` applies gains once to the current
unscaled level and isolates failed components for their ordinary retry/cleanup.
`settings-ui.js` supplies the custom draggable controls and exact numeric fields.

For preference changes, start with the [settings tests](../tests/settings.lua)
and [panel tests](../tests/settings.cjs).
