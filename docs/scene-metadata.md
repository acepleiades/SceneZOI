# Describe what happens in a scene

<a id="tags-actions-and-calculated-content-ratings"></a>

Tags and actions let gameplay mods find scenes that fit an encounter. For
example, an add-on can look for fellatio instead of treating every sexual scene
as interchangeable, or identify who is doing what when a romantic partner
witnesses sex. A vampire mod can search for feeding instead.

Describe the animation that actually plays. Use scene `tags` for facts applying
to the whole scene, `participant_tags` for one Zoi's posture or contact, and
`actions` for who acts on whom. These describe the animation; task progress,
orgasm effects and gameplay consequences have their own systems.

Start by reading the metadata on a similar [complete HZoi scene](content-examples.md#distinguish-scene-facts-from-role-facts).
Use the shared vocabulary below, then add the fields from
[Scene fields](#scene-fields) to your JSON. Gameplay-specific extra information
can go in namespaced `addon_data`; see [the controls reference](addon-controls.md#inert-metadata-and-sdk-helpers).

For example, a pregnancy add-on needs the action and roles at the time a Zoi
finishes. It cannot safely infer that from an explicit rating or the scene's
title. Accurate metadata helps the picker, Auto-mode and other mods agree
on what the scene can be used for.
[Gameplay examples](gameplay-mod-ideas.md) · [Actions, tags and ratings in the dictionary](dictionary.md)

## Scene fields

This fragment describes standing/kneeling fellatio. The scene's `participants`
must declare the `male` and `female` roles, with compatible body tracks:

```json
"tags": ["eye_contact"],
"participant_tags": {
  "male": ["standing"],
  "female": ["kneeling"]
},
"actions": [
  {"type": "fellatio", "actor": "female", "target": "male", "performer": "female"}
]
```

`tags` describes the scene broadly. `participant_tags` maps existing named roles
to registered tags and supports different postures in one scene. Both fields use
the same tag dictionary. They remain separate scopes: a scene tag is not copied
onto its participants, and a role tag is not automatically promoted to the whole
scene. Search uses `required_tags` for the scene and `participant_tags[role]` for
the specific actor. `actions` records directed activities. All role references must exist. Omitted target and performer
default to actor. These names never imply gender, appearance body or player/NPC
ownership.

Each action records one direction: in the example the female role performs
fellatio on the male role. A mutual action, such as hugging each other, needs
two records with reversed actor/target roles. No reverse action is inferred. Performer may equal actor or target; for example an action's
anatomical actor/target assignment can remain fixed while the target performs its
active movement. Duplicate identical canonical action records are rejected.

## Holding a body region

**Hand Placement requires the matching `holding_*` action.** Use one
entry per actor, target and region. The actor owns the hand. The target
owns the surface under the palm. A two-handed grip on one waist needs
just one entry. Omit hand and side information.

For example, the first Zoi holds the second Zoi at the waist while the third
Zoi rests a hand on the first Zoi's hand. The scene declares all three roles.

```json
{
  "actions": [
    {"type": "holding_waist", "actor": "first", "target": "second"},
    {"type": "holding_hand", "actor": "third", "target": "first"}
  ]
}
```

SceneZOI fits the first Zoi's hand before using it as the third Zoi's
target. You can list the actions in either order.

### Which holds adjust the pose?

With [Hand Placement](settings.md#hand-placement) enabled, these eight
actions can adjust the arm. All other holds preserve the authored pose
and remain available to add-ons.

| Where the palm rests | Action |
| --- | --- |
| Head, including the back of the head | `holding_head` |
| Shoulder | `holding_shoulder` |
| Chest or pectoral | `holding_chest` |
| Abdomen, including just below the chest | `holding_belly` |
| Waist or lower back | `holding_waist` |
| Thigh, including just above the knee | `holding_thigh` |
| Another hand | `holding_hand` |
| Crotch | `holding_crotch` |

At scene entry SceneZOI checks both palms against both sides of each
declared region. A candidate needs a median palm distance of **5 cm or
less** from the estimated surface and a palm facing the surface. Author
the grip close to its intended position and keep it throughout the loop.
SceneZOI fits the arm from the entry pose. It can also bend or straighten
the middle joint of each finger except the thumb by up to 12 degrees.
Pose the grip yourself, including the thumb. SceneZOI doesn't track a
hand moving from one region to another.

### All registered holds

These names group inZOI's body and garment regions across left and right sides.

| Area | Action IDs |
| --- | --- |
| Head, neck and shoulders | `holding_head`, `holding_neck`, `holding_shoulder` |
| Arms and hands | `holding_arm` (upper arm), `holding_elbow`, `holding_forearm`, `holding_wrist`, `holding_hand` |
| Torso | `holding_chest`, `holding_back` (upper back), `holding_belly`, `holding_waist` |
| Pelvis | `holding_pelvis`, `holding_buttocks`, `holding_crotch` |
| Legs and feet | `holding_thigh`, `holding_knee`, `holding_shin`, `holding_ankle`, `holding_foot`, `holding_toe` |

For self-contact use the same role as actor and target. For example, a
seated Zoi resting both palms on their own thighs needs one `holding_thigh`.

Keep `holding_wrist` on wrist grips so add-ons can detect them. Hand Placement
leaves these grips as animated. Other holds in the same scene, such as
`holding_waist`, still adjust independently.

These supporting holds have a GENERAL rating. The separate EXPLICIT action
`holding_testicles` describes contact for add-ons without implying a body
region or any other activity. Declare other activities separately so the
scene receives the correct rating.

When updating an older scene, check the animation before replacing a hold.
A hand resting above the hips may belong at the waist, while a hand on the
hip bone may belong on the pelvis. SceneZOI does not guess a replacement
for `holding_hip`, `holding_body`, `holding_chin` or `holding_leg`. Use the exact IDs above in place of old
`hold_*` or plural aliases. An unknown action produces a warning and is
skipped. The scene can still play with its recognized actions.

## Registered dictionaries

SceneZOI owns the shared tag vocabulary in
[`packs/scenezoi/metadata/tags.json`](../packs/scenezoi/metadata/tags.json).
**Add new tags to that file in SceneZOI and submit a pull request.** Content packs
reference those IDs; they should not ship their own tag dictionaries or redeclare
shared definitions. Use plain IDs such as `on_floor`, `looking_at_partner_head`
and `missionary`, without a content-pack prefix.

Use `arm_over_partner_shoulder` and `hand_on_partner_thigh` for those contacts.
They do not fix a left or right side. `on_partner_left` and `on_partner_right`
still distinguish relative placement when the animation needs it.

For a vocabulary addition, append a record to the existing `tags` array:

```json
{
  "id": "comforting",
  "aliases": ["consoling"],
  "description": "Comforting interaction."
}
```

Check existing IDs and aliases first. Give each addition a clear meaning that
other packs can use, and update the metadata/search checks. Registering a tag
does not apply it to a scene: authors still put it in `tags` or `participant_tags`.
Identical definitions can deduplicate, but different definitions for the same ID
are a conflict. Keeping additions in SceneZOI avoids separate packs defining
the same fact differently. See [contributing](../CONTRIBUTING.md).

The dictionaries use native `tag_dictionary` and `action_dictionary`
declarations through Text_UI/Text. The loader still accepts external dictionary
declarations; the authoring rule for new tags is to add them to SceneZOI.
Action dictionaries can be registered in a pack manifest:

```json
"data_files": [
  {"kind": "action_dictionary", "file": "author/metadata/actions.json"}
]
```

Paths in `data_files` are relative to the manifest and stay within its directory.

An action dictionary uses an `actions` array. Each action requires `id`,
`description` and `content_rating`. Both dictionary types accept optional
`aliases` and namespaced `addon_data`.

```json
{
  "schema_version": 1,
  "id": "author.actions",
  "actions": [
    {
      "id": "author.hand_signal",
      "description": "Gives a hand signal to another participant.",
      "content_rating": "GENERAL"
    }
  ]
}
```

Optional action fields `actor_description`,
`target_description`, `performer_description`, `actor_requirements` and
`target_requirements` explain semantic roles/capabilities. These capability names
are descriptive metadata in v1; no new anatomy-detection system is introduced.
Appearance-body/life-stage/furniture eligibility remains enforced independently.

`sexual_activity` is optional action metadata. Use `non_penetrative` for
external stimulation such as `handjob`, `penetrative_non_coital` for
penetration other than vaginal intercourse such as `fellatio`, and `coital`
for vaginal intercourse. Omit the field for supporting actions, completion
annotations, and definitions that cover both external stimulation and penetration.
The field is independent of `content_rating`. Add-ons can read it through
`get_definitions` and pass the resulting action IDs in scene search criteria.

Core names are global vocabulary. Custom definitions and aliases must use their
owner namespace. Aliases are case-normalized, trimmed, and whitespace/hyphens
normalize to underscores. Canonical IDs are normalized identifiers. Invalid
roles, malformed records and duplicate resolved actions fail validation.
Author builds reject conflicting definitions and ambiguous aliases. The
runtime isolates the affected definitions and dependent scenes.

### Missing scene actions

The same rule applies to actions, scene tags and participant tags. If a
well-formed name has no definition, the builder warns once per scene and
missing name. A tag used by several roles produces one warning. The package
keeps the original declaration so another enabled pack can supply the
definition in game.

At runtime, SceneZOI skips unresolved annotations and logs warnings in
`inzoi_lua.log`. In `mod_inventory.cfg`, look for `unknown_tag_count`
and `unknown_action_count` and their corresponding samples. Search criteria
still require registered names so a typo cannot silently broaden a search.

The scene stays available. Only recognized actions reach scene searches,
add-ons and rating calculation. A scene with no recognized actions remains
unclassified. A search that requires a rating will exclude it. Check warnings
for missing rating-relevant activities before publishing a pack.

At runtime, SceneZOI merges dictionaries from enabled packs. The catalog builder
validates terms against the core dictionaries and the dictionaries supplied
to that build. A native `dependencies` entry alone does not import another
pack's dictionary into a standalone build. For tags in a standalone
build, use the shared core vocabulary. Add missing tags to SceneZOI before
using them in your pack.

SceneZOI curates 95 actions using anatomical canonical names, full-word aliases
and the author's reviewed content ratings. Tail-specific vocabulary is excluded.
These definitions describe activity; they do not add assets or gameplay effects.
`blowjob` resolves to `fellatio`;
`rimjob` resolves to `anilingus`; `hugging`, `embrace` and `embracing` resolve to
`hug`. Unused action ratings remain reviewable defaults.

Use `penis_to_penis_rubbing` (alias `frot`) for mutual penis-to-penis
contact. Set `actor` and `target` to the two distinct participants.
One entry describes the shared action. SceneZOI classifies it as
`EXPLICIT` and `non_penetrative`. For vulva-to-penis contact use
`grinding_penis`. For vulva-to-vulva contact use `tribadism`.

## JSON naming and alias format

Use lowercase words separated by underscores for canonical IDs and aliases:
`anal_fingering`, `finger_anus`, `fingering_anus`, `anus_fingering`. Do not author
spaces, hyphens, camelCase, initials or glued multiword spellings such as
`analfingering` or `fingeranus`. Full-word job compounds are an intentional
exception: `handjob` and `hand_job`, `buttjob` and `butt_job`, `breastjob` and
`breast_job`. Ordinary single words such as `anilingus` remain valid.

Canonical names prefer anatomical/clinical terms. Aliases preserve the same
meaning; broad shorthand such as `sex`, `smothering`, `fingering` or `hj` is not
part of core vocabulary. Holding is not automatically groping. Vulva, vagina,
clitoris, scrotum and testicles are distinct anatomical terms. Authored dictionary
aliases must already use normalized spelling; query normalization remains a
convenience. Neither validator can infer English word boundaries: authors must
follow this convention when adding new single-word-looking IDs.

Custom dictionary IDs/aliases retain their existing owner namespace, for example
`author.gentle_care`. Descriptions and labels use ordinary prose. JSON has no
comments; document the format here rather than adding unsupported fields to a
dictionary. A valid core tag entry is:

```json
{"id":"all_fours","aliases":["on_all_fours","hands_and_knees"],"description":"Posture supported on hands and knees."}
```

## Content rating

`content_rating` is **not an authored scene field**. Each action definition must
use the hardcoded enum `GENERAL`, `SUGGESTIVE`, or `EXPLICIT`. The scene's public
rating is the highest of all its actions: GENERAL < SUGGESTIVE < EXPLICIT.
An affectionate tag cannot lower it. Unknown enum values fail validation.

In group sessions the rating also determines when inZOI’s `IsLovable`
check must pass for every pair. A GENERAL entry with a SUGGESTIVE or
EXPLICIT destination may open even when that destination is hidden.
[Participant requirements and navigation](group-support.md#which-zois-can-use-this-scene)

Scenes without actions remain unclassified, not implicitly GENERAL. Scenes omitting optional action metadata
can still load unrestricted, but rating-restricted searches/sessions exclude them.
Authors must describe all rating-relevant activities; omitted activities cannot
affect a derived rating. These labels classify declared actions, not automatically
detected visuals, voice choices or manual clothing changes.

The examples below include the public [neutral scenes](../packs/scenezoi/scenes/)
and [HZoi-Reference](https://github.com/acepleiades/HZoi-Reference). Read the actual [idle metadata](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/01_standing_idle.json),
[mixed-posture metadata](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/03_male_standing_female_kneeling_fellatio.json) and
[rear-scene metadata](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/04_standing_rear.json) alongside the descriptions. These are
adult-content source examples, not framework assets or a grant to reuse them.
Their metadata describes the production scenes; the reference's rest-pose
placeholder clips do not demonstrate that authored motion.
The [worked guide](content-examples.md#distinguish-scene-facts-from-role-facts)
traces the two directed hugs and separate scene/role scopes.

| Scenes | Whole-scene tags | Role facts and directed actions |
| --- | --- | --- |
| Framework standing hub; HZoi standing idle | affectionate, standing, eye_contact | Both standing and mutually hugging. Female leans against male, right hand on his chest and left hand on his lower back. He holds her lower back. |
| Sofa hub and HZoi sofa idle | affectionate, sitting, eye_contact | The female role rests both hands just above the knees. One `holding_thigh` entry has `female` as both actor and target. |
| Both bed hubs and HZoi bed idles | affectionate, lying | The pair hug. He holds her lower back (`holding_waist`) and she rests her hand on his chest (`holding_chest`). |
| [Shower hub](furniture.md#shower-booths) | affectionate, standing, eye_contact | The pair hug. He holds her waist (`holding_waist`) and she rests both hands on his chest (`holding_chest`). Each hold covers both hands. |
| HZoi standing handjob | standing, eye_contact, intimate | Female eager/devoted presentation; female-to-male handjob; mutual hugs and waist holding. |
| HZoi standing/kneeling fellatio | eye_contact | Male standing upright and pleased, female kneeling and looking up. The male rests his left hand on his own thigh. |
| HZoi standing rear | standing | Female facing away and bent forward; male behind her, performing vaginal penetration and holding her waist and wrist. |

In these examples, the idle and hub scenes are GENERAL and the activity scenes are EXPLICIT.
`fellatio`, `spanking` and `gesture` are not core tags: the first two activities
are represented by actions, and the last was too broad. Static contact such as
`hand_on_partner_chest`, `head_on_partner_shoulder` or `leg_over_partner_leg`
describes a pose. Explicit holding/hugging activity is a directed action.
See [holding a body region](#holding-a-body-region) for supported grip names.
Mood tags such as `eager`, `devoted`, `pleased` and `intimate` record the author's
description of the presentation, not participant personality or gameplay eligibility.

The existing scene roles happen to be named male/female; the schema supports
arbitrary roles and repeated appearance bodies. Existing asset tracks, alignment,
gaze, sounds and runtime directives were not changed by these annotations.

See [add-on API](addons.md) for queries, random selection and lifetime restrictions.


## Describe the pose, not a culturally named position

Core tags favor observable posture, orientation, relative placement and contact.
A reader or AI speech add-on should be able to combine those facts with directed
actions without knowing an English sexual-position nickname. Named-position
labels vary across communities and are not a universal description of movement.
The bare IDs `anvil`, `bodyguard`, `butterfly`, `cowgirl`, `reverse_cowgirl`,
`doggy_style`, `mating_press` and `spooning` are not registered,
including their position-name aliases. No core query silently expands those
names into a guessed combination.

The shared `missionary` tag describes a face-to-face position with one
participant on their back and the other above and between their legs. It does
not expand into inferred role tags, actions or gameplay behavior. Describe the
participants' individual posture and contact as well, and let directed actions
determine the content rating.

New tag definitions belong in SceneZOI's shared dictionary. A speech add-on can
derive its own localized position labels from these facts without defining
another tag vocabulary. Propose missing shared concepts through a pull request.
Do not infer a named position from unrelated tags or apply it automatically.

The vocabulary review used 290 OARE and 272 OA3PP scene files as input. Their pack
IDs and legacy concatenated spellings are not universal core vocabulary. The
current dictionary contains 79 tags. Romantic, platonic, affectionate and cuddling
remain separate concepts with no implied hierarchy.

### Author role-specific facts

Use `participant_tags` for each role's posture/contact and `tags` for whole-scene
descriptors. `facing_partner`, `facing_away` and `facing_same_direction` describe
torso orientation, independently of head/gaze or `eye_contact`. `knees_near_chest`,
`knees_near_shoulders` and `thighs_against_torso` refer to that participant's own
body. `on_top`/`on_bottom` describe relative placement, not dominance, gender or
which role performs the movement. Actor/target/performer retain their independent
action meanings; no posture changes those assignments.

For partner-relative tags, the intended partner is the other role in the relevant
directed action. In larger rosters, inspect that action's actor/target to resolve
the pair. Unary participant tags alone cannot represent multiple contradictory
relationships for one role; ambiguous group cases need an add-on's explicit
interpretation or namespaced metadata. No new relational schema or automatic
position classifier is introduced by this vocabulary update.

### Worked descriptions

These are illustrative variants, not universal definitions or visual assertions
about the existing animations. Author only facts actually depicted. Add-ons may
interpret these facts in their own language and terminology.

| Familiar review label | Facts to describe instead |
| --- | --- |
| Mating press | Receiving role `lying_on_back`, `legs_raised`, `knees_near_shoulders`, `thighs_against_torso`; penetrating role `on_top`; directed penetration action. |
| Reverse cowgirl | Receiving role `on_top`, `straddling_partner`, `facing_away`; other role `lying_on_back`, `on_bottom`; performer can be receiving role. Add `kneeling`, `sitting` or leaning tags only for the actual variant. |
| Cowgirl | Receiving role `on_top`, `straddling_partner`, `facing_partner`; other role `lying_on_back`, `on_bottom`. |
| Rear entry on hands and knees | Receiving role `all_fours`, `facing_away`; other role `behind_partner`; specify the actual action separately. |
| Missionary | Receiving role `lying_on_back`, `on_bottom`; other role `on_top`, `between_partner_legs`; torso orientation toward the partner. |
| Butterfly / surface-edge variant | Receiving role `lying_on_back`, `at_surface_edge`, `torso_supported_by_surface`, with the actual leg posture; other role between the partner's legs. |
| Anvil / raised-leg variant | Receiving role `lying_on_back`, `legs_raised`, `knees_near_shoulders`; describe the other role's actual posture and action. |
| Bodyguard / standing rear-contact variant | Both `standing`; one `behind_partner`, optionally `chest_against_partner_back`; other `facing_away`. |
| Spooning / side-by-side contact | Both `lying_on_side`, `facing_same_direction`; one `behind_partner`, optionally `chest_against_partner_back`; the other `in_front_of_partner`. Author a hug/other action only if depicted. |

Full [metadata fragments](examples/descriptive-metadata.json) include nine worked
examples. They contain no animation assets and are not installed playable scenes.
Search uses the same `participant_tags` and `action_filters` predicates as session
restrictions; an add-on can require facts on the penetration target rather than
assuming a female role name or player/NPC status. Missing facts do not match.

`idle` does not imply GENERAL or a starting hub; `transition` does not set node
kind; `undressing` does not change outfits. Tags do not determine content ratings.
Describe what each animation depicts. Registering a tag makes the term
available for authors and queries. To apply it to a scene, include it in
`tags` or `participant_tags`.
