# Driving a body morph from attachment contact

**Design proposal and feasibility notes.** SceneZOI does not ship this feature.
There is no new pack field or public morph API. The next dependency is a
testable body with the requested geometry and a documented morph target.

The first use case is an adult pair using a ZoiBits female body and an animated
male attachment. The goal is to open the vaginal entrance in response to actual
contact and let it return to rest on separation. The same mechanism could drive
other local deformations. Each body author owns the shape. SceneZOI would
measure contact and temporarily set a weight on the rendered component.

## When the body author replies

1. Ask for the exact morph name, compatible body revisions, supported levels of
   detail (LODs), neutral value, maximum intended value and a reference for the
   center and orientation of the entrance. A few neutral-pose surface points
   with skin weights are useful if the area follows more than one bone.
2. Check the **packaged** body in an ordinary solo idle. Remove covering
   garments through the session controls. Wait for the appearance to settle.
   Enumerate the morphs on the visible body, preserve its existing weight and
   test the new target at 0, 0.5, 1 and the original value. Confirm the surface
   changes, including after a clothing refresh and at different camera distances.
3. If it only works on the source mesh, compare the cooked asset, the merged
   renderer and a session with [unmerged rendering](../tier1-contracts.md).
   Check the name, per-LOD deltas and any animation curve that might overwrite
   the weight. Keep the existing merge behavior when it works.
4. Replace the diagnostic output with the new target only after that test.
   Calibrate the contact region for the delivered geometry. Never substitute
   `Body_Muscle` on players' characters if the new target is absent.

### What the body needs

Provide a single continuous morph from rest (0) to fully open (1). Include
a textured inner wall joined to the rim and close the far end so the hollow
body cannot show through. Build that geometry into the base mesh, then keep
vertex count and order fixed between the two shapes. Check the normals,
intermediate shapes and reduced LODs. Publish a stable name that other mods
can use independently. No SceneZOI dependency or physics code is needed in
the body pack.

## Evidence from the existing body

The inspected `SKM_Female_Base_NS` asset had 374 reference bones and 50,293
vertices at LOD 0. All vertex weight sums were valid. In a central pelvic
sample, most weight came from `pelvis` and the bilateral `thigh_bck_lwr`,
`thigh_in` and `thigh_twistCor_01` bones. Neither
`interaction_pelvis_source` nor `interaction_pelvis_target` influenced any
LOD 0 vertex. Moving the shared correctives would also move the legs and hips.
The only named morph found was `Body_Muscle`. The inspected jiggle blueprint
provided no independent opening control.

In a solo session on SceneZOI 1.15.0, the live merged body exposed
`Body_Muscle` after a wardrobe change. Calling `SetMorphTarget` on the body
component changed the rendered surface without changing the character's
muscle setting. These are mean changes in depth from the zero-weight pose
along two bone-relative sample rays, in millimeters.

| Weight | Forearm | Calf |
| ---: | ---: | ---: |
| 0 | 0.00 | 0.00 |
| 0.5 | 0.57 | 1.48 |
| 1 | 1.19 | 2.92 |

The original weight and dress returned after the test. A sleeve obscured the
first measurement. Isolate the actual body and verify a depth hit before
interpreting any result. A successful setter call alone cannot show that a
morph reached the renderer.

