# SceneZOI documentation

For questions, authoring help and collaboration, join the
[OStim/SceneZOI Community Discord server](https://discord.gg/RECvhVaRcU).

If a guide uses a term you don't recognize, look it up in the
[SceneZOI dictionary](dictionary.md). For examples of what a gameplay
add-on can do, start with the [gameplay mod Q&A](gameplay-mod-ideas.md).

## Play

[Download and install](../README.md#player-downloads) · [Start a scene](playing.md#start-a-session) · [Missing scenes](playing.md#why-is-a-scene-missing) · [First-person view](playing.md#first-person-view) · [Hand Placement](settings.md#hand-placement) · [Scene Settings](settings.md) · [Report a problem](playing.md#report-a-problem)

## Make an animation pack

**Have a scene in mind?** [Find a similar scene in HZoi Reference](content-examples.md#choose-a-scene-to-start-from)
and [tell your agent what changes](first-animation.md#start-with-a-similar-scene).
If nothing fits, [start with a short description](first-animation.md#start-from-scratch).

1. [Make your first animation](first-animation.md). Open the Maya or Blender rig, animate the scene you want to make and export it.
2. [Write and package your first scene](authoring.md). Import the tracks, connect the scene to a hub or the picker, and test it in game.
3. [Read a complete scene](content-examples.md). Start with a neutral example from SceneZOI or study HZoi Reference's adult scene definitions, rest-pose animation placeholders and silent audio.

| I'm adding… | Read |
| --- | --- |
| Scene JSON with an AI agent | [Short prompt](first-animation.md#start-with-a-similar-scene) · [What files to share](authoring.md#hand-an-animation-pack-to-an-ai-agent) · [Optional questionnaire](first-animation.md#questionnaire-for-sexually-explicit-animations) |
| Another role, furniture placement or a link from a hub | [Participant requirements](group-support.md#which-zois-can-use-this-scene) · [Furniture](furniture.md) · [Pack declarations and hub extensions](package-split.md) |
| Hands resting on a body or on another hand | [Declare a hold](authoring.md#hand-placement) · [Supported regions](scene-metadata.md#holding-a-body-region) |
| Tags, actions or translated names | [Metadata and ratings](scene-metadata.md) · [Localization](localization.md) |
| Where Zois look and how they react | [Gaze](gaze.md) · [Expression contexts](expressions.md#responsibilities-and-data) · [Facial poses](facial-poses.md) |
| Voice and sound in a scene | [Voice instructions](voices.md#scene-instructions) · [Sound effects](sfx.md) |
| A separate attachment that replaces the body's crotch region | [Shared neutral coverage patches](coverage-patches.md) · [Body and attachment choices](appearance-variants.md) |
| Excitement, orgasm effects or a one-shot between poses | [Scene tasks](scene-tasks.md) · [Completion effects](completion-effects.md) · [Transitions](transitions.md) |
| Clips from a separately installed library | [Optional animation assets](authoring.md#optional-animation-assets) |
| Alternative bodies, male genitals, tongues or other skeletal attachments | [Declare variants and set scene defaults](appearance-variants.md) |

<a id="make-a-voice-or-expression-set"></a>

## Make a voice, expression or sound pack

You can add voices, facial clips, or sounds to the content library without
authoring new body animations. Choose the guide for the kind of content you
want to make.

- [Make a voice set](voice-set-authoring.md). Import vocal clips, give them a context, and check the in-game voice volume controls. The [voice reference](voices.md) covers the full schema and one-shot responses.
- [Make an expression set](expressions.md#authoring-your-own-sets). Give Zois their own facial personality using stock or custom clips, then
  keep their choices across scenes and saves.

- [Add sound effects](sfx.md#import-and-register-sounds). Import your own clips,
  publish a reusable sound set and call it from a scene.

[Voice and expression choices](playing.md#voice-and-expression-choices) shows how players assign sets to individual Zois.

## Make a gameplay mod

1. [Make your first gameplay add-on](first-gameplay-addon.md). Create and
   install Hello SceneZOI, then verify a timed idle and its cleanup.
2. [Build your own encounter](addon-authoring.md) or
   [react to scenes already playing](gameplay-mod-ideas.md#listen-to-sessions-from-any-add-on).
   Keep the [Lua SDK](../sdk/README.md), [API reference](addons.md) and
   [live controls](addon-controls.md) nearby for the features you use.

- [How would you make a pregnancy, STI, prostitution, succubus or vampire mod?](gameplay-mod-ideas.md) Find which scene facts and native systems your idea can use.
- [Add a conversation to a scene](session-speech.md). Queue ambient remarks, witness reactions or a decision with several speakers.
- [Add a button or toggle beside Scene Mode](addon-controls.md#scene-mode-panel-actions). It follows the full layout, including open task meters, customization and settings.
- [Customize AUTO](addons.md#customize-auto). Set a default for each action, add temporary rules for a Zoi or pair, and read the result when several mods contribute rules.
- [Use one male genital attachment across packs](gameplay-mod-ideas.md#how-would-you-create-a-universal-male-genital-override-mod-for-scenezoi). Keep the same model when a Zoi moves between animation packs.
- [Follow a working gameplay add-on](../examples/addon/README.md). Start with [HZoi Gameplay](../examples/addon/README.md#hzoi-gameplay) for native invitations and staged encounters, [Barrier Protection](../examples/addon/README.md#scenezoi-barrier-protection) for dock controls and attachment swaps, or [Pregnancy](../examples/addon/README.md#scenezoi-pregnancy) for conversations, directed completion events and save-backed consequences.
- [Choose each Zoi's body and attachments](appearance-variants.md#choose-appearance-through-the-api). Pass individual choices through the API, keep compatible fallbacks and restore the native body on Exit.
- [Start concurrent NPC solo scenes](addons.md#start-concurrent-solo-scenes). Use a separate roster and session for each scene; the controlled Zoi does not have to take part.

## Work on SceneZOI

- [Feature roadmap](proposals/feature-roadmap.md) lists proposed features for SceneZOI and its companion mods, with priorities, open-source examples and first experiments.
- [Contributing](../CONTRIBUTING.md) explains how to report bugs and open a pull request.
- [Developer setup](installation.md) gets the source checks running. [Development and packaging](development.md) covers ModKit, native testing and GitHub Pages.
- [Architecture](architecture.md) shows where to start reading the source. [Runtime contracts](tier1-contracts.md) explains the behavior to preserve when changing it.
- [Contact-driven morph proposal](proposals/contact-driven-morphs.md) describes the ZoiBits mesh findings, the contact test and how to validate a new body morph.
- [Participant picker proposal](proposals/participant-picker.md) compares the native group picker with a SceneZOI design for choosing roles while preserving gameplay groups.
- [Release checks](validation/README.md) covers testing a package. [Troubleshooting the runtime](investigations/runtime-and-ui-issues.md) links recurring symptoms to the relevant code and tests.
