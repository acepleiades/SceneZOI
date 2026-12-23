# Use SceneZOI's crotch coverage patches

SceneZOI includes neutral crotch coverage meshes. They contain no male genitals:
on their own, they leave a smooth, closed body. An animation pack can attach its
own male genitals above that surface without depending on HZoi.

For a compatible male body layout, set this field in your attachment declaration:

```json
"body_profile": "scenezoi.male_crotch"
```

The [shared profile](../packs/scenezoi/profiles/male_crotch.json) supplies the
appropriate neutral patch. SceneZOI uses the stock fit for the stock body,
Supponpon and unlisted meshes. It selects one of two wider fits for ZoiBits Male.
Clothing and body rebuilds cause selection to run again.
You do not need to register a second copy of this profile or package these meshes.

| Framework asset | Fits |
| --- | --- |
| `/SceneZOI_93C44199/Compatibility/StockCoveragePatch.StockCoveragePatch` | The stock male body and stock-compatible cutouts, including Supponpon. |
| `/SceneZOI_93C44199/Compatibility/ZoiBitsMaleSectionBlend.ZoiBitsMaleSectionBlend` | The wider fit tested with ZoiBits Male v4. |
| `/SceneZOI_93C44199/Compatibility/ZoiBitsMaleSectionBlendV5.ZoiBitsMaleSectionBlendV5` | The new waist and thigh edges fitted to ZoiBits Male v5.2. |
| `/SceneZOI_93C44199/Compatibility/ZoiBitsMaleCoveragePatch.ZoiBitsMaleCoveragePatch` | The single-region fallback for the earlier layout. |

ZoiBits Male v3, v4 and v5.2 share
`/NaturalSkin_B5AE5C0D/Mesh/SKM_Male_Base_NS.SKM_Male_Base_NS`.
After matching the actual body asset, SceneZOI checks for the
`ABP_ZBGenital_C` post-process class introduced with the newer layout.
It checks the mesh first, then tries the mounted class if necessary.
The runtime remembers the result until reload. Earlier bodies keep their
original fit. A future body update that changes the seam again may need
another fit even if the class and mesh names stay the same.

Both wide fits share the same skin atlas and smooth center.
Each replaces sections 16, 17, 18 and 24 at the first three detail
levels. At the farthest level, only section 17 is replaced. Each section keeps
its own clothing coverage, and the three surrounding sections use the Zoi's
existing skin materials. The baked skin atlas blends the center into the
surrounding skin. If the atlas cannot load, the wider mesh uses the Zoi's
current skin material for the center as well.

If the earlier wide mesh cannot load, SceneZOI tries its single-region
fallback. The v5.2 edges do not match either earlier patch. If the new mesh
is missing, SceneZOI keeps the body visible and skips the attachment.
When the stock patch is missing and SceneZOI verifies the stock
male body, it mounts the attachment over the original surface and keeps the
normal clothing coverage. This includes Supponpon when it uses the stock body.
If a compatible patch is missing for another body, SceneZOI keeps the original
surface and continues the scene without the attachment. The log records
`body_patch_native_fallback` or `body_patch_unavailable` with the body and
failed mesh. Content packs use the same profile in every case.

Covering underwear hides the conditional male attachment, including when it is
revealed by removing trousers. SceneZOI checks the resolved underwear mesh's
lower-body garment coverage. A transparent layer used by a body replacer stays
compatible with attachment playback when its garment data leaves that area
uncovered.

