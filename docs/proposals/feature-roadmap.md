# SceneZOI feature roadmap

These are proposed features for SceneZOI and its companion mods. The priorities
reflect what we'd like to try first. Difficulty estimates include integration
with inZOI. **Investigate further** means we still need to decide whether the
feature improves the experience. **Future** means there's a dependency to resolve.

| Priority | Feature | Difficulty | Proposed project |
| --- | --- | --- | --- |
| High | [Fluid effects and ejaculation](#fluid-effects-and-ejaculation) | High | SceneZOI Physiology |
| High | [Audio-driven mouth movements](#audio-driven-mouth-movements) | Medium | SceneZOI |
| High | [Sweat and blushing](#sweat-and-blushing) | Medium–High | SceneZOI Physiology |
| Medium | [Dynamic Hand Placement](#dynamic-hand-placement) | High | SceneZOI |
| Medium | [Automatic kissing alignment](#automatic-kissing-alignment) | High | SceneZOI |
| Medium | [Enhanced climax expressions](#enhanced-climax-expressions) | Medium | SceneZOI / HZoi |
| Low | [Task progress locking](#task-progress-locking) | Low | SceneZOI |
| Low | [Scene search and favorites](#scene-search-and-favorites) | Low–Medium | SceneZOI |
| Investigate further | [Afterglow](#afterglow) | Low–Medium | HZoi / HZoi Gameplay |
| Investigate further | [Procedural breathing](#procedural-breathing) | Medium | SceneZOI |
| Future | [Procedural penis animations](#procedural-penis-animations) | Very high | HZoi |
| Future | [Contact-driven body deformation](#contact-driven-body-deformation) | Very high | SceneZOI / ZoiBits |

SceneZOI would provide reusable playback, contact and UI features. HZoi would
supply the animation and expression data. HZoi Gameplay would decide how an
encounter unfolds. **SceneZOI Physiology** is a proposed optional add-on for
visual effects. The linked implementations show approaches to study. Each
proposal below includes a first check for inZOI.

## High priority

### Fluid effects and ejaculation

Start with a short burst of particles from the animated attachment. Use the
completing Zoi, the action and the protection state captured at
[task completion](../scene-tasks.md#completion-and-subscriptions) to decide
whether an external effect fits. Check that one completion produces one
sequence of bursts, including when the player switches scenes immediately.
Test external, internal and protected finishes separately.

First verify that a packaged Niagara effect can follow the attachment, pause
with the game and stop on Exit. Then test whether a mark can follow moving
skin through an outfit change, fade over time and wash off in the shower.

- OStimGTA separates the timing of individual bursts from the decision to emit an external jet. SceneZOI Pregnancy shows where to read the committed protection state. [Burst timing and context](https://github.com/charleskleinman/OStimGTA/blob/db767797ff92375e556be7908c1d419845ebb2e2/src/physiology_engine.h#L383-L477) · [Protection snapshot](https://github.com/acepleiades/SceneZOI-Pregnancy/blob/bc7c6b748a01f882fb3a09dc842572626f100f93/workspace/lua/B2/SceneZOIPregnancy/Observer.lua#L16-L28)
- DarkPlaces traces a particle's path between frames, then updates marks on animated triangles as the mesh moves. That technique needs stable triangle identities. Check them again when inZOI rebuilds a body or changes its level of detail. [Particle impacts](https://github.com/DarkPlacesEngine/DarkPlaces/blob/7b54385c2161305be1d9d94db14db5cd61f9bd81/cl_particles.c#L2984-L3016) · [Moving and fading marks](https://github.com/DarkPlacesEngine/DarkPlaces/blob/7b54385c2161305be1d9d94db14db5cd61f9bd81/gl_rmain.c#L9548-L9673)

### Audio-driven mouth movements

Analyze each voice recording during packaging. Save a timed curve for jaw
opening and lip rounding. During playback follow the [voice clip's clock](../voices.md#playback-and-ownership)
so changing the scene speed keeps the mouth in sync. Let a required
[facial pose](../facial-poses.md) retain control of the joints it needs.

Compare a quiet breath, a sustained moan and a short spoken line. Interrupt
one clip with a higher-priority response and check that the mouth follows the
new clip without snapping or disturbing the eyes.

- OStimGTA samples the audio every 20 ms and smooths speech and sustained vocalizations differently. Rhubarb Lip Sync demonstrates how to store timed mouth shapes alongside a recording. [Audio analysis](https://github.com/charleskleinman/OStimGTA/blob/db767797ff92375e556be7908c1d419845ebb2e2/src/audio_engine.h#L30-L251) · [Rhubarb JSON export](https://github.com/DanielSWolf/rhubarb-lip-sync/blob/db4fcbfa0c515ffff42148a5cce66cb5ab16e96e/rhubarb/src/exporters/json-exporter.cpp#L19-L37)

### Sweat and blushing

Let exertion build up a sheen on the skin while excitement brings color to
the face. Give each effect its own intensity and recovery time. First check
whether the ModKit lets us adjust and restore one Zoi's material parameters
on both stock and custom bodies. Compare two Zois sharing a material and
confirm that only the intended one changes.

- OStimGTA models the buildup and recovery of sweat and blush independently. Skyrim's SkinFlow shows a more ambitious second step where droplets merge, cross texture seams and leave trails that dry separately. [Sweat and blush curves](https://github.com/charleskleinman/OStimGTA/blob/db767797ff92375e556be7908c1d419845ebb2e2/src/physiology_engine.h#L558-L631) · [SkinFlow droplet shader](https://github.com/YoucefNabil/SkinFlow/blob/aa0e91766d0a2fbb7dca9357b1f76afb828afce2/plugin/data/SKSE/Plugins/SkinFlow/Flow.hlsl#L171-L239)

## Medium priority

### Dynamic Hand Placement

Extend [the current fit at scene entry](../scene-metadata.md#which-holds-adjust-the-pose)
to a hand that approaches a thigh, slides along it and lifts away. Try baking
contact intervals at export using the animation and declared holds. Let
authors inspect or adjust the detected intervals.

Measure gaps, clipping and sliding over a complete loop on different bodies.
Check the frame where the hand lifts away and the seam where the loop repeats.
A stationary grip should stay as steady as it is today.

- OStimGTA penalizes rapid changes of contact target and filters out short contacts. The ozz-animation foot placement sample shows how to soften a two-bone correction and blend it with the original pose. [Contact detection](https://github.com/charleskleinman/OStimGTA/blob/db767797ff92375e556be7908c1d419845ebb2e2/tools/bake_contacts.py#L442-L486) · [Weighted two-bone solve](https://github.com/guillaumeblanc/ozz-animation/blob/744eb9d99f606eda849acb0b1204f7a3dc20bca1/samples/foot_ik/sample_foot_ik.cc#L346-L378)

### Automatic kissing alignment

Measure the gap between both Zois' lips during a kiss. Share small corrections
between the two heads and necks, preserving the animator's tilt. Fade out as
they pull apart. Compare several face shapes and heights, including a pair
whose lips already meet. Check for oscillation when both heads move.

- OStimGTA solves both heads together so each can account for the other's movement. Three.js shows how to limit joint rotation and blend the result back into the animation. [Paired head alignment](https://github.com/charleskleinman/OStimGTA/blob/db767797ff92375e556be7908c1d419845ebb2e2/src/body_ik.h#L306-L335) · [Three.js joint constraints](https://github.com/mrdoob/three.js/blob/631b2cbac5456bc34d128fdb139f682f29c2da7b/examples/jsm/animation/CCDIKSolver.js#L221-L265)

### Enhanced climax expressions

Let [expression sets](../expressions.md) give each Zoi a distinct buildup,
peak and release alongside the existing [completion effects](../completion-effects.md).
Try the same animation with two personalities. Check that a change of scene
or an interruption restores the right expression and respects any fixed mouth pose.

- OStimGTA varies facial tension through three phases. OStim Standalone masks out facial channels already controlled by an override and restores affected channels when the event ends. [Expression phases](https://github.com/charleskleinman/OStimGTA/blob/db767797ff92375e556be7908c1d419845ebb2e2/src/facial_engine.h#L895-L952) · [Event expression overrides](https://github.com/VersuchDrei/OStimNG/blob/7741d7d5e58d939aab128d28ae200de1f2716b4c/skse/src/Core/ThreadActor/ThreadActorExpression.cpp#L167-L208)

## Low priority

### Task progress locking

Put a padlock beside each [task meter](../scene-tasks.md#tray-and-layout).
Locking one Zoi's task at 63% should keep it at 63% through both gain and
decay. The animation, the partner's progress and unrelated tasks continue.
Unlocking resumes ordinary progression. Test a lock at maximum while another
add-on also holds completion, then release each independently.

- OStim Standalone can defer a climax. SceneZOI's existing controls distinguish a zero rate, which freezes gain and decay, from a completion hold, which blocks completion at maximum. The player lock needs both behaviors. [OStim stall logic](https://github.com/VersuchDrei/OStimNG/blob/7741d7d5e58d939aab128d28ae200de1f2716b4c/skse/src/Core/ThreadActor/ThreadActorClimax.cpp#L12-L48) · [SceneZOI live controls](../addon-controls.md#live-controls)

### Scene search and favorites

Search installed scenes by name, pack, action or tag and star favorites.
Save IDs so changing languages preserves the list. Recheck the current
participants, furniture, ratings and allowed transitions before offering a
move. Try the same favorite on a bed and a sofa, then disable its pack.

- OStim Standalone filters by actor count and compatible furniture and excludes transitions. OStimGTA persists favorite scene IDs. Reuse SceneZOI's search and navigation checks for the current session. [Search menu](https://github.com/VersuchDrei/OStimNG/blob/7741d7d5e58d939aab128d28ae200de1f2716b4c/skse/src/UI/Search/SearchMenu.cpp#L156-L176) · [Favorite storage](https://github.com/charleskleinman/OStimGTA/blob/db767797ff92375e556be7908c1d419845ebb2e2/src/ostim_graph.h#L1582-L1683) · [SceneZOI search](../addons.md#search-and-session-restrictions)

## Investigate further

### Afterglow

Would a short recovery feel more natural than staying in the active loop?
Compare HZoi Gameplay's existing six-second Auto wait with a return to an
affectionate idle on the same furniture after both partners finish. Try
quieter voices and relaxed faces. Check that Exit and walk-ins still end
the encounter promptly and that the idle adds no extra completion or reward.

- OStimGTA tracks recovery per participant. Compare that approach with a shared ending using the existing sofa hug. [Recovery timer](https://github.com/charleskleinman/OStimGTA/blob/db767797ff92375e556be7908c1d419845ebb2e2/src/ostim_thread.h#L3467-L3499) · [HZoi Gameplay timing](https://github.com/acepleiades/HZoi-Gameplay/blob/v1.11.0/docs/encounter-design.md#L331-L336) · [Sofa idle declaration](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/10_sofa_idle.json#L73-L103)

### Procedural breathing

Would an optional breathing layer save animators time? Compare a still idle
with a clip that already includes breathing. Vary depth and pace with effort.
Watch the shoulders, clothes and a hand resting on the chest. Check whether
authors need to reduce or disable the effect for individual tracks.

- OStimGTA varies the rhythm with exertion and recovery. TalkingHead compensates at the neck and arms when expanding the chest. [Breathing rate](https://github.com/charleskleinman/OStimGTA/blob/db767797ff92375e556be7908c1d419845ebb2e2/src/body_physics.h#L300-L309) · [TalkingHead chest motion](https://github.com/met4citizen/TalkingHead/blob/5be48237b75ead08c84294686b7425a4b468161c/modules/talkinghead.mjs#L1834-L1842)

## Future

### Procedural penis animations

Revisit this if ZoiBits supplies a usable vaginal opening morph. HZoi's
authored tracks already align closely. Use them as a baseline and measure
whether a particular body combination needs any correction. Test that
contact stays stable during motion and that a well-aligned pair keeps its
original pose.

- OStimGTA smooths the estimated depth and increases stiffness during contact to limit unwanted motion. [Depth and spring response](https://github.com/charleskleinman/OStimGTA/blob/db767797ff92375e556be7908c1d419845ebb2e2/src/ppa_engine.h#L318-L413)

### Contact-driven body deformation

The [paired experiment](contact-driven-morphs.md#paired-test-in-a-live-session)
demonstrated a reversible response using an existing muscle morph. The next
step needs a localized shape supplied by the body author. Verify the target
on the packaged, merged body at several camera distances. Then drive it from
measured contact and restore the original weight on separation and Exit.

- OStimGTA shares displacement between contacting surfaces and smooths compression and release at different rates. Compare those ideas with SceneZOI's proposed morph weights. [Contact response](https://github.com/charleskleinman/OStimGTA/blob/db767797ff92375e556be7908c1d419845ebb2e2/src/soft_tissue_contact.h#L141-L241) · [Body requirements and test plan](contact-driven-morphs.md#when-the-body-author-replies)
