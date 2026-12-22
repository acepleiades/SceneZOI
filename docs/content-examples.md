# Read a complete content pack

## Choose a scene to start from

Find a scene with a similar cast and setting in the public
[HZoi Reference collection](https://github.com/acepleiades/HZoi-Reference/tree/main/packs/hzoi/scenes).
If you're working with an agent, copy the link into the
[short prompt](first-animation.md#start-with-a-similar-scene) and describe
what changes. A link or ID distinguishes scenes that share a menu name.

| My animation features… | Example to share | What you can keep if it fits |
| --- | --- | --- |
| A standing embrace | [Standing Idle](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/01_standing_idle.json) | Mutual gaze, hugs and hand contact |
| Two Zois on a sofa | [Sofa Idle](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/10_sofa_idle.json) | Seating, eye contact and the return to the sofa menu |
| A pair on a bed | [Single bed](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/05_single_bed_idle.json) or [queen bed](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/05_queen_bed_idle.json) | Placement and menu links for that bed size |
| Two Zois in a shower booth | [Shower Idle](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/14_shower_idle.json) | Tray height, hand placement and keeping swimwear on |
| One Zoi choosing between loops | [Solo Standing Idle](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/solo/solo_standing_idle.json) | One role with two menu choices |
| Different progress for each partner | [Standing Handjob](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/02_standing_hand_job.json) | How fast each meter fills and who can finish |

You can borrow one idea from a second example. For instance, ask for the
seating from Sofa Idle and the progress rates from Standing Handjob. Describe
the actions in your own animation so the agent knows which contacts to keep.

HZoi Reference pairs the scene definitions with rest-pose clips and silent
audio. Use your own imported tracks. See the [authoring walkthrough](https://github.com/acepleiades/HZoi-Reference/blob/main/docs/authoring-walkthrough.md)
for the reasoning behind each choice, [asset rights](https://github.com/acepleiades/HZoi-Reference/blob/main/README.md#rights-and-attribution)
before reusing material, and [HZoi dependencies](authoring.md#reuse-hzoi-resources-through-a-dependency)
if your pack uses HZoi's actual animations or sounds.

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

For a [shower booth](furniture.md#shower-booths), each scene declares
`shower.booth` and the same tray height (5.08 cm in these clips).
Compare the [direct-entry example](https://github.com/acepleiades/HZoi-Reference/blob/main/docs/authoring-walkthrough.md#support-direct-entry-into-a-shower-scene)
with the idle. Both roles repeat `remove_slots` and `preserve_swimwear: true`
in each activity so a gameplay mod can skip the idle and get the same outfits.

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
