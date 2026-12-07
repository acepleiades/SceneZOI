# Add-on examples

Start with [Hello SceneZOI](../../docs/first-gameplay-addon.md). The
[example folder](first-gameplay-addon/) supplies the complete B2 module and
its native binding. Create a new ModKit project and copy those files and
the [Lua SDK](../../sdk/lua/SceneZOIAddon/) into its Script workspace.

When you can start and finish the bundled idle, the
[add-on authoring guide](../../docs/addon-authoring.md) shows scene search,
goal-driven playback and ways to react to outcomes. Use the
[API reference](../../docs/addons.md) to look up requests and events, and
[live controls](../../docs/addon-controls.md) for running-session changes.

## SceneZOI Barrier Protection

[SceneZOI Barrier Protection 1.0.0](https://github.com/acepleiades/SceneZOI-Barrier-Protection/tree/v1.0.0)
is an installable example for SceneZOI 1.8.5 and HZoi. It adds an ON/OFF
button and an AUTO dial beside Scene Mode, then swaps the selected male
genital attachment when the scene's skeleton is compatible.
[Download the example](https://github.com/acepleiades/SceneZOI-Barrier-Protection/releases/tag/v1.0.0)

| I want to adapt… | Start with |
| --- | --- |
| A button and dial grouped by Zoi | The [`button` function](https://github.com/acepleiades/SceneZOI-Barrier-Protection/blob/v1.0.0/workspace/lua/B2/Components/SceneZOIBarrierProtection.lua#L21-L43) registers two bottom-dock actions for each wearer and binds both to the same participant policy. The same module subscribes to sessions that other mods start. |
| An automatic rule that the player can override | The [policy declaration](https://github.com/acepleiades/SceneZOI-Barrier-Protection/blob/v1.0.0/packs/barrier/external.json) picks the wearer by action and binds the ON state to a replacement variant. The [pack manifest](https://github.com/acepleiades/SceneZOI-Barrier-Protection/blob/v1.0.0/packs/barrier.json) registers both files. |
| A replacement that reuses the scene's animation | The [attachment variant](https://github.com/acepleiades/SceneZOI-Barrier-Protection/blob/v1.0.0/packs/barrier/latex.json) specifies the skeletal mesh, shared crotch coverage and HZoi material profile. It relies on replace-only resolution to reuse a compatible base track. |
| Another mod that reads the confirmed state | The [integration guide](https://github.com/acepleiades/SceneZOI-Barrier-Protection/blob/v1.0.0/README.md#integration) gives the event field and shows which Zoi to look up. |

Give your add-on its own namespace and IDs. For a different replacement,
substitute your mesh and profile paths and test a matching skeleton, a
mismatch and a scene with an empty slot. For controls that suit a different
gameplay choice, change the labels and omit the built-in condom icon.
[Panel API](../../docs/addon-controls.md#scene-mode-panel-actions) ·
[Appearance API](../../docs/appearance-variants.md#temporary-attachment-variants-from-integrations) ·
[Example build guide](https://github.com/acepleiades/SceneZOI-Barrier-Protection/blob/v1.0.0/docs/native-assets.md) ·
[Code license and mesh terms](https://github.com/acepleiades/SceneZOI-Barrier-Protection/blob/v1.0.0/README.md#license-and-credits)
