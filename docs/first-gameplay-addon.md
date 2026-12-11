# Make your first SceneZOI gameplay add-on

Start with **Hello SceneZOI**. Switch to another Zoi in a test household.
Your add-on asks SceneZOI for its version, starts a bundled standing idle,
and lets the Zoi return to normal gameplay after 20 seconds of playback.
This exercise needs inZOI, ModKit and SceneZOI. The idle animation comes with
SceneZOI, so you can build the add-on with Lua and one binding file.

[Install ModKit](https://mod-docs.playinzoi.com/docs/modkit-docs/modkit/how-to/getting-started/01install/) ·
[Install SceneZOI](../README.md#player-downloads) ·
[Open the example files](../examples/addon/first-gameplay-addon/)

## 1. Create your project

1. In ModKit, right-click **My Mod Projects** and choose **Create Empty
   Project**. Name it `HelloSceneZOI` and enter your author name. Keep the
   folder and project ID that ModKit creates.
2. Open **Script Modding** and choose **Add to Existing Mod**. Pick your
   new project to create its Script workspace. If you start in Script
   Modding, **Create New Project** gets you to the same workspace.
3. Open `Meta/mod_manifest.json` inside the generated project folder.
   Add `"SceneZOI_93C44199"` to its `dependencies` array. Keep the
   other fields ModKit generated. In a new project the field should
   read `"dependencies": ["SceneZOI_93C44199"]`.

[ModKit project creation](https://mod-docs.playinzoi.com/docs/modkit-docs/modkit/how-to/getting-started/03project/) ·
[How pack dependencies are recorded](package-split.md#packaging-and-verification)

## 2. Copy the script, binding and SDK

Copy the example's [`workspace/lua/`](../examples/addon/first-gameplay-addon/workspace/lua/)
into the same path in your generated project. Use its `lua_manifest.json`
for this empty project. Copy the [`SceneZOIAddon/` SDK folder](../sdk/lua/SceneZOIAddon/)
into `workspace/lua/B2/`. If you downloaded the repository as a ZIP,
both folders are already in that download.

```text
HelloSceneZOI_<generated code>/
├── Meta/
│   └── mod_manifest.json
└── workspace/lua/
    ├── lua_manifest.json
    └── B2/
        ├── Components/
        │   └── SceneZOIFirstAddon.lua
        └── SceneZOIAddon/
            ├── Client.lua
            └── Json.lua
```

The example binding tells the game to call
`Components.SceneZOIFirstAddon` for the **Stat component** in **B2**,
the game's simulation environment. The complete
[`SceneZOIFirstAddon.lua`](../examples/addon/first-gameplay-addon/workspace/lua/B2/Components/SceneZOIFirstAddon.lua)
reads the component's owner ID and finds the native Zoi. It waits until
control moves to a second household member, then uses that Zoi to send
messages and to play the idle. It keeps this message carrier for the run
even if you switch again. The SDK sends requests to SceneZOI and passes
replies and events to your callbacks.

You can also create the binding in ModKit's Script workspace. Use the
following values if you entered the script in the editor.

| Binding field | Value |
| --- | --- |
| Environment | `B2` |
| Type | `Component` |
| Key | `Stat` |
| Module | `Components.SceneZOIFirstAddon` |

Reopen or refresh the Script workspace after copying files. Confirm the
script and binding appear before exporting. Edit files in `workspace/lua/`.
ModKit prepares the runtime `lua/` directory during the local export.
If the workspace also generated empty `Main.lua` files, leave them in place.
[ModKit Lua reference](https://mod-docs.playinzoi.com/docs/modkit-docs/wiki/luaapi/) ·
[Lua preparation](development.md#native-validation)

## 3. Export and enable the add-on

1. Close inZOI. In ModKit, select **HelloSceneZOI** and choose
   **Package MOD → Create Local Mod Package**. Choose
   `Documents\inZOI\Mods` for the export. Wait for **Packaging successful**.
2. Check that the exported `HelloSceneZOI_<code>` folder has
   `mod_manifest.json` directly inside it, alongside the prepared
   Lua payload. Some ModKit exports leave `Dependencies` empty even when the
   project manifest lists SceneZOI. Before distributing your own mod, check
   the dependency in the final package.
   [Preserve package dependencies](package-split.md#packaging-and-verification)
3. Open inZOI and enable both **SceneZOI** and **HelloSceneZOI** in the
   game's mod manager. If inZOI marks the package **Validation Required**,
   choose **Validate** and activate it. Load a test household with two adult
   Zois. Start with both free to move, with the game clock running.

[Local ModKit export](https://mod-docs.playinzoi.com/docs/modkit-docs/modkit/export/local/) ·
[inZOI mod management](https://mod-docs.playinzoi.com/docs/modkit-docs/faq/mod-page/)

## 4. Verify one complete session

Switch control to the other Zoi and keep that Zoi selected. The SceneZOI
panel should appear and the Zoi should play the solo standing idle. Leave
Auto-mode on and let it finish. After the panel closes, choose **Go Here**
on a nearby floor spot to confirm the Zoi can walk again. To run this
one-shot exercise again, restart the game and switch Zois again.

Search for `[Hello SceneZOI]` in
`%LOCALAPPDATA%\BlueClient\Saved\inzoi_lua.log`. Look for these milestones
in order. IDs in your log will differ.

| Output | What it confirms |
| --- | --- |
| `Ready. Switch to a different adult Zoi for the timed idle.` | inZOI loaded the add-on and called the B2 component binding. |
| `get_version OK … autonomous_scenes = 1` | The Lua SDK reached SceneZOI and received a version reply. |
| `validate_start OK …` | The selected Zoi can use the bundled scene. |
| `start request accepted = true` | SceneZOI queued preparation. |
| `session_started …` | Playback actually began. |
| `session_ended … outcome = duration_elapsed … stop_reason = ok … cleanup_complete = true` | The timed plan finished and SceneZOI confirmed restoration. |

The 20 seconds count real time spent playing. Time in preparation or while
the game is paused does not count. **Exit** can end the session early. The
example reports the actual result even when the timer didn't finish.
[Timed request and result fields](addons.md#timed-start-with-bundled-content)

### If a step doesn't work

- **No Ready line.** Check that the add-on is active. Compare its exported
  Lua manifest with the sample and make sure the SDK folder is under
  `B2/SceneZOIAddon/`. Confirm the Script workspace was saved and the
  edited file is in the build you installed.
- **Ready appears but nothing happens.** Switch to a different Zoi from
  the first one the add-on saw. Switch while the game is running.
- **`transport_timeout` on `get_version`.** Check that SceneZOI is installed,
  enabled and current. If the log is unclear, look for `tutorial.first_scene`
  in SceneZOI's `scenezoi_runtime/api_trace.cfg`. [Find the runtime files](playing.md#report-a-problem)
- **Preflight or preparation fails.** Follow the printed reply code or
  `session_start_failed` code. Try from open ground with an adult Zoi
  who isn't already in a session. [Common request failures](addons.md#check-a-failed-or-incomplete-request)

The sample sends one start per game launch. When you adapt it, give
`ADDON_ID` a unique name for your mod. In your own mod, if a start reply goes
missing, check the original request's status before trying another start.
[Request recovery](addons.md#acceptance-progress-and-results)

## What to build next

- **Start your own encounters.** Replace the test trigger with a player
  interaction. Check who can take part and what installed scenes can play,
  then add partners, furniture or completion goals as you need them.
  [Gameplay add-on guide](addon-authoring.md#plan-the-encounter) ·
  [HZoi Gameplay's invitation and venue code](https://github.com/acepleiades/HZoi-Gameplay/blob/main/docs/gameplay-authoring.md#add-the-interaction-and-get-an-answer)
- **React to existing encounters.** Subscribe to the events you need instead
  of starting playback. For example, add a consequence when one Zoi finishes
  a task or when someone witnesses the encounter.
  [Observe any SceneZOI session](gameplay-mod-ideas.md#listen-to-sessions-from-any-add-on) ·
  [SceneZOI Pregnancy observer](../examples/addon/README.md#scenezoi-pregnancy)
- **Add a control to Scene Mode.** Follow the working Barrier Protection
  example to group two controls per Zoi and use a toggle to swap a compatible
  attachment. [Source tour](../examples/addon/README.md#scenezoi-barrier-protection)
- **Queue a conversation.** Choose the speakers and add your native speech
  lines to the same queue used by witness reactions and protection decisions.
  [Session conversation guide](session-speech.md)
