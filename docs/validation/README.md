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
| [Entry and navigation](../group-support.md#which-zois-can-use-this-scene) | Check a General start when a pair fails the native check. Confirm the panel and `get_navigation` omit ineligible direct and transition routes. Try a destination with a narrower `growth_steps` list. Verify eligible links still work, including after revisiting a hub. [Route tests](../../tests/pair-eligibility-routes.lua) |
| Hover feedback | Start with the cursor over furniture. In either view, check that names and outlines disappear and clicks still work. Switch to a free Zoi and check that hover feedback returns. |
| Facial timing | Change scene speed, then game speed. Only the game clock should change facial timing. Switch positions within one expression context and check that the expression continues. Test an animated option with a [start offset](../expressions.md#authoring-your-own-sets) through a full loop. |
| Native changes | Check the affected result in game. For lifecycle changes, try movement or reusing the furniture after Exit. For presentation, check what the player sees or hears. |
| Add-on actions and attachment leases | Verify that the dock stays outside open Scene Mode panes and follows hide, restore and focus. In two installed packs, inspect an exposed replacement, try covering clothing and an empty slot, then check navigation, lease clearing and Exit. |
| Participant policies | Use [Barrier Protection](../../examples/addon/README.md#scenezoi-barrier-protection) to check one wearer and a group, Auto and manual modes, and a rapid second click. Verify the controls hide outside explicit scenes and a manual choice stays with its pair. Try a matching skeleton, a mismatch and a return to a compatible scene. Compare the committed event value with the visible attachment and confirm the original appearance returns on Exit. |
| Session speech | Queue a walk-in reaction and a higher-priority decision while both can still play. Verify the lines take turns, holds affect only the requested tasks and a navigation or focus change releases them. [Released speech examples](../session-speech.md#released-examples) |
| Gameplay consequences | For changes to completion events or cleanup, use [Pregnancy](../../examples/addon/README.md#scenezoi-pregnancy) to check the original scene and pair at completion, committed protection and the add-on's deferred result. Include saving immediately after a normal Exit when the change affects save timing. |

A test fixture can confirm logic, and native diagnostics can confirm a game
state or acknowledgement. Use a live check for timing, mesh fit, sound and
input. If a check is pending, say which one.

See [GitHub Releases](https://github.com/acepleiades/SceneZOI/releases) for shipped
changes. The former [validation reports](https://github.com/acepleiades/SceneZOI/tree/e0cb40d64bb8c313d5c7309c3c5605b231569892/docs/validation)
and [1.3.8 report](https://github.com/acepleiades/SceneZOI/blob/e0cb40d64bb8c313d5c7309c3c5605b231569892/validation.json)
are available at the commit that recorded them.
