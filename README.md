# SceneZOI

SceneZOI is a free, open-source animation framework for **inZOI**. It keeps Zois in sync during a scene, including on supported furniture. You can switch scenes, adjust playback speed, pause or [see the scene through your Zoi’s eyes](docs/playing.md#first-person-view). Animation packs add scenes and gameplay mods decide when to start them.

**[Join the OStim/SceneZOI Community Discord server](https://discord.gg/RECvhVaRcU)** for player help, content creation and collaboration with other mod authors. The community covers SceneZOI, HZoi and inZOI modding, as well as OStim Standalone and related Skyrim mods.

## Support the developers

**[acenetizen](https://github.com/acepleiades)** maintains SceneZOI and makes HZoi.

[![Support acenetizen on Patreon](assets/presentation/Patreon-PNG-Picture.png)](https://www.patreon.com/skyrimaceanimations)

## Player downloads

**[Download SceneZOI](https://acepleiades.github.io/SceneZOI/)** · [Older releases](https://github.com/acepleiades/SceneZOI/releases) · [Report a problem](https://github.com/acepleiades/SceneZOI/issues/new/choose)

1. Download the latest packaged Windows ZIP from the release assets. The GitHub source archives are for development. Close inZOI and extract it into `Documents\inZOI\Mods`.
2. Open `SceneZOI_93C44199` and check that `mod_manifest.json` is directly inside. When updating, replace the old mod folder.
3. Enable **SceneZOI** in the game's mod menu, then load your save.

**With a gameplay mod**, use that mod's interactions to start a scene.

**Without a gameplay mod**, click your controlled Zoi and choose **Solo SceneZOI Session** below **AI Emote**. Open the cog menu, go to **Debug**, and enable **SceneZOI manual start**. Exit the solo session. Choose **(Debug) SceneZOI manual start** on your controlled Zoi or supported furniture to open the [participant picker](docs/playing.md#start-a-session). Pick one to three Zois from the same pool as inZOI's **Basic** group picker. Ghosts appear greyed out. You can leave your controlled Zoi out to run a background session. Existing inZOI groups stay together.

**Try first-person view** in a solo or group scene. Click the **eye icon** above the scene panel, then right-click and drag or use the right stick to look around. Click the eye again to return to your previous view. [Camera controls and sensitivity](docs/playing.md#first-person-view)

SceneZOI runs on its own. It includes two solo idles and paired starting scenes for standing, single beds, double beds, sofas and [shower booths](docs/furniture.md#shower-booths). Animation packs add choices to those menus. [Why some scene choices are missing](docs/playing.md#why-is-a-scene-missing)

**Hand Placement** adjusts supported holds to fit different body shapes and outfits. It's on by default. Open the cog to [adjust clearance or turn it off](docs/settings.md#hand-placement). If you make animations, [declare each hold in your scene](docs/authoring.md#hand-placement) so SceneZOI can adjust it.

**Completion effects** can slow an animation or make a Zoi's legs shake. With a compatible adult pack, SceneZOI also shows [external ejaculation](docs/playing.md#external-ejaculation) in supported scenes. [How to set up a scene](docs/completion-effects.md)

The player guide covers [optional gameplay add-ons](docs/playing.md#optional-gameplay-add-ons), [settings and play](docs/playing.md) and [reporting a problem](docs/playing.md#report-a-problem).

## Make a mod for SceneZOI

[All authoring guides](docs/README.md) · [SceneZOI dictionary](docs/dictionary.md) · [Gameplay mod ideas](docs/gameplay-mod-ideas.md)

- **Port existing animations.** Retarget the body tracks to inZOI and build a scene around them. If you're missing a separate track for anatomy or another attachment, pose the mesh in game and use an AI assistant to transfer the preview values into your scene JSON. [Porting workflow](docs/authoring.md#port-existing-animations) · [Missing attachment tracks](docs/authoring.md#port-an-animation-without-a-separate-attachment-track)
- **Create animations.** [Animate in Maya or Blender](docs/first-animation.md). If you have a similar scene in mind, [pick an HZoi Reference example](docs/content-examples.md#choose-a-scene-to-start-from) and [tell your agent what changes](docs/first-animation.md#start-with-a-similar-scene). [Write and package a content pack](docs/authoring.md)
- **Voice sets.** Give Zois their own voices for existing scenes or new ones. [Make a voice set](docs/voice-set-authoring.md)
- **Expression sets.** Give Zois different facial reactions in the same scene. You can use the game's facial animation clips. [Make an expression set](docs/expressions.md#authoring-your-own-sets)
- **Sound effects.** Import contact, prop or ambient effects and make them play where the action happens. [Add sound effects](docs/sfx.md#import-and-register-sounds)
- **Bodies and skeletal attachments.** Offer alternative bodies, male genitals, tongues or props. Choose a mesh for each Zoi and keep it through clothing changes without making it their permanent saved body. [Body and attachment choices](docs/appearance-variants.md)
- **Gameplay mods.** Find compatible scenes, start one for the player or NPCs, and react to what happens in it. Add controls beside Scene Mode, temporarily swap compatible attachments or [customize AUTO for a Zoi, pair or session](docs/addons.md#customize-auto). [Make your first gameplay add-on](docs/first-gameplay-addon.md) · [Authoring guide](docs/addon-authoring.md) · [API reference](docs/addons.md)

The [released add-on examples](examples/addon/README.md) show three ways to
build on the framework. HZoi Gameplay starts staged encounters. Barrier
Protection adds Scene Mode controls and swaps compatible attachments.
SceneZOI Pregnancy observes those encounters, queues conversations and uses
the confirmed results to apply native gameplay consequences.

Each Zoi can have their own voice and expression choices, which carry over across scenes and save files. [Personality Management](docs/playing.md#voice-and-expression-choices)

For male genitals, I recommend using the same mesh as HZoi and the supplied
Maya and Blender rigs. The [standalone asset pack](docs/authoring.md#how-do-i-make-my-animation-pack-independent-of-hzois-fallback-penis)
lets you include it in your own animation pack without requiring HZoi. SceneZOI
already provides the [neutral coverage patches and shared profile](docs/coverage-patches.md)
that close the body beneath your attachment.

## Contribute to SceneZOI

Start with the [contribution guide](CONTRIBUTING.md) for setup, tests, and pull requests. The [documentation index](docs/README.md) links to the full authoring and developer reference.

## License

SceneZOI is licensed under [GPL-3.0-only](LICENSE). The inZOI ModKit and game-derived assets, including the [neutral coverage meshes](docs/coverage-patches.md) and [hand placement samples](modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/SurfaceSamples.lua), remain subject to the applicable game and ModKit asset terms.

The hand placement samples combine positions and skin weights from the male and female Maya reference rigs with surface normals and body regions from the inZOI ModKit meshes. The repository includes the generated table so you can build SceneZOI without Maya or the original rigs.

The separate [HZoi Reference](https://github.com/acepleiades/HZoi-Reference) includes adult examples and has its own asset rights.
