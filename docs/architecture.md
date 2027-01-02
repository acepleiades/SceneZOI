# Runtime architecture

A session has a fixed cast of Zois and owns their playback clock, temporary
changes and cleanup. A scene is one node with synchronized tracks. A session
can move between scenes while keeping the same cast. The panel follows
the Zoi under player control. Several sessions can run at once.

## Follow a scene through the code

Links below point to the Lua or UI source in the ModKit overlay.

| When | Start here |
| --- | --- |
| Client Lua starts | [DataFiles](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/DataFiles.lua) reads the game data table. [Catalog](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Catalog.lua) validates definitions and builds the scene graph. |
| The player chooses Zois | [Picker UI](../modkit/SceneZOI_93C44199/ui/scenezoi/participant-picker.js), [selection rules](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOIStarter/PickerRules.lua) and [simulation](../modkit/SceneZOI_93C44199/workspace/lua/B2/SceneZOIStarter/Picker.lua). The simulation collects loaded candidates and owns the picker pause. The launcher or requesting add-on receives the selection. |
| The player clicks Start | [Launcher UI](../modkit/SceneZOI_93C44199/ui/scenezoi-starter/), [StartingScenes](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/StartingScenes.lua) and [Binding](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Binding.lua). The picker and the API use the same catalog. |
| A start passes matching but is rejected during preparation | [B2 participant checks](../modkit/SceneZOI_93C44199/workspace/lua/B2/Zoi/SceneZOI.lua) verify role and native pair eligibility. [Readiness tests](../tests/support/participant-eligibility.lua) · [Diagnostic codes](addons.md#why-a-search-matched-no-scenes) |
| A navigation button is missing | [Catalog](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Catalog.lua) filters the transition chain for the bound roster. [Runtime](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Runtime.lua) publishes the exclusions. [Route tests](../tests/pair-eligibility-routes.lua) |
| An add-on asks to start | [AddonAPI](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/AddonAPI.lua) handles the public request. [Plan](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Plan.lua) drives autonomous scenes. |
| Zois prepare and furniture is reserved | [Runtime](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Runtime.lua) coordinates [Session](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Session.lua), [SaveBridge](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/SaveBridge.lua), B2 participants and [Furniture](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Furniture.lua). The session waits for the save journal before changing gameplay state. |
| Tracks play or change | [Clock](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Clock.lua) drives [Playback](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Playback.lua). [Subsystems](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Subsystems.lua) manages optional presentation. |
| A hand rests on a declared region | [HandContact](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/HandContact.lua) matches palms to [supported holds](scene-metadata.md#holding-a-body-region) and restores the pose on exit. [ContactMath](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/ContactMath.lua) fits the arm using reference samples and live bone transforms. [ContactGarments](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/ContactGarments.lua) estimates clothing coverage. [Hand placement tests](../tests/hand-placement.lua) |
| The player clicks the eye | [The panel](../modkit/SceneZOI_93C44199/ui/scenezoi/app.js) sends the session and viewer IDs. [FirstPerson](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/FirstPerson.lua) tracks the eyes and restores the previous view. [Settings](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Settings.lua) supplies mouse sensitivity. [Camera tests](../tests/first-person.lua) |
| The player switches Zois | Runtime updates the focused session. While the player controls a participant, [HoverOutline](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/HoverOutline.lua) hides outlines and cursor names. [ThoughtIcons](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/ThoughtIcons.lua) hides native thought icons for everyone and leaves speech visible. [Hover tests](../tests/hover-outline.lua) · [Thought tests](../tests/thought-icons.lua) · [Session handoffs](../tests/concurrent-sessions.lua) |
| A face changes expression | [Expressions](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Expressions.lua) handles selection and hold times. [ExpressionNative](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/ExpressionNative.lua) plays clips and samples. [Timing and handoff](expressions.md#engine-and-lifecycle) |
| A task leads to a transition | [CompletionEffects](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/CompletionEffects.lua) applies the source loop’s optional shake to the participant whose route won. [Completion tests](../tests/completion-effects.lua) |
| A task triggers an external stream | [AttachmentEmission](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/AttachmentEmission.lua) checks the participant, live attachment and protection against the [profile](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/EmissionProfile.lua). [FluidStream](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/FluidStream.lua) draws each segment. [FluidContact](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/FluidContact.lua) estimates body contact. [Trigger and cleanup tests](../tests/attachment-emission.lua) · [Stream tests](../tests/fluid-stream.lua) · [Contact tests](../tests/fluid-contact.lua) |
| A body or attachment is selected | [VariantData](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/VariantData.lua) validates declarations. [VariantSelection](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/VariantSelection.lua) resolves per-Zoi choices; [TemporaryBody](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/TemporaryBody.lua) owns rendered bodies and native restoration. |
| An add-on changes AUTO | [ParticipantAutoRules](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/ParticipantAutoRules.lua) validates rules, resolves priorities and combines flags. [Runtime](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Runtime.lua) refreshes affected sessions when a rule changes or expires. [Rule tests](../tests/participant-auto-rules.lua) · [Public contract](addons.md#customize-auto) |
| An add-on applies a participant policy | [ParticipantPolicies](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/ParticipantPolicies.lua) calculates a switch per participant and adds the replace-only variant candidate. [Session](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Session.lua) includes the committed policy state in public snapshots. [Policy swap tests](../tests/runtime-policy-swap.lua) cover in-place swaps and failure recovery. |
| An add-on schedules a conversation | [Speech](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Speech.lua) orders exchanges and owns their task holds. The [simulation adapter](../modkit/SceneZOI_93C44199/workspace/lua/B2/SceneZOI/Speech.lua) dispatches native rows and acknowledges delivery. [Contract and examples](session-speech.md) |
| An add-on adds a Scene Mode control | [AddonPanel](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/AddonPanel.lua) owns eligible actions and validates clicks. [The panel renderer](../modkit/SceneZOI_93C44199/ui/scenezoi/panel-actions.js) draws them in the exterior dock. |
| Clothing covers an unmerged body | [ClothingCoverage](../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/ClothingCoverage.lua) applies the resolved native body-region mask before optional attachment masks. |
| A session ends | Runtime coordinates cleanup. Each owner releases its resources, and the save journal keeps any restoration still outstanding. |
| A save loads with reserved furniture | [FurnitureLease](../modkit/SceneZOI_93C44199/workspace/lua/B2/SceneZOI/FurnitureLease.lua) separates restoring a journal record from releasing a live owner’s reservation. [Furniture tests](../tests/furniture-lease.lua) |

The clothing menu captures the settled entry outfit after native tasks finish
and any initial body-layout refresh, before the scene removes clothing. That
snapshot stays fixed across navigation, so re-equipping an item restores the
piece worn at entry. The separate recovery journal is captured before gameplay
changes and remains unchanged by this later wardrobe capture.

## Three boundaries that matter

- **B1 and B2.** B1 runs client-side playback, UI coordination and the API host.
  B2 runs simulation changes such as interaction cancellation and autonomy. Use
  native messages to cross that boundary. The [Lua guide](../modkit/SceneZOI_93C44199/workspace/lua/AGENTS.md)
  has the binding conventions and differences from UI JavaScript.
- **Pack data and runtime.** ModKit installs `Text_UI` patches, which the game
  exposes as `Text`. B1 builds the catalog at startup. Each session keeps the
  definitions it starts with. Restart inZOI to load newly installed packs.
  [Pack declarations](package-split.md)
- **Public API and internals.** Gameplay mods use the versioned SDK and native
  messages. The rest of the Lua runtime and UI mailboxes are internal. The
  player picker and add-on starts share role, furniture and resource checks.
  [Public API](addons.md)

The [released add-on examples](../examples/addon/README.md) show how separate
packages use these boundaries. HZoi Gameplay starts sessions and reacts to
witnesses. Barrier Protection owns its policy and attachment choice. Pregnancy
reads event snapshots, queues conversations and keeps a separate save journal
for its gameplay consequences.

For changes to ownership, read the [runtime contracts](tier1-contracts.md).
For a bug report, use [runtime troubleshooting](investigations/runtime-and-ui-issues.md)
to find the relevant diagnostic and regression.
