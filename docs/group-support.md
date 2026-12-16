# Participants, group scenes and starting a session

<a id="fixed-membership-scenes-and-manual-entry"></a>

Use one named role for every Zoi in the animation. A solo dance needs
one role, a hug needs two and a group of three needs three. The available
clips and scene declarations determine which groups can play.

## Which Zois can use this scene?

| Participant field | What it controls |
| --- | --- |
| `body` | Required appearance body, `"male"` or `"female"`. Give each role its own body requirement. |
| `body_age` | Optional rig category such as `"Adult"` or `"Youth"`. Different life stages can share a rig. |
| `growth_steps` | Optional list of 1–16 distinct native life stages. A Zoi must match one entry as well as any declared body requirements. |
| `is_lovable` | Optional boolean accepted on scene roles since 1.11.3. The bundled paired hubs declare it. The rating and native pair result determine access regardless of this field’s value or presence. |

For example, a General group animation made for the Youth rig can use
`body_age: "Youth"` with its own compatible starting hub. All six bundled
hubs use the Adult rig. A body age alone does not identify a life stage.

In group scenes, SceneZOI checks inZOI's native `IsLovable` condition for
every pair. The result gates Suggestive and Explicit scenes, including
transitions that lead to them. General scenes remain available to a
compatible roster even when a pair fails the check. Solo scenes have no
partner check. A missing or failed native result blocks routes that require
it. See [how actions determine the rating](scene-metadata.md#content-rating).

Scenes with different `growth_steps` lists can link when their role names,
bodies, body ages and furniture match. SceneZOI shows a navigation option
only if the current roster meets the growth-stage requirements for its
destination and any automatic transitions along the way. For example, a
General greeting hub can link to an activity limited to a single life stage.
If the Zoi bound to that role does not qualify, the greeting stays playable
and the activity button is absent. The framework never swaps the two Zois
to make a destination fit.

The roster stays fixed until Exit. Every connected scene keeps the same roles,
even if a different Zoi takes the lead. To add or remove a participant, end that
session and start one with the new roster.

## Example role declarations

This fragment describes a three-person scene. Put it in a scene file alongside
its ID, duration, frame rate and navigation, and replace the illustrative paths:

```json
"participants": {
  "male": {"body": "male"},
  "female": {"body": "female"},
  "second_female": {"body": "female"}
},
"anchor_participant": "male",
"tracks": {
  "male": "/MyPack/Animations/ThreePerson_M.ThreePerson_M",
  "female": "/MyPack/Animations/ThreePerson_F1.ThreePerson_F1",
  "second_female": "/MyPack/Animations/ThreePerson_F2.ThreePerson_F2"
}
```

Roles are stable names, not body types or player/NPC indices. `female` and
`second_female` each require a different Zoi with a compatible appearance body.
Other role names work equally well. Import one body track per role and keep
their timing and common origin aligned. [Exporting participants](first-animation.md#4-export-each-participant)

For a complete two-person example, compare HZoi's
[standing idle](https://github.com/acepleiades/HZoi-Reference/blob/main/packs/hzoi/scenes/01_standing_idle.json)
with its activity nodes. They preserve role IDs and requirements through
navigation. The reference does not contain authored three-person choreography.

Add-ons can follow the actor and target of each declared action even when
other Zois are present. Barrier Protection scopes a choice to the relevant
wearer and partner. SceneZOI Pregnancy uses the completing Zoi's directed
action to find the pair and skips a finish with ambiguous contacts.
[Write directed actions](scene-metadata.md#scene-fields) ·
[Group scenes and Pregnancy](https://github.com/acepleiades/SceneZOI-Pregnancy/blob/main/docs/group-scenes.md)

## Solo launcher and debug picker

With **SceneZOI manual start** off, the solo launcher limits the whole session
to GENERAL scenes, including navigation and automatic transitions. With it on,
the debug picker removes that GENERAL-only filter. The scene's role,
pair and furniture requirements still apply. The start mode stays fixed
for that session.

For a female-only standing branch, extend `scenezoi.solo_idle_female` to add
a button to the stock Solo Idle menu. The same session filters apply to
your extension.

To test your pack through the manual picker, give your entry loop
`starting_hub: true` or connect it to a compatible existing hub. The
selected roster must fit every role of an eligible start.

1. Open **Solo SceneZOI Session** below **AI Emote** on the controlled Zoi.
   In **Scene Settings → Debug**, enable **SceneZOI manual start**, then exit.
2. Choose **(Debug) SceneZOI manual start** on that Zoi or on available,
   supported furniture. If manual start was already enabled, begin here.
3. Select the intended participants. The picker permits one to three total.
   With one Zoi selected, the button reads **Start Solo**. The six browse
   tabs keep the numbered selection intact.

Debug start considers only loaded Zois. It includes the controlled Zoi and
current group members. Nearby Zois and visitors on the same lot appear if
they meet inZOI's **Basic** group rules.

The game measures proximity on a map grid across floors. By default the
search covers a 5 × 5 square, extending two 10-metre cells in each direction.
Same-lot visitors and group members can appear beyond that square.

Ghosts appear greyed out. The controlled Zoi starts selected and can be
removed, except when you control a ghost, who starts unselected. Either
way, you can pick two other Zois. SceneZOI checks for a matching scene only
after selection. If a Zoi becomes unavailable, reopen the picker and try again.

The bundled paired hubs require male/female appearance roles. A same-body
pair or three-person selection needs a pack supplying a matching starting scene.
See [entry and extensions](package-split.md#roles-entry-and-extensions).

After confirmation, SceneZOI checks compatibility, loaded Zois, ownership
and furniture availability. Your gameplay mod decides proposal and relationship rules.
A session without the controlled Zoi uses the [standard background deadline](addons.md#background-placement-and-lifetime). Larger rosters and other NPC starts use the [public API](addons.md).
The API returns failures for the caller to handle; the manual picker displays
its own notifications. [No-match handling](addon-authoring.md#handle-a-start-with-no-matching-scene)

<a id="gameplay-group-departure"></a>

## Native groups during a session

A session roster can include members of different inZOI groups and Zois
who belong to no group. Choosing participants, starting a session and
leaving it all preserve native memberships. For example, if two Zois from
a party of three start a scene together, all three stay in the party.

When you deselect the controlled Zoi for a background debug start, SceneZOI
checks each selected Zoi's membership again at startup. If a membership
changed, choose the participants again.

Add-ons can [ask for participants](addons.md#choosing-participants) without
starting a session. A gameplay mod can also [require a particular group or
an ungrouped roster](addons.md#keep-a-shared-gameplay-group) at startup.
The mod decides whether the Zois can step away from a native activity.

For a gameplay integration, finish conversations, walking and other setup
before requesting playback. Do not rely on the debug picker to choreograph an
encounter. [Plan an encounter](addon-authoring.md#plan-the-encounter)

## Attachments and cleanup

Attachments name their participant role. Two Zois can use independent instances
of the same mesh, with their own animation and materials. Ordinary attachments
can use multiple resources; the current region-replacement adapter allows one
body-region owner per participant. [Appearance choices](appearance-variants.md)

Navigation retains the roster, original outfits, anchor/furniture context and
selected speed. Exit releases the session's attachments and other owned state.
Connected scenes must keep retained attachment owner, mesh and profile identity
compatible. [Compatibility profiles](package-split.md#presentation-and-compatibility-profiles)

## Active-session safeguards

Separate rosters can run concurrent sessions. A Zoi cannot join another while
their existing session is preparing, playing or cleaning up. Check the API's
failure reply; the manual starter gives a toast and leaves the existing session
alone.

Switching the controlled Zoi changes which session the panel shows. Controlling
a Zoi outside every session hides it while the others keep playing. Each
session keeps its own roster and ownership. Furniture also needs enough free
seats for concurrent sessions. [Sofa reservations](furniture.md#sofa-authoring-and-placement)

Switching Zois exits [first-person view](playing.md#first-person-view), even
when both Zois are in the same scene. Click the eye again to watch from the
new participant’s perspective. Hover outlines and names return when you
control a Zoi outside all sessions.

## Participant task ownership

SceneZOI temporarily disables participant autonomy, clears queued interactions
and cancels current work through the game's cancellation path. It waits for
preparation before starting the animation and keeps unrelated tasks from taking
over during playback. Exit restores the original autonomy, collision and position.
Cancelled interactions are not reconstructed or resumed.

## Testing changes to entry

Test the intended roster through the picker, navigate between its scenes, and
Exit. Check normal movement and clothing restoration afterward. Try a roster
with no matching scene and a participant already in another session; both
should fail without disturbing the active session. For furniture, also try an
occupied object.

After changing packs, restart the game to load their declarations. Contributors
changing native entry bindings should also follow the
[hot-update checks](development.md#hot-update-readiness) and test a fresh launch.
