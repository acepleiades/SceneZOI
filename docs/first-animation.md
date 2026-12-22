# Make your first SceneZOI animation

**Already know a scene like yours?** Send your AI agent a link from the public
[HZoi Reference collection](https://github.com/acepleiades/HZoi-Reference/tree/main/packs/hzoi/scenes)
and describe just the differences.

> It's like [HZoi Sofa Idle](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/10_sofa_idle.json),
> except she rests both hands on his thigh instead of her own.

If you have your clips ready, jump to the [short prompt](#start-with-a-similar-scene).
If you're inventing a scene from scratch, [describe it in your own words](#start-from-scratch).
The [full questionnaire](#questionnaire-for-sexually-explicit-animations) is optional.

**Still animating?** Start with the scene you want to make. The steps below
take you from a Maya or Blender rig to a scene you can play in game. You can
make a short practice loop first if you like. An agent with this guide, the
SceneZOI repository and a working copy of your pack can help with the rig,
FBX imports, scene JSON and packaging.

For feedback on your animation or help with rigging, export and packaging, ask
in the [OStim/SceneZOI Community Discord server](https://discord.gg/RECvhVaRcU).

## 1. Install the tools and open a rig

Choose one animation editor. Both have ready-made inZOI rigs and exporters.

| Editor | Download and setup |
| --- | --- |
| **Blender** | Download Blender and check the rig post for its supported version. Open a supplied `.blend` animation rig, save a working copy, and install and enable `inzoi_motion_export.py` from Blender's Add-ons preferences. [Blender releases](https://www.blender.org/releases/) · [inZOI Blender rigs and exporter](https://www.patreon.com/skyrimaceanimations/posts/inzoi-blender-172792014) |
| **Maya** | Get Maya from Autodesk. The rigs were authored in Maya 2026. Open the paired `.ma` file and save a working copy. Extract the exporter ZIP and drag `inzoi_animation_export.py` into the viewport to add the **inZOI Export** button to the **SceneZOI** shelf. Use Display Layers to show the controls and meshes you need. For a seated scene, open the paired rig with the furniture reference box. [Autodesk Maya](https://www.autodesk.com/products/maya/free-trial) · [inZOI Maya rigs, exporter and linking tool](https://www.patreon.com/skyrimaceanimations/posts/inzoi-maya-rigs-173172317) |

For import and packaging, install the inZOI ModKit on Windows. Get the packaged
SceneZOI release for testing and the repository source for the authoring tools.
Create and register a separate ModKit project for your pack. [inZOI ModKit](https://store.epicgames.com/p/inzoi-modkit) · [SceneZOI releases](https://github.com/acepleiades/SceneZOI/releases/latest) · [Content-pack setup](authoring.md#files-and-native-project)

### Watch someone animate a rig

These videos use practice rigs. Watch how the animator poses controls, places
keyframes, and checks weight and foot contact. Use the inZOI rig's own exporter
when you get to step 4.

**Blender.** Joey Carlino demonstrates a walk cycle, starting with the rig
controls and contact poses.

[![Watch Joey Carlino animate a Blender character rig](https://i.ytimg.com/vi/nRtT7Gr6S2o/hqdefault.jpg)](https://www.youtube.com/watch?v=nRtT7Gr6S2o)

**Maya.** Alan Balodi demonstrates a walk cycle in Maya 2026 using a character
rig, with attention to timing, weight and contact.

[![Watch Alan Balodi animate a Maya character rig](https://i.ytimg.com/vi/BuaKrg8i0ZI/hqdefault.jpg)](https://www.youtube.com/watch?v=BuaKrg8i0ZI)

## 2. Set up your cast

Give each character a role name such as `initiator`, `partner` or `observer`.
Specify the appearance body for each role separately. A role name identifies
who does what and which FBX belongs to that character.

For two male bodies, two female bodies, or a scene with three or more characters,
ask the agent to assemble the cast in a copy of the rig scene. For example:

> Set up three characters in this rig file. Use male bodies for `initiator` and
> `partner` and a female body for `observer`. Give each character its own
> controls, skeleton and unique namespace or names. Preserve the inZOI skeleton
> hierarchy, proportions and scale, and keep all three in the same scene
> coordinate system. Confirm each character moves independently and can be
> selected for a separate export. Save a new file.

All participants in a scene stay bound to their roles until Exit. The in-game
debug picker supports up to three Zois. For larger casts, use an add-on and the
public API. A same-body or group scene needs a compatible entry or hub with the
same roster and placement context. For a same-body pair or a trio, a loop with
`starting_hub: true` and matching participant requirements gives you a direct
debug-picker entry. [Participant setup](group-support.md) · [Scene entry and hub extensions](package-split.md#roles-entry-and-extensions) · [Add-on API](addons.md)

## 3. Animate the scene

1. Set a frame rate and range for the scene. Use one timeline and a shared
   coordinate origin for all characters. A keyframe saves a control's pose at
   a point on that timeline. Key the starting pose, the main action and the
   ending pose with the supplied rig controls. Play through the motion between
   those keys and adjust their timing before adding details.
2. For a loop, match the final pose to the opening pose and scrub across the
   seam. For a paired or group scene, check contacts from multiple angles and
   scrub between key poses to catch hand drift, foot sliding and clipping.
   For sexual animations, check penetration and hand placement throughout the
   cycle, including the deepest and shallowest positions. For furniture, check
   the pose against the intended furniture reference.
   [Furniture authoring](furniture.md)
3. Preview the whole scene and save a short playblast or screen recording. If
   something looks wrong, give the agent the file, affected role, exact frame
   range, expected motion, and a clip of the problem. Ask it to compare the
   keyed controls, evaluated skeleton and exported or imported playback to
   identify where the mismatch first appears.

**Plan for Hand Placement while you animate.** For each sustained hold,
write down whose palm touches which region on which Zoi. Start the palm
close to the intended surface and facing it. Scrub the whole loop to check
the contact and finger curl. A passing reach can look like a hold in a
single frame.

**Use the matching [holding action](scene-metadata.md#holding-a-body-region)
in the scene JSON.** SceneZOI only adjusts declared, supported holds.
For example, both hands on one waist need just one `holding_waist` action.
See [how to declare a hold](authoring.md#hand-placement).

If you want a scripted climax response, note the **basic cycle** of the
thrust or stroke and where the deepest pose lands inside it. You can layer
slower changes in posture or hand placement over that rhythm across the
longer loop. Record timing from the exported clip at 1× so the response
can slow the motion around the right pose.
[Basic and gradual cycles](dictionary.md#motion-and-timing) ·
[Set up a procedural completion response](completion-effects.md#add-a-response-to-your-scene)

## 4. Export each participant

### Export the Zoi bodies

- **Blender.** Select a character's original Zoi armature, press **F3**, and
  choose **Export inZOI Motion Animation (150 Bones)**. Repeat for each role.
- **Maya.** In the **SceneZOI** shelf tab, click **inZOI Export** and choose
  **Zoi — 150 body bones**. Select the character's skeleton, confirm the start
  and end frames, and click **Export animation FBX…**. Repeat for each role.

Use the current exporter for the 150-bone body profile. It captures the evaluated
motion and corrective joints. Corrective motion comes from the rig or the source
clip, and the exported FBX preserves that motion.

### Export male genitals and other skeletal attachments

If you only animated the Zois' bodies, [skip to importing the tracks](#import-the-tracks-and-connect-them-to-the-scene).

For an adult content pack, **male genitals are a separate skeletal mesh with
their own animation track** in the supplied HZoi rigs. Exporting the male Zoi's
body does not export the male genitals, even when you animated both together
in the same editor scene. SceneZOI itself is all-ages; content packs can supply
adult meshes and animations.

For example, a scene with a male Zoi, a female Zoi and animated male genitals
needs three animation FBXs:

| FBX example | What to export |
| --- | --- |
| `my_scene_male.fbx` | The male Zoi's body skeleton, using the 150-bone body exporter. |
| `my_scene_female.fbx` | The female Zoi's body skeleton, using the 150-bone body exporter. |
| `my_scene_male_genitals.fbx` | The separate male genitals skeleton, using the attachment exporter. |

The male genitals track belongs to an attachment on the male role. It is not
another participant. Export another attachment track for each additional
animated skeletal mesh, such as a tongue.

For male genitals, I recommend using **HZoi_MaleAnatomy_v1.2.zip** from the
[rigs and male genitals asset post](https://www.patreon.com/skyrimaceanimations/posts/inzoi-blender-172792014).
It supplies the same mesh used by HZoi and by both the Maya and Blender rigs.
You can package your own copy and select it explicitly in your scenes, so
players do not need HZoi or its fallback attachment. The asset works with both
editors even though the download is hosted on the Blender rigs post.
[Set up your pack without HZoi](authoring.md#how-do-i-make-my-animation-pack-independent-of-hzois-fallback-penis).

**Maya: export the male genitals.**

1. In Display Layers, show **Male_Anatomy_Skeleton** in the supplied paired rig.
   Select any original bone of that skeleton, rather than a control object or
   a bone of the male Zoi's body.
2. Click **inZOI Export** in the **SceneZOI** shelf tab. Choose **Other skeletal
   mesh — anatomy, tongue, props…**, then click **Choose skeleton from selected bone**.
3. Check the displayed skeleton, use the same **Start / End** frames as the body
   exports, and click **Export animation FBX…**. The exporter selects the whole
   attachment skeleton, including its required root, rather than only the bone
   you clicked. The supplied rig's saved attachment setup is applied automatically;
   you do not need to reset your pose before exporting.

**Blender: export the male genitals.**

1. Install and enable **`inzoi_anatomy_export.py`** as well as the body exporter.
   This Blender add-on is included in the shared authoring kit linked above.
2. Select the original male genitals armature, named **root** in the supplied
   rig. Do not select the mesh, the ARP controls, or the Zoi's body armature.
3. Press **F3**, choose **Export HZoi Male Anatomy Animation**, and export with
   the same frame range and scene FPS as the body tracks.

For the supplied male genitals, these exporters keep the attachment's root and
`pelvis` at their reference transforms while preserving the local deformation.
SceneZOI attaches the mesh to the Zoi's moving pelvis in game. Including that
same movement again in the attachment clip would move it twice. Keep the full
attachment hierarchy; do not delete its root or `pelvis` to try to fix alignment.

**Tongues and other meshes follow the same separate-track workflow**, using
their own skeletons. In Maya, use **Other skeletal mesh — anatomy, tongue,
props…** and select a bone of that mesh's skeleton. A custom attachment that
follows a Zoi needs its neutral attachment setup recorded when its rig is built;
without that setup, the exporter preserves its authored root movement. In
Blender, use an exporter appropriate to that mesh: `inzoi_anatomy_export.py`
checks the HZoi male genitals hierarchy and does not export arbitrary skeletons.

### Import the tracks and connect them to the scene

Export every body and attachment track with the **same frame range and FPS**.
In ModKit, use **Import Only Animations** and choose the skeleton that belongs
to the mesh being animated:

- Zoi body clips: **SK_Base**.
- HZoi male genitals clips: **HZoi_MaleAnatomy_Skeleton**, supplied with the
  male genitals authoring kit. Import or migrate the mesh and skeleton into
  your ModKit project before importing its animation clips.
- Tongues and other attachments: that mesh's own compatible skeleton.

Installing HZoi in the game does not install its editable ModKit assets. Use
the authoring kit when you need its mesh and skeleton in your own project.

Keep import translation and rotation offsets at zero, scale at 1, and skeleton
reference-pose updates off. Preview each imported clip on its intended mesh and
confirm their play lengths agree before authoring the scene duration.

In the scene JSON, `tracks` maps each role to its **body** clip. Supply the male
genitals or tongue clip through the attachment's `animation` field, or through
a coverage attachment profile's `node_animations` map. Give the agent the attachment's
mesh, skeleton, owning role and exported clip so it can configure the binding.
[Male genitals setup and import walkthrough](https://github.com/acepleiades/HZoi-Reference/blob/main/docs/standalone-anatomy.md)
· [Animated tongue example](facial-poses.md#select-the-pose-and-attach-an-animated-mesh)
· [Attachment and coverage profiles](package-split.md#presentation-and-compatibility-profiles)

If you are porting an animation and have no separate male genitals or tongue
track, you can still attach the mesh and use its rest pose or fixed bone angles
for that scene. Use a separate animation clip when it needs movement of its own.
[Port an animation without a separate attachment track](authoring.md#port-an-animation-without-a-separate-attachment-track)

## 5. Describe the scene for the agent

### Start with a similar scene

Pick the closest [HZoi Reference scene](content-examples.md#choose-a-scene-to-start-from)
and share its link or scene ID with your agent. Give it this guide, your pack
and your clips or import records. A preview helps if a pose is hard to describe.
Here's a complete request using [HZoi Sofa Idle](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/10_sofa_idle.json)
and example filenames.

```text
Add “Quiet Evening” to my pack. It's like HZoi Reference's hzoi.sofa_idle.
Use my evening_male.fbx and evening_female.fbx. Keep the seating and eye contact.
She rests both hands on his thigh instead of her own.
Open it from SceneZOI's sofa menu. The only button I want in the scene is Return.
Check the result against my clips and tell me what to try in game.
```

“His thigh” tells the agent exactly what to change. She still performs the
[hold](authoring.md#hand-placement), but now he's the target. Describe any
other changes the same way, such as “he stays silent” or “make it available
on single beds too.”

HZoi Reference has the scene definitions, rest-pose clips and silent audio.
Your pack uses its own scene ID and imported motion. Studying an example
doesn't make HZoi a requirement. If you want to use its actual sounds or
other resources, [tell the agent which ones](authoring.md#reuse-hzoi-resources-through-a-dependency).

Once the agent has [checked the scene](#how-the-agent-should-use-the-answers),
[package and test it](#6-package-and-test-in-game).

### Start from scratch

Describe who is there, where the scene takes place, what the player sees
and how it ends. For example, you could send this with your clips.

> Add “Stargazing” to my pack's standing menu. The two Zois stand side by
> side looking up. She rests her hand on his shoulder throughout the loop.
> Keep their outfits on. No voices or sound effects. Return takes them back
> to the standing menu.

You can refine one detail at a time. If your scene tracks progress, describe
[what each meter measures](#other-scene-tasks) and what happens when it fills.

### Questionnaire for sexually explicit animations

Use this as a checklist, answer a few questions by number, or copy the full
template for a detailed brief. You can combine any answers with a reference
scene. For example, to change only the voices and meter speeds, answer **14**
and **18**.

| I want to specify… | Questions |
| --- | --- |
| Clips, cast and placement | 1–5 |
| Actions, posture and hand contact | 6–9 |
| Outfits, attachments, gaze, expressions and voices | 10–14 |
| Timing and sound effects | 15–17 |
| Excitement, reactions and climax transitions | 18–23 |
| Menu buttons, translations and delivery | 24–25 |

<details>
<summary>Show all 25 questions and sample answers</summary>

Use **none** to switch something off, **match [scene]** to reuse a choice,
and **check the files** for facts the agent can measure. Keep role names
consistent. Repeat the relevant answers for each role, action or variation.

Here are three sample answers for [Standing Handjob](content-examples.md#connect-progress-to-independent-responses).

> **14.** She uses the breathing voice. He stays silent.
>
> **16.** Use HZoi's kutyu sound on contact, between her right hand and his pelvis. She owns the sound.
>
> **18.** He gains 1 point per second up to 100%. She gains 0.5 up to 50%. Only he can finish here.

```text
Please turn my notes into SceneZOI scene JSON for my pack. Read step 5 of
docs/first-animation.md in SceneZOI, including the checks after this form.
Inspect my pack and clips. If I named a reference, follow it where it fits
my scene and give my changes priority. Ask about any remaining decisions
that affect the result in one message. Never guess asset paths, resource
IDs, anatomy, actions or timing.

Scene and clips
1. Which pack and project are we working in? What should players see as
   the scene name? Is this a new scene, an edit or a variation of another?
2. Which existing scene should guide the setup? What should differ? Which
   resources may come from HZoi or another pack? Which libraries are optional?
3. Is this a loop or a one-shot transition? Where are its clips and preview?
   What are the first and last frames, FPS and imported length in seconds?
4. Who is in the scene? For each adult role, which body, rig, eligibility
   requirements and body clip go together? Whose position anchors the scene?
5. Is it free-standing, on a single bed, queen bed or sofa, or in a shower
   booth? Which versions do you need? Where is the support plane in the
   game clips, in cm, and how should the cast face or line up with the hub?

Actions and contact
6. What happens at the start, through one basic cycle and at the end?
   What changes over the longer loop? What mood applies to the whole scene?
7. For each role, what is their posture and attitude? Which way do they face,
   where are they relative to each partner, and what supports their weight?
   Which contacts stay fixed, move or break? Which side is involved?
8. What sexual activity is actually shown? For each act, who does what to
   whom or to themselves? Which body parts or props are involved? Is there
   external stimulation, oral contact or penetration? Where and by what?
   Who drives the movement, the giver, the receiver or both?
9. What else happens at the same time, such as kissing or embracing? Is it
   reciprocated? For each hand, whose body does the palm touch, where does
   it rest and does the contact last through the loop? Include hands resting
   on the Zoi's own body or on another hand.

Appearance and sound, for each role
10. What should come off and what should stay on? Consider one-piece outfits,
    swimwear, underwear, stockings, shoes and accessories separately.
11. Which anatomy, tongue or prop meshes belong to this role? When should
    each appear? Which profile or mesh, skeleton and attachment point does
    it use? Does it have a separate clip, fixed angles or a rest pose?
12. Where should the eyes look? Name the role and body part, or say forward.
    Is eye contact mutual? What head or eye movement is already animated?
13. What expression should play (e.g. Pleasure or Kiss)? Should any part of
    the face hold a fixed pose, such as an open mouth?
14. What should we hear from this role during playback (e.g. breathing,
    kissing, sex, fellatio or silence)? Should that change in another clip?

Rhythm and effects
15. At normal speed, how many basic strokes or thrusts fit in a full loop?
    Which frames mark the start, peak and next start of one cycle? If the
    rhythm changes, when does each peak occur?
16. For each sound effect, what should play (e.g. piston, kutyu or kiss),
    which role owns it and where should it sound from? Should it repeat
    continuously with a gap or play on contact?
17. For contact, which two moving points should trigger it? Give the roles,
    body parts and sides. How many sounds should occur per loop, and when?
    Any volume, spacing or sensitivity adjustments to the reference?

Excitement and orgasm
18. For each role, should Excitement rise, hold, decay or decrease? At what
    rate and up to what percentage? Who can reach orgasm in this loop?
19. When each eligible role finishes, should the loop continue, slow down,
    or switch to another clip? How many cycles should slow, and at what pose?
20. Should that role's legs shake? How strongly, how soon, for how long and
    in how many bursts? Should it also happen during a climax transition?
21. Who should make a vocal response to that orgasm, if anyone? Which reaction
    should each speaker give? If two reactions compete, which takes priority?
22. Should a separate one-shot sound play? Which sound, from which part of
    the completing role, and at what volume?
23. If there's a climax clip, which roles and tracks does it use, what changes
    during it, and which loop should follow it for each starting variation?

Menus and delivery
24. How should players reach each loop? Is it a debug entry or does a hub
    or scene offer it? What buttons should it offer? Where does Return... lead?
    Which choices need custom captions or a particular order?
25. Which languages should the titles and buttons support? Should the agent
    edit the pack directly or return ready-to-save files in chat?

Produce one complete scene per JSON file. Give the paths and include any
edits needed for entry links, attachment profiles, dependencies and
translations. Edit only the requested pack. Check the result against SceneZOI.
Summarize the derived rating, route through the menus and each role's
completion behavior. Tell me what still needs testing.
```

</details>

### How the agent should use the answers

Whether you sent a short prompt or a detailed brief, the agent can check the
technical details below. Ask it to flag anything it can't verify from the
files, especially changes that would introduce a new dependency.

<details>
<summary>Show the checks for scene JSON, timing, resources and navigation</summary>

- **Match the clips and the entry.** Resolve each body FBX to its imported
  Unreal object path in `tracks`. Verify `duration` and `fps` against the
  imports. Keep role IDs, bodies, rig ages and furniture compatible along
  the route. Check life stages separately from rig age. Follow the hub's
  `is_lovable` convention. Native pair eligibility still applies. Use a
  separate scene ID for each supported bed kind, even when they share clips.
  Check the exported support plane against the hub. For optional libraries,
  check whether the scene needs `hide_if_tracks_missing`.
  [Participants](group-support.md) ·
  [Furniture](furniture.md) · [Optional tracks](authoring.md#optional-animation-assets)
- **Describe what's visible.** Look up [tags](../packs/scenezoi/metadata/tags.json)
  and [actions](../packs/scenezoi/metadata/actions.json). Put shared facts in
  `tags` and individual posture, orientation and contact in `participant_tags`.
  Use each action's definition for `actor` and `target`. The role driving the
  motion is the `performer`, which can be the target. For self-directed acts,
  all three can be the same role. Record both directions of a reciprocal act.
  If both drive one directed act, keep its direction and record each performer.
  Report the highest action rating. Omit `content_rating` from scene JSON.
  Check the actions against the described activity. An `intimate` mood alone
  cannot classify a scene as Explicit. Flag missing vocabulary or an
  unexpected rating for review.
  [Metadata and ratings](scene-metadata.md)
- **Declare the holds.** Map each sustained contact to the exact
  [holding action](scene-metadata.md#holding-a-body-region). Use the hand's
  owner as `actor` and the owner of the touched region as `target`.
  Combine both hands only when actor, target and region all match.
  Preserve descriptive holds such as `holding_wrist` for add-ons.
- **Set up each role.** Map clothing to `outfits`. If swimwear should stay on,
  set [`preserve_swimwear`](tier1-contracts.md#outfits-and-appearance) on that role.
  Bind each attachment to its owner. Check profile `node_animations` for every new scene ID. Forward
  gaze means omitting that role from `gaze`. Eye contact needs two targets.
  Check each expression context, optional `facial_pose`, voice context and
  response against its provider. [Attachments](content-examples.md#trace-an-attachment-through-its-profiles) ·
  [Gaze](gaze.md) · [Expressions](expressions.md) · [Facial poses](facial-poses.md) ·
  [Voices](voices.md) · [HZoi resources](authoring.md#reuse-hzoi-resources-through-a-dependency)
- **Check the beat.** For example, frames 1–601 at 60 fps span 10 seconds.
  A cycle from 1 to 121 with a peak at 61 gives `cycles_per_second` 0.5 and
  `peak_phase` 0.5. For uneven cycles use `peak_times` in seconds from the
  first frame, excluding the repeated endpoint. For each `sfx` emitter, check
  its source separately from its detector. For `bone_distance`, choose points
  that approach and separate once per intended sound. Check the count over the
  loop seam. Five motion cycles can produce extra distance reversals.
  [Movement timing](completion-effects.md#regular-movement-timing) · [Sound effects](sfx.md)
- **Follow each completion.** In `tasks`, `rate` is points per game second.
  Zero holds progress, omission allows decay and a cap below 100% limits
  gain. Key `task_completion_voices` and `task_completion_sounds` by the
  completing role and `excitement`. Name each speaker separately. An authored
  `task_completion_routes` entry takes precedence over procedural effects.
  For a shake during that transition, set `during_transition` in the source
  loop's enabled `completion_responses` shake. A transition has empty
  `navigation` and one fixed `destination`. Use distinct transition IDs when
  one clip returns to different variations. [Scene tasks](scene-tasks.md) ·
  [Completion effects](completion-effects.md) · [Solo example](content-examples.md#follow-a-solo-task-into-a-transition)
- **Check the whole route.** Follow the pack's naming and menu conventions.
  Add the incoming link or hub extension where needed. Lower `priority`
  values appear first. HZoi gives **Return...** priority `-1000`. Check each
  path back and keep English fallbacks. Validate the pack with the catalog builder
  when the project is available. Report unresolved dependencies and separate
  file checks from playback checks. [Pack setup](authoring.md#files-and-native-project) ·
  [Button order](authoring.md#order-the-navigation-buttons) · [Localization](localization.md) ·
  [Worked HZoi examples](content-examples.md)

</details>

### Other scene tasks

A non-sexual example is vampire feeding, inspired by *Vampire: The Masquerade
— Bloodlines*. The vampire could fill a **Feeding** task while the target fills
a **Blood Depletion** task. A gameplay mod could let the player stop before the
target is drained, or kill the target when Blood Depletion completes. SceneZOI
provides synchronized animation, task progress and completion events; the
gameplay mod implements feeding rules and consequences.
[Add-on authoring](addon-authoring.md) · [Task events](addons.md#events-and-ownership)

## 6. Package and test in-game

Stage the scene JSON, check the imported asset paths and durations, and
package the mod using the owned-payload filter. An agent can handle these steps
with the project and scene brief you supplied. The authoring
guide shows how to create the manifest and register the scene files. The
packaging guide covers the isolated ModKit export and filtering.
[Authoring and staging](authoring.md#files-and-native-project) · [Packaging](development.md#isolated-packaging)

Install the filtered test build alongside SceneZOI and any declared
dependencies. Use the intended entry or turn on **SceneZOI manual start**
under **Debug** in Scene Settings for a compatible picker test. Check that each
Zoi plays the right role, the tracks stay aligned through the loop, gaze and
audio behave as intended, and **Exit** returns everyone to gameplay.
For scenes with holds, compare [Hand Placement](settings.md#hand-placement)
off and on. Try different body shapes and change clothing over the contact area.

If a problem appears only in-game, give the agent the scene ID, roster, reproduction
steps, and a short recording or diagnostic log. [Player setup](../README.md#player-downloads) · [In-game validation](development.md#in-game-validation)
