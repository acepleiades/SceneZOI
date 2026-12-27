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

For these examples, use the latest versions of
[SceneZOI](https://acepleiades.github.io/SceneZOI/) and [HZoi](https://www.patreon.com/skyrimaceanimations/posts/hzoi-public-174452155)
for playback and [HZoi Reference](../../docs/content-examples.md) to study
the declarations. The framework and Hello SceneZOI run on their own.

## SceneZOI Barrier Protection

[SceneZOI Barrier Protection](https://github.com/acepleiades/SceneZOI-Barrier-Protection)
adds an ON/OFF button and an AUTO dial beside Scene Mode during explicit
scenes. When protection is ON, its male genital variant with a condom
replaces the selected attachment on a compatible skeleton. Barrier Protection
matches the wearer by appearance body and body age. A skeleton mismatch keeps
the original mesh and the committed policy value still describes protection.
[Download Barrier Protection](https://github.com/acepleiades/SceneZOI-Barrier-Protection/releases/latest)

| I want to adapt… | Start with |
| --- | --- |
| A button and dial grouped by Zoi | The [`button` function](https://github.com/acepleiades/SceneZOI-Barrier-Protection/blob/v1.3.0/workspace/lua/B2/Components/SceneZOIBarrierProtection.lua#L21-L43) registers two rating-gated bottom-dock actions for each wearer and binds both to the same participant policy. The same module subscribes to sessions that other mods start. |
| An automatic rule with manual choices per pair | The [policy declaration](https://github.com/acepleiades/SceneZOI-Barrier-Protection/blob/v1.3.0/packs/barrier/external.json) picks the wearer by action, binds the ON state to a variant and scopes player decisions to the wearer and partner. The [pack manifest](https://github.com/acepleiades/SceneZOI-Barrier-Protection/blob/v1.3.0/packs/barrier.json) registers the policy, variant and icon. |
| Override AUTO while an effect lasts | The [AUTO examples](https://github.com/acepleiades/SceneZOI-Barrier-Protection/blob/v1.3.0/docs/auto-rules.md) show how to add coverage, override it for one wearer and remove the override to reveal the current rule. |
| A replacement that reuses the scene's animation | The [attachment variant](https://github.com/acepleiades/SceneZOI-Barrier-Protection/blob/v1.3.0/packs/barrier/latex.json) specifies the skeletal mesh, shared crotch coverage and HZoi material profile. It relies on replace-only resolution to reuse a compatible base track. |
| Another mod that reads the confirmed state | The [integration guide](https://github.com/acepleiades/SceneZOI-Barrier-Protection#integration) gives the event field and shows which Zoi to look up. See [SceneZOI Pregnancy](#scenezoi-pregnancy) for a consumer that reads the value at task completion. |

Give your add-on its own namespace and IDs. For a different replacement,
substitute your mesh and profile paths and test a matching skeleton, a
mismatch and a scene with an empty slot. For controls that suit a different
gameplay choice, register your own [panel artwork and layout](../../docs/addon-controls.md#supply-your-own-icon-dial-and-group-layout).
Set both [manual toggle scopes](../../docs/addons.md#participant-action-policies)
to choose which actions retain each partner's ON and OFF decisions.
[Panel API](../../docs/addon-controls.md#scene-mode-panel-actions) ·
[Appearance API](../../docs/appearance-variants.md#temporary-attachment-variants-from-integrations) ·
[Example build guide](https://github.com/acepleiades/SceneZOI-Barrier-Protection/blob/main/docs/native-assets.md) ·
[Code license and mesh terms](https://github.com/acepleiades/SceneZOI-Barrier-Protection#license-and-credits)

## SceneZOI Pregnancy

[SceneZOI Pregnancy](https://github.com/acepleiades/SceneZOI-Pregnancy) is a
GPL-3.0-only add-on that observes encounters and can apply a native gameplay
result later. Its rules, save journal and emergency contraception window
belong to the add-on. SceneZOI provides the scene facts, dialogue queue and
cleanup result. Try the manual picker or add [HZoi Gameplay](https://acepleiades.github.io/HZoi-Gameplay/)
for staged encounters.
[Download Pregnancy](https://github.com/acepleiades/SceneZOI-Pregnancy/releases/latest)

| I want to adapt… | Start with |
| --- | --- |
| React to a directed action at task completion | [Observer.lua](https://github.com/acepleiades/SceneZOI-Pregnancy/blob/v1.1.0/workspace/lua/B2/SceneZOIPregnancy/Observer.lua) reads the actual participants, actions and committed protection from the event. [SceneTrust.lua](https://github.com/acepleiades/SceneZOI-Pregnancy/blob/v1.1.0/workspace/lua/B2/SceneZOIPregnancy/SceneTrust.lua) distinguishes a manual start from a player or NPC invitation through HZoi Gameplay. |
| Keep a gameplay fact independent of the switch | [PregnancyProtection.lua](https://github.com/acepleiades/SceneZOI-Pregnancy/blob/v1.1.0/workspace/lua/B2/SceneZOIPregnancy/PregnancyProtection.lua) registers a session rule for a known pregnancy. [ContactPairs.lua](https://github.com/acepleiades/SceneZOI-Pregnancy/blob/v1.1.0/workspace/lua/B2/SceneZOIPregnancy/ContactPairs.lua) reads an infertility flag even when another rule wins. |
| Queue a conversation and wait for a confirmed change | [SessionSpeech.lua](https://github.com/acepleiades/SceneZOI-Pregnancy/blob/v1.1.0/workspace/lua/B2/SceneZOIPregnancy/SessionSpeech.lua) queues an exchange at priority 100 with holds on the pair's tasks. [StagedProtection.lua](https://github.com/acepleiades/SceneZOI-Pregnancy/blob/v1.1.0/workspace/lua/B2/SceneZOIPregnancy/StagedProtection.lua) uses those exchanges to apply an agreement for that pair. |
| Save a pending consequence and apply it once | [AttemptQueue.lua](https://github.com/acepleiades/SceneZOI-Pregnancy/blob/v1.1.0/workspace/lua/B2/SceneZOIPregnancy/AttemptQueue.lua) tracks the outcome through cleanup and save-backed acknowledgement. [NativePregnancy.lua](https://github.com/acepleiades/SceneZOI-Pregnancy/blob/v1.1.0/workspace/lua/B2/SceneZOIPregnancy/NativePregnancy.lua) checks eligibility, then verifies the native result and genetic parent. |

Read the [gameplay rules and algorithms](https://github.com/acepleiades/SceneZOI-Pregnancy/blob/main/docs/gameplay-and-algorithms.md)
before changing the odds, conversation rules or what qualifies. Fork the
project to try your own rules, use it as a reference, or open a pull request
for an improvement to the original mod. A new add-on ID needs delegate permission to write a pair's explicit
decision through `set_participant_policy`. Any registered integration with
`participant_auto_rules` can recommend an AUTO value for an opted-in policy.
Reading event snapshots requires no delegate permission.

## HZoi Gameplay

[HZoi Gameplay](https://github.com/acepleiades/HZoi-Gameplay) starts encounters
from native player invitations and from NPC autonomy. Its authoring guide
follows an invitation through venue selection, staged playback, witness
reactions and relationship outcomes. It reports the invitation’s
origin and shares the conversation queue with add-ons such as Pregnancy.
See how it [filters witnesses](../../docs/addon-authoring.md#a-romantic-partner-catches-the-encounter)
before requesting a reaction.
[Authoring walkthrough](https://github.com/acepleiades/HZoi-Gameplay/blob/main/docs/gameplay-authoring.md) ·
[Staged start request](https://github.com/acepleiades/HZoi-Gameplay/blob/main/docs/autonomous-scene-start.md)
