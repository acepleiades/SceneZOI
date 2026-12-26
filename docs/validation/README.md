# Release checks

Start with the [build and packaging steps](../development.md). Run the checks
that cover your change. Record the tested commit or ZIP and the result in the
PR or release notes.

| Check | What to verify |
| --- | --- |
| Source | Build the catalog and run the Lua, Python and UI suites. Use a regression for the reported failure where possible. |
| ModKit | Prepare the authoritative Lua and validate Lua and both UI apps. Use the filtered output from an isolated export. |
| Clean install | Install the exact release ZIP without old SceneZOI configuration. Start inZOI normally, open the solo launcher and the picker on supported furniture, then play, navigate, Exit and re-enter. |
| Update | Install the same ZIP over a previous release and verify that user preferences carry over. |
| [First-person view](../playing.md#first-person-view) | Enter from overhead and shoulder view. Look to each limit without turning the body. Check close-ups, shadows, ceiling and doors indoors. Switch Zois and exit with the eye active. Verify the view, walls, movement, mouse look and Esc afterward. |
| First-person neck and outfits | Try both male and female viewers. Look down for at least a minute across several loops. Turn toward a shoulder while lying sideways, then switch to sitting with the eye active. Check that the collar follows the chest through reversals and loop boundaries. Change outfits manually and through navigation. Check that the face stays hidden, the current skin matches and any separately equipped neck appears only once. |
| First-person accessories | Try glasses and headphones. Pan toward both shoulders. Remove and put back an accessory while in first person. Check the viewer’s headwear stays out of view, the partner’s stays visible and hand accessories remain visible. Leave the eye view, switch Zois and exit. Check that headwear and shadows return to their original states. |
| [Participant picker](../addons.md#choosing-participants) | Start in a native group. Record the ID, leader, members and options. Open debug selection, remove the viewer, pick two other Zois and switch to an empty tab and back. Check numbering and pause. Cancel, reopen, start a background session and check the original group again. Start a controlled solo session and exit. Verify group membership and clock restoration after each step. |
| [Native groups at playback](../addons.md#keep-a-shared-gameplay-group) | Start without `expected_group_id` using part of one group, two different groups, then one grouped and one ungrouped Zoi. Include a leader. Check membership, leaders, group autonomy and nonparticipants’ queues during playback, on interruption and after Exit. Repeat with an explicit group ID and `"none"`. Change membership after preflight and verify a failed condition reports `gameplay_group_changed` without undoing the change. |
| Debug candidates | Compare with the native **Basic** list across floors and lot boundaries. Include a group member and a visitor outside the nearby grid. Check that ghosts appear disabled, a controlled ghost starts unselected and two other Zois can be chosen. Move a selected Zoi out of reach before confirmation and verify pause release and a clean retry. Check a separate add-on can still offer a distant loaded Zoi or a ghost. |
| Picker relationship titles | Compare a contact with a high relationship level and no role, a roommate, a named partner and a relative. Only the last three have subtitles. Check that a hidden Romance level cannot supply a title. Keep matching levels on separate bars and preserve a genuine title even when its translation matches a level. |
| Picker relationship bars | Check a spouse and a different relative. Both show Family first, appear on the Family tab and have no Romance bar. For other pairs, compare Romance with the native `IsLovable` result. When it fails, check that even a stored Romance value adds neither a bar nor a Love tab entry. Confirm Friendship, Business and selection still work. |
| Picker cards and profiles | Let delayed portraits load. Check the household icon stays above each portrait and compare the level names with inZOI's relationship list. Select a Zoi, open a familiar and an unfamiliar profile, switch tabs and close each window. Verify locked fields, selections, list position and the picker pause. Check that closing the picker releases its own pause. |
| [Entry and navigation](../group-support.md#which-zois-can-use-this-scene) | Check a General start when a pair fails the native check. Confirm the panel and `get_navigation` omit ineligible direct and transition routes. Try a destination with a narrower `growth_steps` list. Verify eligible links still work, including after revisiting a hub. [Route tests](../../tests/pair-eligibility-routes.lua) |
| Hover feedback | Start with the cursor over furniture. In either view, check that names and outlines disappear and clicks still work. Switch to a free Zoi and check that hover feedback returns. |
| Facial timing | Change scene speed, then game speed. Only the game clock should change facial timing. Switch positions within one expression context and check that the expression continues. Test an animated option with a [start offset](../expressions.md#authoring-your-own-sets) through a full loop. |
| Native changes | Check the affected result in game. For lifecycle changes, try movement or reusing the furniture after Exit. For presentation, check what the player sees or hears. |
| Add-on actions and attachment leases | Verify that the dock stays outside open Scene Mode panes and follows hide, restore and focus. In two installed packs, inspect an exposed replacement, try covering clothing and an empty slot, then check navigation, lease clearing and Exit. |
| Participant policies | Use [Barrier Protection](../../examples/addon/README.md#scenezoi-barrier-protection) to check one wearer and a group, Auto and manual modes, and a rapid second click. Verify the controls hide outside explicit scenes and a manual choice stays with its pair. Try a matching skeleton, a mismatch and a return to a compatible scene. Compare the committed event value with the visible attachment and confirm the original appearance returns on Exit. |
| Session speech | Queue a walk-in reaction and a higher-priority decision while both can still play. Verify the lines take turns and holds affect only the requested tasks. Switch to a Zoi outside the session and confirm that speech and holds continue. Navigate to another scene and confirm that stale exchanges and holds clear. [Released speech examples](../session-speech.md#released-examples) |
| Gameplay consequences | For changes to completion events or cleanup, use [Pregnancy](../../examples/addon/README.md#scenezoi-pregnancy) to check the original scene and pair at completion, committed protection and the add-on's deferred result. Include saving immediately after a normal Exit when the change affects save timing. |

A test fixture can confirm logic, and native diagnostics can confirm a game
state or acknowledgement. Use a live check for timing, mesh fit, sound and
input. If a check is pending, say which one.

See [GitHub Releases](https://github.com/acepleiades/SceneZOI/releases) for shipped
changes. The former [validation reports](https://github.com/acepleiades/SceneZOI/tree/e0cb40d64bb8c313d5c7309c3c5605b231569892/docs/validation)
and [1.3.8 report](https://github.com/acepleiades/SceneZOI/blob/e0cb40d64bb8c313d5c7309c3c5605b231569892/validation.json)
are available at the commit that recorded them.