For `scenezoi.male_crotch`, worn swim bottoms and full swimsuits also
hide the attachment, even if the garment reports zero covered regions.
A swim top alone has no effect on lower-body coverage. This applies in
every scene. The [outfit setting](tier1-contracts.md#outfits-and-appearance)
`preserve_swimwear` decides whether to keep the garment on.

Supponpon replaces default underwear with its own `SKM_M_Titit` mesh and keeps
the original underwear coverage metadata. The shared profile recognizes that
exact replacement mesh as uncovered.

## What belongs in my pack?

Supply your attachment mesh, skeleton, materials, textures and any attachment
animation tracks. If the mesh needs skin or hair matching, declare a material
profile for its own material slots and parameters. That is separate from the
shared coverage profile.

Register the mesh as an [attachment variant](appearance-variants.md#register-the-assets)
and select it in the scene's `appearance[role].attachment_variants.body_region`.
An explicit API selection takes priority over that scene default. Either selects
one region replacement for the Zoi, replacing the automatic fallback when present.
Independent gameplay integrations can use `replace_existing = true` to lease
a compatible replacement only in scenes where the slot already has a selected
region attachment. Ordinary `add_attachment` props use separate components.
Barrier Protection's variant uses `scenezoi.male_crotch` for the coverage patch
and HZoi's skin and hair material profile. Its policy swaps the mesh on
compatible scenes that already select a region attachment.
[Barrier Protection variant JSON](https://github.com/acepleiades/SceneZOI-Barrier-Protection/blob/v1.2.1/packs/barrier/latex.json) ·
[Temporary attachment variants](appearance-variants.md#temporary-attachment-variants-from-integrations)

For the supplied male genitals mesh, follow the
[independent-pack Q&A](authoring.md#how-do-i-make-my-animation-pack-independent-of-hzois-fallback-penis).
Using the shared neutral patch does not choose HZoi's male genitals or require
its animation pack. SceneZOI does not attach anything merely because this profile
is installed.

## I need a patch for another body

The shared profile requires the declared region/coverage bit 17, material slot
`shader_body_shader18`, the compatible body skeleton and the `Body_Muscle` morph.
An unlisted body receives the stock default, but matching region numbers alone
does not establish that the shape fits.

For a different cutout, fit a neutral patch and declare your own body profile
with its own ID. You may reference SceneZOI's stock mesh as your default and use
`patch_mesh_overrides` for your other fits. A different region layout needs its
own compatible profile. [Profile and fitting instructions](package-split.md#fit-a-coverage-patch-to-another-body)

### When the body rim still shows

Start with the mesh the Zoi actually renders. Record its full object path,
material slots and clothing coverage bits. Check the cutout at each LOD.
If you are reproducing a visible bump, capture the problem pose and the LOD
the game was rendering. Use that pose to check the fit in the modeling tool.

Start by fitting the fill to the cutout. If the body's rim still pinches when
the hips or thighs bend, include the rim and a strip of surrounding skin in the
replacement. Rebuild that area as one continuous surface and move the join out
to smooth skin. At the outer join, match the original body's positions, skin
weights and morph deltas exactly. Preserve its UV seams, normals and tangents.
Blend the weights and morphs across the new surface so it deforms with the
body. Rebuild the affected LOD directly. A smooth LOD 0 mesh can still show a
fold in LOD 1.

Keep the Zoi's live body material on each surrounding section. Where the fill
needs its own base color, sample clean skin near the join and blend inward.
Copy the other material settings from the live body so tint, normals and
roughness follow the Zoi. Give each replaced section its own clothing mask,
and replace only the sections that the patch supplies at that LOD.

Keep the material slots and their order in the mesh asset. Leave their default
material interfaces empty when SceneZOI will assign them at runtime. An editor
preview assignment to a base-game material adds a dependency that inZOI checks
before SceneZOI can run. A game update can change that material's structure
and stop the whole mod from enabling.

Compare the old and new shapes under flat gray material and shallow lighting.
After ModKit import, check that the seams still meet in stretched poses.
In-game, confirm which mesh and LOD actually loaded. Pause on the problem frame
and compare the same view with the attachment visible and hidden. This lets
you see whether a remaining crease is visible on the coverage mesh itself.
Also check raised and spread legs, crouching, twists, LOD changes, clothing
changes and Exit so you can catch seams or visibility problems outside the
original pose.

The source meshes are included under the framework's
[Compatibility folder](../modkit/SceneZOI_93C44199/Content/Compatibility/).
They are game-derived support assets and retain the applicable game and ModKit
asset terms. They are separate from HZoi's original animation-motion license.
