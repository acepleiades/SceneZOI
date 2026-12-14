# Playing with SceneZOI

[Download the latest SceneZOI ZIP and follow the installation steps](../README.md#player-downloads).

A **session** lasts from entry to Exit and keeps the same participants. It can contain several **scenes**. Each scene has its own animation and choices in the panel.

<a id="start-a-scene"></a>

## Start a session

- **With a gameplay mod**, use the interactions it adds. Leave debug start off unless you also want to pick scenes yourself.
- **Without a gameplay mod**, open **Solo SceneZOI Session** below **AI Emote** on your controlled Zoi. Click the cog, turn on **SceneZOI manual start** under **Debug**, and exit. Use the new picker interaction on your controlled Zoi or on supported furniture. Choose whoever should take part and start the session.

Animation packs can add choices to the built-in solo and paired idle hubs. What you see depends on which packs are installed, which Zois you chose, and where the scene is taking place. For example, a bed scene needs a supported bed and clips made for that placement.

If you have an idea for how scenes should fit into the game, you can
[build your own gameplay add-on](addon-authoring.md) with the SceneZOI API.

<a id="while-a-scene-is-playing"></a>

## During a session

- Use the scene panel to pick another scene, adjust playback speed, or select **Exit** to end the session. Pausing inZOI pauses playback. If an add-on started the session with **Auto-mode**, turn it off to take manual control when the add-on permits it.
- You can switch to a free Zoi and start a second household session. Switch back to a participant to see the first session’s panel and use **Exit**.
- While you control a participant, moving the cursor over a Zoi, object or piece of furniture leaves the view clear of outlines and names. Clicks still open the usual menus. Hover feedback returns when you switch to a free Zoi or exit the session.
- Click the **eye** for [first-person view](#first-person-view). The **cog** opens [Scene Settings](settings.md) for camera sensitivity, audio, task progress and manual start.

If an installed gameplay add-on supplies a Scene Mode button or toggle, look
to the right of the full panel, including any open task meters, customization
or settings. These controls hide and return with the panel.

For example, SceneZOI Barrier Protection adds a switch and an **AUTO** dial in
the bottom-right dock during explicit scenes. If there are multiple eligible
wearers, scroll the dock to find each Zoi's controls. The controls hide in
other scenes and pair choices carry over within the session.
[Barrier Protection download and requirements](https://github.com/acepleiades/SceneZOI-Barrier-Protection/releases/latest)

The icon to the left of each rated scene choice shows its content rating. A
couple means GENERAL, two hearts mean SUGGESTIVE, and a heart with flames means
EXPLICIT. If the button plays a transition before the next scene, the icon shows
the highest declared rating along that route.

When the game's clock is paused, SceneZOI shows **Paused with the game clock**
and locks its scene controls, including navigation, clothing, settings and Exit.
Resume the game with its clock controls to use them again. This keeps pose and
clothing changes from jumping ahead while physics are frozen. SceneZOI's own
animation speed is separate. Choosing 0.5x does not pause or lock the panel.

In Photo Mode, drag the panel by its title bar or minimize it to the logo
button. You can drag the button out of the shot or click it to restore the
panel. Scene controls still follow the game clock.

When a gameplay add-on ends the session shown in the panel, SceneZOI can show
its reason, such as the Zois choosing to stop after someone walked in. After
successful cleanup, **Dismiss** counts down from 10 seconds and closes the panel.
Click it to close the panel sooner. A technical failure stays visible until you
dismiss it. Background sessions without a panel do not open one to show an ending.

## First-person view

The **eye icon** above the scene panel, between the person and the cog,
lets you see the scene through the eyes of the Zoi you control. Try it
in **Solo SceneZOI Session** or with a partner.

| Action | Controls |
| --- | --- |
| Enter first person | With the game running in overhead or shoulder view, click the eye. |
| Look around | Hold the right mouse button and drag, or move the right stick. |
| Change mouse sensitivity | Open the cog and find [First Person Camera Sensitivity](settings.md#first-person-camera-sensitivity) below **Audio Volume**. |
| Return to your previous view | Click the eye again. Switching Zois or ending the session also leaves first person. |

The camera follows your Zoi’s head as the animation plays. You can look 85°
to either side, 60° down or 70° up without turning the Zoi or changing the
pose. The view stays with your Zoi through changes of position and outfit.
To see the same scene from the other side, switch control to your partner
and click the eye again.

Your Zoi keeps wearing glasses, headphones and other head accessories.
The camera hides them from your own view so they stay out of the way.
You can still see your partner’s accessories.

Indoors, SceneZOI raises the walls so you can see the ceiling and doors.
It restores your previous wall view when you leave first person, unless
you chose a different wall view during the scene.

## Voice and expression choices

Open **Personality Management** from the person icon in the scene panel and
select a Zoi. Choose an expression set, then pick a voice archetype and its
voice set for each context. You can choose **None** for a voice context.

For example, give one Zoi a soft voice and subtle expressions. Give another
Zoi a more animated voice and expression set. When a scene asks both for the
same kind of reaction, each uses their own sets. Those choices follow each Zoi
into later scenes and into other save files containing them.

Changing the scene speed to 2× speeds up body movement while faces keep
their usual pace. Use inZOI’s clock to speed up or pause both. When two
positions use the same expression set and context, the current expression
continues across the switch.

SceneZOI stores these choices in its local settings by the game's Zoi ID.
Loading an earlier save with the same Zoi keeps your current choices. A copy
of the character with a different ID has its own choices. Keep the content
packs with those sets enabled to use them. [Settings storage](settings.md#storage-location)

## Optional HZoi pack

[HZoi](https://www.patreon.com/skyrimaceanimations/posts/scenezoi-hzoi-174452155) adds adult animations. To use it, install its player ZIP in the same Mods folder, check for `HZoi_660649D8/mod_manifest.json`, and enable both mods. Use the instructions on that post for optional assets. The public HZoi Reference repository is for authors studying scene files.

## Optional gameplay add-ons

- **HZoi Gameplay** lets players and NPCs start staged encounters through
  gameplay interactions. [Download and install](https://acepleiades.github.io/HZoi-Gameplay/)
- **SceneZOI Barrier Protection** adds automatic and manual condom controls.
  [Download and requirements](https://www.nexusmods.com/inzoi/mods/1991)
- **SceneZOI Pregnancy** adds protection conversations, a chance of pregnancy
  from eligible encounters, and emergency contraception through First Aid Kits.
  It uses Barrier Protection and also works with the manual scene picker.
  If you're adding it to an existing save, save once after the household loads.
  [Download and requirements](https://www.nexusmods.com/inzoi/mods/1999)

## Report a problem

1. Tell us what you were trying to do, which packs and gameplay mods were enabled, and what happened. Include the interaction you used to start the session, and whether **Exit** returned the Zois to normal gameplay.
2. Open `Documents\inZOI\Mods\InGame\SceneZOI_93C44199` and zip the **scenezoi_runtime** folder. It contains recent scenes and API calls as well as the SceneZOI release version. If the folder is missing, check [where inZOI writes settings and diagnostics](settings.md#storage-location).
3. Attach the ZIP to your [bug report](https://github.com/acepleiades/SceneZOI/issues/new/choose). Check it for details you prefer to keep private before posting it publicly.
