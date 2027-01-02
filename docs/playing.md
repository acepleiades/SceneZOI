# Playing with SceneZOI

[Download the latest SceneZOI ZIP and follow the installation steps](../README.md#player-downloads).

A **session** lasts from entry to Exit and keeps the same participants. It can contain several **scenes**. Each scene has its own animation and choices in the panel.

<a id="start-a-scene"></a>

## Start a session

- **With a gameplay mod**, use the interactions it adds. Leave debug start off unless you also want to pick scenes yourself.
- **Without a gameplay mod**, open **Solo SceneZOI Session** below **AI Emote** on your controlled Zoi. Click the cog, turn on **SceneZOI manual start** under **Debug**, and exit. Choose **(Debug) SceneZOI manual start** on your controlled Zoi or on supported furniture. Select the participants and start the session.

**Choose Zois** pauses the game while you pick one to three participants.
If you were already paused, press Play to let the picker open.
Debug start follows inZOI's **Basic** group picker. Look for nearby Zois,
visitors on the same lot and members of your current group. If someone is
missing, bring that Zoi closer and reopen the picker.

Your controlled Zoi starts selected unless you control a ghost. Ghosts
appear greyed out and cannot join. To start a background session, deselect
your own portrait if needed and choose two other Zois. The numbers show
selection order. Switching categories keeps your picks.

**Your Zois stay in their groups.** SceneZOI leaves groups intact when
you pick Zois, start a session and exit. Even Zois in different groups can
share a scene. A gameplay mod may still ask them to finish an activity first.

A blue house on a portrait marks a household member. Under the name you
can see a role such as **Roommate**, **Wife** or **Sweetheart**. Sweethearts
who share a home can show both **Sweetheart** and **Roommate**. That line
stays empty when there is no role. A blue card with a number means you
selected that Zoi.

Each bar shows its own relationship level with the controlled Zoi. Family
and Friendship can both say **Close** while the bars show different scores.
Spouses and relatives show **Family** in place of **Romance**. For other
Zois, the Romance bar
appears only when inZOI's `IsLovable` check passes for the pair. A hidden
bar has no effect on selection. Click the **ID card**
on another Zoi's portrait to open inZOI's **Mutual Feelings** and
**Relationship Log**. The game keeps undiscovered details locked. Closing
the profile returns to the same list and selections.

SceneZOI checks for a matching scene when you confirm. On a sofa you
may then get a choice of adjacent seats. If someone becomes unavailable
while you choose, reopen the picker to refresh the list and try again.

**Shower booths.** Choose manual start on an available booth and pick two
compatible Zois. The water runs while they stand together. They keep their
swimwear and accessories. If they have no swimwear on, the base game shows
its usual underwear. Exit stops the water and restores their outfits.

Animation packs can add choices to the built-in solo and paired idle hubs. What you see depends on which packs are installed, which Zois you chose, and where the scene is taking place. For example, a bed scene needs a supported bed and clips made for that placement.

If you have an idea for how scenes should fit into the game, you can
[build your own gameplay add-on](addon-authoring.md) with the SceneZOI API.

## Why is a scene missing?

- **Solo Idle opens without a picker.** The default solo launcher keeps the
  whole session at GENERAL. Enable manual start, exit and start a new session
  to use the picker.
- **No scenes match at this spot.** The built-in paired starts need one male
  and one female appearance body, both using the Adult rig. A different
  pairing or a trio needs a pack with a matching starting scene. A bed,
  sofa or shower booth also needs to be supported and available.
- **The idle works, but a button is missing.** A pack can limit a scene to
  specific life stages. A gameplay mod can also limit the session. For a group
  to enter a Suggestive or Explicit scene, every pair must pass inZOI's
  relationship check. A compatible General scene can still play. SceneZOI
  checks the whole route, including any one-shot animation on the way.
- **A whole pack is missing.** Check that the pack and its dependencies are
  enabled, then restart inZOI after installing or updating files. For HZoi,
  check the [required versions](#optional-hzoi-pack).

<a id="while-a-scene-is-playing"></a>

## During a session

- Use the scene panel to pick another scene, adjust playback speed, or select **Exit** to end the session. Pausing inZOI pauses playback. If an add-on started the session with **Auto-mode**, turn it off to take manual control when the add-on permits it.
- You can switch to a free Zoi and start a second household session. Switch back to a participant to see the first session’s panel and use **Exit**. If you move far enough away for inZOI to unload a participant or the furniture in use, the session ends quietly.
- While you control a participant, moving the cursor over a Zoi, object or piece of furniture leaves the view clear of outlines and names. Clicks still open the usual menus. Hover feedback returns when you switch to a free Zoi or exit the session.
- While you control a participant, inZOI's thought icons disappear for everyone so they don't cover speech bubbles. Switch to a Zoi outside the session to see the icons again. Conversations in running sessions continue when you switch control.
- Click the **eye** for [first-person view](#first-person-view). The **cog** opens [Scene Settings](settings.md) for camera sensitivity, audio, task progress and manual start.
- [Hand Placement](settings.md#hand-placement) helps hands rest closer to different body shapes in scenes that declare supported holds. It's on by default. Open the **cog** to adjust the gap for skin and clothing or switch back to the original animation.

If an installed gameplay add-on supplies a Scene Mode button or toggle, look
to the right of the full panel, including any open task meters, customization
or settings. These controls hide and return with the panel.

For example, SceneZOI Barrier Protection adds a switch and an **AUTO** dial in
the bottom-right dock during explicit scenes. If there are multiple eligible
wearers, scroll the dock to find each Zoi's controls. The controls hide in
other scenes and pair choices carry over within the session. Choose
**AUTO** to return to the current rules for that pair. Compatible gameplay
mods can change those rules during a scene.
[Barrier Protection download and requirements](https://acepleiades.github.io/SceneZOI-Barrier-Protection/)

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

The camera hides your own glasses, headphones, earrings, masks and
separate hats. Your partner’s accessories stay visible. Looking down, you
should see your own neckline follow the motion, including after changing
outfits or moving between scenes. Leaving first person restores your view
of the outfit without re-equipping anything.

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

[HZoi](https://www.patreon.com/skyrimaceanimations/posts/hzoi-public-174452155)
adds adult animations, voice and expression sets, sound effects and more.
Install the HZoi player ZIP in the same Mods folder, check for
`HZoi_660649D8/mod_manifest.json`, and enable both mods. See the download
post for optional assets.

[HZoi Reference](https://github.com/acepleiades/HZoi-Reference) contains
placeholder animations and silent audio for authors. It shares HZoi's mod ID.
Use only the player pack in your game.

### External ejaculation

With HZoi installed, try a handjob while standing, on a sofa, in a shower
booth or on a single or double bed. When the male Zoi reaches orgasm with
his penis exposed, you'll see two bursts about two seconds apart. Stay in
the pose to see both. Changing scenes or choosing **Exit** stops the effect.
It leaves no lasting marks.

If you use [Barrier Protection](https://acepleiades.github.io/SceneZOI-Barrier-Protection/),
a condom blocks the effect. Putting one on partway through stops it.
Removing it afterward won't replay the orgasm. Penetration and fellatio
also block the effect, even without a condom.

Only SceneZOI needs updating if you already have the latest HZoi pack.
HZoi Gameplay is optional. Other packs can use the same effect with a
[compatible attachment and supported actions](completion-effects.md#external-ejaculation).

## Optional gameplay add-ons

Use the latest versions of [SceneZOI](https://acepleiades.github.io/SceneZOI/),
your chosen add-ons and the packs they require.

- **[HZoi Gameplay](https://acepleiades.github.io/HZoi-Gameplay/)** lets players
  and NPCs start staged encounters through gameplay interactions. It requires a
  compatible content pack such as [HZoi](#optional-hzoi-pack).
- **[SceneZOI Barrier Protection](https://acepleiades.github.io/SceneZOI-Barrier-Protection/)**
  adds a condom switch. By default, AUTO turns protection on only for vaginal
  sex. It requires the [HZoi player pack](#optional-hzoi-pack).
- **[SceneZOI Pregnancy](https://acepleiades.github.io/SceneZOI-Pregnancy/)**
  adds protection conversations, a chance of pregnancy from eligible encounters
  and emergency contraception through First Aid Kits. It requires
  [Barrier Protection](https://acepleiades.github.io/SceneZOI-Barrier-Protection/)
  and [HZoi](#optional-hzoi-pack). When a Zoi learns she’s pregnant, Pregnancy
  can suggest leaving protection off for vaginal sex in AUTO.
  You can use the manual picker without HZoi Gameplay. When adding Pregnancy
  to a save, save once after the household loads to activate the journal.
  [When conversations and First Aid Kits are available](https://github.com/acepleiades/SceneZOI-Pregnancy#who-qualifies)

## Report a problem

1. Tell us what you were trying to do, which packs and gameplay mods were enabled, and what happened. Include the interaction you used to start the session, and whether **Exit** returned the Zois to normal gameplay.
2. Open `Documents\inZOI\Mods\InGame\SceneZOI_93C44199` and zip the **scenezoi_runtime** folder. It contains recent scenes and API calls as well as the SceneZOI release version. If the folder is missing, check [where inZOI writes settings and diagnostics](settings.md#storage-location).
3. Attach the ZIP to your [bug report](https://github.com/acepleiades/SceneZOI/issues/new/choose). Check it for details you prefer to keep private before posting it publicly.