The installed body also contains game-specific morph data. A successful test
of this existing target leaves custom morph transfer through inZOI's body
merge unproven. Epic describes the default merge limitation in
[Working with Modular Characters](https://dev.epicgames.com/documentation/unreal-engine/working-with-modular-characters-in-unreal-engine).
See also the [FBX morph target pipeline](https://dev.epicgames.com/documentation/unreal-engine/fbx-morph-target-pipeline-in-unreal-engine).

## Paired test in a live session

**Result.** Attachment motion drove a morph on the merged ZoiBits body.
The test used a temporary diagnostic on SceneZOI 1.15.0 with two adults.
The receiver was `Body_Muscle` at an initial weight of zero. Its broad
effect made it useful for checking the renderer. It cannot show how the
requested local shape will look.

### Reproduce the measurement

1. Start a paired standing session. Enter `hzoi.standing_idle`. Use the
   session wardrobe to expose both meshes and wait for the rebuild. Check
   that the visible body exposes the target and that exactly one compatible
   attachment is visible. Record a separated baseline. Repeat in
   `hzoi.standing_rear`, initially recording distances without setting weights.
2. Use world transforms from the **visible** component. In the idle this was
   `HZoi_MaleAnatomy`. Barrier Protection switched to
   `SK_BarrierProtection_MaleAnatomy` and retained the original hidden
   component in the paired activity. The attachment clock was logged only
   to identify the loop boundary.
3. Model the four spline segments as capsules of radius 2.2 cm. Extend the
   last joint to its local point `(0, -2.2, 0.1)` cm with a fifth capsule of
   radius 1.45 cm. Transform that point once with the joint transform.
   Multiply the radii by `s`, the median of the four world segment lengths
   divided by 3.4 cm. These values approximate the tested equipment only.
4. For this body, take a 5 by 7 grid of reference positions in centimeters
   with X from −1.6 to 1.6, Y from −2.25 to 2.25 and Z at 84.5. For each
   position select the LOD 0 vertex minimizing `dx² + dy² + 0.06 dz²`.
   Verify 35 distinct vertices. Transform each point into the bind space of
   every influencing bone and retain its weights. Rebuild the 35 positions
   from the live pose each tick. This is a proxy for the original surface.
   The renderer reported predicted LOD 1 during this run.
5. For each sample use the smallest signed capsule gap. Average
   `clamp(-gap / (s × 1 cm), 0, 1)` across **all 35** samples to get the raw
   signal. For the live test, update the weight with
   `w += (signal - w) × (1 - exp(-dt / 0.060))` using real seconds per tick
   capped at 0.100. Snap values below 0.0001 to zero. Read back the value
   immediately and again before the next write. Stop on a changed receiver
   and restore the initial value on teardown.

### Observations

| Run | Samples | Points inside | `Body_Muscle` readback |
| --- | ---: | ---: | ---: |
| Separated idle, observe only | 54 | 0 | 0 |
| Paired activity, observe only | 138 | 15–29 | 0 |
| Separated idle, driver enabled | 54 | 0 | 0 |
| Paired activity, driver enabled | 321 | 15–29 | 0.353–0.565 after the first 0.5 s |
| Return to idle, driver enabled | 57 | 0 | 0 |

The 321 samples covered 10.69 seconds including one loop boundary. The raw
signal varied from 0.343 to 0.597. All 321 readbacks were within 0.000001 of the
smoothed command. Each subsequent tick retained the previous value.
Contact persisted throughout this animation.

**Separation.** A separate 209-sample run kept the driver running through
navigation back to idle. The visible attachment changed and the body stayed
the same. From the first zero-contact sample, the weight fell below 0.01
in 0.20 seconds and reached zero in 0.50 seconds, before teardown. The
last contact sample spiked during the switch. Clear the outgoing driver at
a transition instead of treating a mixed pose as new contact.

**Renderer check.** Hold the animation at one pose and compare the same
body-only depth rays with the output disabled, enabled, then disabled.
The attachment clock stayed at 2.20464 s and the raw signal at 0.366186.
After discarding 0.5 s for settling in each pass, the median forearm depths
were 38.34620, 38.37935 and 38.34620 cm. That is a reversible 0.33 mm change.
The calf reading stayed at 35.91817 cm in all three passes. Both participants'
outfits and muscle settings matched their starting values after Exit.

**Limits.** This validates the contact calculation, live component write,
rendered response and release on one pair. It measures a skinned patch
against geometric proxies. It does not establish triangle-level contact,
correct behavior for every body shape, a correct opening profile or support
for a new morph after merging. The unprotected attachment was observed in
the idle only. Repeat sustained contact with each variant when the new
body is available.

## Proposed runtime behavior

Use small geometric tests on the posed skeletons. The precedent is the
[CBPC pelvis calculation](https://github.com/Acro748/CBPCSSE/blob/master/CBPC/Thing.cpp#L803-L1033),
which measures collision and limits movement of dedicated bones. Here an
authored shape would receive a scalar weight. The [attachment component](../../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Attachment.lua)
already disables collision, overlap events and physics simulation. Leave those
settings alone. The capsules below are mathematical shapes only.

1. **Resolve the pair.** Use the active action's actor and target, for example
   `vaginal_sex` in this use case. Require a compatible, explicitly supported
   attachment and body profile. Only evaluate that pair. Ignore background
   actors, covered components, pending replacements and retained standbys.
2. **Read one pose.** [Playback](../../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Playback.lua)
   samples the bodies and then the subsystems. Read world transforms after
   both poses have evaluated. Check for a one-frame lag at cuts and loop
   boundaries. Follow [attachment presentation](../../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/Subsystems.lua)
   to the active component. Its reference offset is already applied.
3. **Build the driver.** For the tested skeleton, connect `spline_01_x`
   through `spline_05_x` in sequence with four capsules. Account for any
   distance from the last joint to the end surface. Configure radii, endpoint
   offsets and scale per variant. Use the whole chain so contact can persist
   when the last joint has moved beyond the opening.
4. **Locate the receiving surface.** Reconstruct a small set of weighted
   points using the current body pose as in [HandContact](../../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/HandContact.lua)
   and [ContactMath](../../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/ContactMath.lua).
   Keep the reference independent of the morph being driven. Validate
   approach direction and lateral offset against the rim to reject contact
   with the outside of the thigh or the wrong side of the body.
5. **Convert overlap to weight.** For each point, project onto each segment,
   clamp the projection to the endpoints and subtract the capsule radius from
   the point-to-segment distance. A negative gap represents overlap. Handle
   collapsed segments as spheres. Blend the response over the patch, cap it
   at the authored range and smooth it using elapsed playback time. Avoid
   counting the same sample twice where capsules meet. Do not key weights
   to frame numbers or infer contact solely from the scene label.
6. **Own and restore only one channel.** Capture the preexisting value for
   each component, asset and morph before writing. Use one owner per target
   in a session. On separation ease back to that value. On replacement,
   cancellation, navigation away, failure or Exit restore immediately while
   the component is still valid. Reacquire after clothing or variant changes.
   Never write the character's appearance settings. See [TemporaryBody](../../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/TemporaryBody.lua)
   and [body variants](../appearance-variants.md).

## Before enabling this for players

- Verify the final mesh from several angles, including close views and
  partial opening. Check for gaps, clipping, popping and implausible contact.
- Compare different body shapes, variants with and without Barrier Protection,
  and different entry angles. Sharing a skeleton does not guarantee a shared
  surface radius.
- Test no contact, brief grazing, sustained contact, full withdrawal, repeated
  loops, pause, speed changes, seeking and navigation. Check a second pair
  in the same session and two concurrent sessions for cross-talk.
- Exercise a nonzero baseline, missing bones or morphs, unsupported bodies,
  clothing rebuilds, interrupted entry and Exit during contact. Confirm that
  other morphs, clothing, physics, settings and saved appearance survive.
- Keep profiles optional and owned by content providers. Cache bind data,
  bound the sample count and measure tick cost before enabling multiple pairs.
  Follow the [in-game validation procedure](../development.md#in-game-validation).
