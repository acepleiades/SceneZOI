# Read a complete content pack

Follow the [HZoi Reference source](https://github.com/acepleiades/HZoi-Reference/tree/main)
for the examples below. The older 1.6.1 snapshot predates the standing
hold declarations. The reference ships as
source with rest-pose animation placeholders and silent audio. Its
[authoring walkthrough](https://github.com/acepleiades/HZoi-Reference/blob/main/docs/authoring-walkthrough.md) explains
why it uses the features below and how to test them. Check its [asset rights](https://github.com/acepleiades/HZoi-Reference/blob/main/README.md#rights-and-attribution)
before reusing material. Use the [HZoi player pack](authoring.md#reuse-hzoi-resources-through-a-dependency)
if your mod depends on its actual animations or sounds.

For the simpler structure behind these scenes, open
[SceneZOI's paired standing hub](../packs/scenezoi/scenes/standing_idle.json).
Find its roles, body tracks and anchor, then compare a
[solo idle](../packs/scenezoi/scenes/solo_idle_female.json) or
[bed hub](../packs/scenezoi/scenes/zz_bed_single_idle.json).
The paired hubs are entry points for animation packs to extend.

## Follow the manifest into a scene

The [manifest](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi.json) loads one node per file from
`hzoi/scenes`. Its `extensions` entry adds a button from
`scenezoi.standing_idle` to `hzoi.standing_idle`. The
[HZoi idle](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/01_standing_idle.json) links back to the
framework hub and branches to three other scenes. That is how an independent
pack adds navigation without editing SceneZOI. [Hub extensions](package-split.md#roles-entry-and-extensions)

## Follow a solo task into a transition

The same manifest extends `scenezoi.solo_idle_female`. Start with the
[solo menu](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/solo/solo_standing_idle.json).
Its two activity buttons lead to separate loops. In the
[first loop](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/solo/solo_standing_masturbation.json),
`task_completion_routes.female.excitement` points to a
[five-second transition](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/solo/solo_standing_masturbation_climax.json).
Read its `destination` to see how the animation returns to the same loop.
The other variation has its own transition node. Both transitions reuse
one clip, but each returns to the loop that triggered it.

[Task completion routes](scene-tasks.md#scene-local-task-completion-routes) ·
[One-shot transitions](transitions.md)

## Add a furniture branch and optional tracks

Follow the manifest into the [queen-bed hub](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/05_queen_bed_idle.json)
and compare the [single-bed hub](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/05_single_bed_idle.json).
Each branch declares its furniture kind, keeps its roles, and uses a common
authored surface plane. The [optional queen-bed scene](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/09_queen_bed_aal_frontal.json)
checks whether its external clips are available. Players can use the rest of
the branch when the external library is absent.
For sofas, compare the [Sofa Idle](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/10_sofa_idle.json)
and [Sofa Rear Sex](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/13_sofa_rear.json)
nodes: they keep `sofa.pair`, the authored support plane and the same roles
while changing the action. SceneZOI reserves a neighboring seat pair rather
than the whole sofa.

[Furniture](furniture.md) · [Optional animation assets](authoring.md#optional-animation-assets)

## Distinguish scene facts from role facts

In [HZoi's standing idle](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/01_standing_idle.json), the
metadata describes eye contact throughout the scene. Only one role leans on
the other in the production motion, so that detail
goes in `participant_tags`. Both roles hug, so `actions` records the hug
twice with the actor and target reversed. The names `male` and `female`
are the author's role IDs. Each role declares its body requirements separately.
[Metadata and ratings](scene-metadata.md)

## Declare the contacts that should adjust

Compare [SceneZOI's standing hub](../packs/scenezoi/scenes/standing_idle.json)
with the HZoi idle. Both roles hold the other Zoi's lower back, so each
has a `holding_waist` action targeting the other. Only the female role rests
a palm on the other Zoi's chest, so `holding_chest` appears once.
The two `hug` entries describe the embrace. The three [holding actions](scene-metadata.md#holding-a-body-region)
tell Hand Placement which surfaces to look for.

## Connect progress to independent responses

1. [SceneZOI’s shared task definition](../packs/scenezoi/tasks/excitement.json) sets maximum
   and decay. The [Standing Handjob](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/02_standing_hand_job.json)
   sets different rates and caps for its two roles in `tasks`.
2. When a participant reaches the maximum, SceneZOI resets their meter and emits
   `task_completed`. The [Standing Rear Sex](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/04_standing_rear.json)
   plays its one-shot through `task_completion_sounds` and uses
   `movement_timing` and `completion_responses` for a coordinated visual effect.
3. The same rear scene shows a third path in `task_completion_voices`. The Zoi
   who speaks can be different from the one whose task completed.

[Task definitions and provider order](scene-tasks.md#choose-which-definition-a-scene-uses) · [Completion effects](completion-effects.md) · [Voice responses](voices.md#task-triggered-one-shot-voice-responses)

## Trace an attachment through its profiles

The [coverage attachment](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/profiles/region_attachment.json)
provides the separate male-genitals mesh and maps scene IDs to its animation tracks.
SceneZOI's [shared body profile](../packs/scenezoi/profiles/male_crotch.json) describes the
section and coverage bit the game uses and supplies neutral stock/ZoiBits coverage.
HZoi's own
[material profile](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/profiles/skin_hair.json) describes which
appearance values to copy. The same coverage rule can activate an attachment
during an outfit change in an idle scene. [Compatibility profiles](package-split.md#presentation-and-compatibility-profiles)

## Find other examples

| Feature | What to look for |
| --- | --- |
| Contact sound | `bone_distance` in the [Standing Handjob](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/02_standing_hand_job.json), and the named `sound_sets` in the [manifest](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi.json). |
| Gaze and expressions | `gaze` on the [standing idle](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/01_standing_idle.json). The [kneeling scene](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/03_male_standing_female_kneeling_fellatio.json) selects an expression context and a fixed facial pose separately. |
| Translated labels | The [localization catalog](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/localization/text.json) uses scene and navigation IDs as keys. Reword the labels without changing those IDs. [Localization](localization.md) |
| Generated game data | Compare the authored files with the [native patch](https://github.com/acepleiades/HZoi-Reference/blob/main/modkit/HZoi_660649D8/Content/JsonPatch/Text_UI_patch.json). Edit the inputs in `packs/` and rebuild. |
| A gameplay add-on that swaps the male genital attachment | [Barrier Protection](../examples/addon/README.md#scenezoi-barrier-protection) registers a replacement variant and a policy driven by an ON/OFF button and an AUTO dial. Follow its variant JSON to see how it keeps a compatible scene track. |
| Scene actions that an add-on can react to | [Pregnancy's pack author notes](https://github.com/acepleiades/SceneZOI-Pregnancy/blob/main/docs/group-scenes.md#supporting-conception-in-a-content-pack) show how a directed action and its task completion let the add-on identify the relevant Zois, including in a group. |

## Adapt and verify

Use your own namespace and appropriately licensed assets. Copy the parts that
fit your intended scene, then replace its tracks, roles and presentation choices
together. Follow [content authoring](authoring.md) to build and install it.
Check entry, a full loop, navigation, task completion and Exit in game.
If something fails, reduce to the affected scene or feature to isolate it.
