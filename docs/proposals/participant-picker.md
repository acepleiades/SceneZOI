# Choosing Zois without changing their groups

**SceneZOI design proposal · 16 December 2026**

> This study describes the original group picker and proposed replacement.
> For current behavior, see [debug selection](../group-support.md#solo-launcher-and-debug-picker)
> and [add-on candidate lists](../addons.md#choosing-participants).
> **Implementation update.** The SceneZOI picker and all session starts
> now [leave native groups intact](../addons.md#keep-a-shared-gameplay-group).
> Group conditions remain optional for gameplay add-ons.

## Why SceneZOI needs its own picker

**Opening the old debug picker could make a Zoi leave a group before
the player chose anyone.** Closing the window could not undo that
departure. If the group was holding a social event together, even a
cancelled selection could disrupt the event.

SceneZOI originally borrowed inZOI’s **Create Group** screen to choose
participants. That tied choosing a cast to the game's rules for forming
and managing groups.

### What players gain

1. **Keep existing groups intact.** A player at a party should be able to
   click a sofa, check a guest’s profile and change their mind without
   disturbing the party. If the player sends an invitation, the eventual
   scene start must [protect the group too](#starting-a-scene-after-a-selection).
2. **Choose freely when the event permits it.** The native screen
   blocked most grouped inviters. On a shared date HZoi Gameplay could
   automatically pick the date partner instead. A dedicated picker lets
   the player choose. The gameplay mod checks the invitation before anyone walks.
3. **See eligible choices up front.** The native screen could show
   someone outside an add-on's candidate list. SceneZOI caught the
   mismatch after selection. The new picker can omit those cards and
   explain temporary restrictions on dimmed ones.
4. **Choose whether the controlled Zoi takes part.** In the debug launcher,
   the player can deselect the controlled Zoi and start a background scene
   between two others. In **Have Sex Here**, the inviter stays selected
   and the player chooses the partner. The caller sets this rule.

### Why the picker belongs in SceneZOI

5. **Assign roles explicitly.** SceneZOI already matches Zois to authored
   roles. A mod can ask the player to choose a vampire and a target, or
   fill several distinct roles, without guessing what click order meant.
6. **Support different kinds of gameplay.** A supernatural mod might
   specifically need a ghost that Create Group greys out. A group photo
   might need a different number of participants. Each caller supplies
   its own candidates and limits. Group autonomy has no part in casting.
7. **Give every add-on the same interface.** One localized picker can
   provide portraits, relationship meters, profiles, filters and numbered
   selections to every gameplay mod that uses it.
8. **Reduce dependence on game updates.** The native integration hides
   group options, temporarily changes a group size limit and intercepts
   group creation. Owning the selection flow removes those dependencies
   when inZOI changes how groups work.

**SceneZOI owns selection.** It displays the candidates and returns the
chosen IDs and role bindings. **The gameplay mod owns the decision** to
invite someone or request playback, along with any consequences. Confirming
a selection alone must never change a group or schedule an action.

[Try the interactive layout study](participant-picker-preview.html) in a browser
after downloading the HTML file. It uses invented characters, drawn portraits
and sample data. Try the empty Family tab, remove the first selection, open
a profile, then switch from casting a scene to picking a guest. The study
has no game connection. All new API names below are proposals.

- [What the game does](#what-the-game-does)
- [Layout and interaction](#layout-and-interaction)
- [Group handling before and after migration](#group-handling-before-and-after-migration)
- [What callers supply](#what-callers-supply)
- [Examples and integration](#examples-and-integration)
- [Native UI feasibility](#native-ui-feasibility)
- [Verification and rollout](#verification-and-rollout)

## What the game does

I tested the **Create Group** and **Edit Group** screens in a running
Windows game, with SceneZOI 1.12.0 installed. The game executable reported
`20261208.17895.W-364526`. Measurements below are from the live widget
tree at 1920 × 1080, DPI scale 1, together with screen captures. This is a
record of this build. It does not establish which inZOI update introduced
each feature.

I used the visible UI and inZOI's developer interface to change selections,
read the actual group membership and inspect the pause state. The examples
use letters in place of player names. No save, screenshots, group IDs or
logs are needed to ship the picker.

| Action in the native UI | Observed result | Design consequence |
| --- | --- | --- |
| Open Basic, change tabs and scroll to the end | The world stopped. The HUD and checkmarks remained active. The last row became fully visible while the first row slid under the header. | Keep the list scrollable independently of the header and action button. |
| Switch to Family with three selected | The grid went blank, the count remained **3 / 4**, and returning to All restored the numbered choices. | A tab changes the visible subset. Always offer a way to see and remove hidden selections. |
| Click a dimmed ghost | The native tile list reported a selected row but the count and badges did not change. | Never infer the roster from a focused row, hover, or the widget's selected index. |
| Select a fourth Zoi, then remove number 2 | **4 / 4** became **3 / 4**. Numbers 3 and 4 became 2 and 3 in their original order. | Store IDs in pick order. Recompute badges after removal. |
| Click the controlled portrait, then deselect the remaining Zoi | The remaining Zoi became number 1. At **0 / 4** the OK button dimmed. | Self can be optional. Keep the controlled Zoi as the relationship viewer. |
| Change Basic to Date | The limit fell from four to two. One roster went from seven candidates to six. A further click at **2 / 2** did not displace the chosen partner. | Capacity and eligibility come from the use case. Never silently replace a selection. |
| Open two different ID-card icons | Both opened the game's **Mutual Feelings** and **Relationship Log** window for the correct person. The less familiar Zoi had locked fields. | Profile and selection need independent hit targets. Preserve native information locks. |
| Switch to Relationship Log and close the profile | The underlying picker retained the same count and numbering. The clock stayed paused. | A child window must return focus to the same card without committing the draft. |
| Cancel with × and reopen | No group was created. The next Basic picker started at **1 / 4**. All had a different number and order of candidates. | Build a fresh snapshot on each open. Never use a tile index or name as identity. |

### What actually creates a group

1. I selected the controlled Zoi A, then B and C. All three still had
   **no group** until OK. Afterwards the game reported one Basic group
   with A leading, three members and native group autonomy settings.
2. Edit Group reopened at **3 / 4**. I removed B from the draft. The
   simulation still reported three members. Closing with × preserved the
   group, its leader, membership and settings. One Escape keypress in this
   run left Edit Group open. Use × as the verified native cancel control.
3. A used **Leave Group**. The same group survived with B leading and C
   still a member. Removing B through the game tools dissolved the pair.
4. In a fresh Basic picker I deselected A and chose C then B. After OK,
   the native group query reported C and B as the only members, yet
   returned A as leader. A's own query said ungrouped. This is a specific
   observation about native reporting, not a rule for assigning roles.
5. I disbanded the test group and checked all three Zois again. None
   belonged to a group. I left a draft open, with no confirmation.

The developer command that opened Create and Edit reported a queue failure
with `EditZoiGroup` even though the modal opened. The leave action also
reported this result and still changed membership. Verify the window,
pause reasons and group state independently of a queue return value.

### What belongs in each filter

The six icon buttons appear in this order. These counts are one snapshot,
not fixed rules. The All list changed on reopening. The controlled portrait
sits outside the candidate grid.

| Button | Icon | First sample | Detail |
| --- | --- | ---: | --- |
| All | Four squares | 7 | Includes a card with no relationship meters. |
| Household | House | 4 | Household membership and a family relationship are distinct. |
| Business | Briefcase | 2 | A visible Business row alone did not establish filter membership. |
| Love | Heart | 5 | Included dimmed ghosts in this save. |
| Family | Footprints | 0 | No placeholder text in the native grid. |
| Friendship | People | 5 | The same Zoi can appear under several tabs. |

Basic, Family, Date and Travel in the **Group Type** menu showed limits
of 4, 4, 2 and 8. Leave this whole menu and **Group Autonomy** out of
SceneZOI. A group type and a browse tab serve different purposes.

## Layout and interaction

Keep the compact lower-right panel. At the reference resolution the
main panel spans approximately x 1492–1904, y 380–1010. The native
options panel occupies another 248 px to its left across an 11 px gap.
Removing it leaves the player a much clearer view of the scene.

| Element | Reference geometry in pixels | Proposed behavior |
| --- | --- | --- |
| Shell | About 412 × 630, right inset 16, bottom inset 70 | Rounded translucent charcoal with a darker fallback when blur is unavailable. Respect UI scaling and the HUD safe area. |
| Heading | Title and small count pill at top left, × hit area 32 × 32 at (1867, 385) | Localized action title and filled / total slots. Click the count to review all selections. |
| Controlled portrait | Center (1698, 470), 50 × 50 button, about 62 across with halo | Show a numbered badge when selected. A lock and explanation replace the remove affordance when required. |
| Filter row | Six 22 × 22 controls beginning at (1736, 480), about 27 px apart | Distinct active tint, tooltips and keyboard focus. Keep visual order independent of native enum values. |
| Scrolling area | (1502, 510), 396 × 438 | Two 194 × 158 cells per row, roughly 4 px inset for the card face. Reserve the trailing gutter for the slim scrollbar. |
| Card | About 186 × 150 visible, name along the top and status below | Portrait on the left, room for a household badge. Preserve names with a tooltip when truncated. Use the relationship to the viewer, even when the viewer is unselected. |
| Profile and gauges | ID-card button 24 × 24. Three 104 × 18 label areas with thin bars below, about 29 apart vertically | Preserve the game's relationship order, labels, icons and midpoint. Omit unavailable rows. Never fabricate a zero or replace Family with Romance. |
| Selection | About 45 × 25 at top right | A gentle pulse on selectable checks. Replace with a solid blue number and outline on selection. Ineligible cards have no pulse. Offer a reason on hover or focus. |
| Footer | OK hit area 140 × 36 at (1759, 958), bottom padding 16 | Keep Invite, Choose or Start fixed. Add a short reason beside a disabled action. Never activate on hover or timeout. |
| Native profile | Centered, about 1034 × 650 at (443, 215). Close hit area 30 × 30 at (1432, 230) | Reuse the actual profile when independently accessible. Maintain the underlying picker state. |

Use the visible width and height after UI scaling. Anchor to the right
and above the bottom HUD, reduce the grid height before shrinking text,
then fall back to one column. Keep focus in the modal. Support the wheel,
scrollbar dragging, keyboard traversal, Enter to activate the focused
control and Escape to close the topmost layer. Consume the closing input
so it cannot hit the world behind the panel. Respect reduced motion.
Render only visible cards and a small scroll buffer. Bind portraits by ID and request
generation so a late image cannot land on a recycled row.

### Two small departures from the native design

- **Explain empty results.** A narrow tab can say “No family members here”
  with **Show all**. If there are no eligible choices, show “No one is
  available for this role” or a localized explanation from the caller.
  Clearing filters must never reveal an excluded Zoi.
- **Make hidden choices accessible.** Clicking the count opens the ordered
  choices, including off-tab selections. A fixed role stays locked. A
  flexible roster compacts after removal. A named role becomes vacant
  without moving someone else into it. Reaching the limit never hides
  already selected rows or disables removal.

Show named relationships and household roles together when both apply.
For example, a card can show **Sweetheart** and **Roommate** on one line.
Keep each level beside its own meter, even if two meters share a label.
Leave out the native relationship progression banner and its blue card
background. Reserve the blue card and number for participant selection.
Keep relationship editing and autonomy in their existing game screens.

<a id="where-scenezoi-currently-touches-groups"></a>

## Group handling before and after migration

Selection and playback are separate operations. Both must leave groups intact.

| Path | Before migration | Current behavior |
| --- | --- | --- |
| [Add-on partner picker](../addons.md#choosing-a-partner) | Refuses an already grouped initiator. The native candidate list opens before SceneZOI checks the returned partner against `candidate_ids`. | The original operation remains available. `open_participant_picker` instead uses SceneZOI’s own candidate list. |
| [Starter UI](../../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOIStarter/Entry.lua) and [group interception](../../modkit/SceneZOI_93C44199/workspace/lua/B2/Systems/B2ZoiGroupManager.lua) | The partner flow hides options, temporarily changes the default group capacity to two and intercepts group creation. | The new flow never enters these paths, even on cancel or UI failure. |
| [Debug selection](../group-support.md#solo-launcher-and-debug-picker) | Manual entry could remove group members even before the player confirmed a selection. | The launcher requests an ordered roster and leaves membership in place. |
| [Actual start](../addons.md#keep-a-shared-gameplay-group) | Omitting `expected_group_id` could remove participants from their groups. | Each participant keeps their membership. An explicit condition can prevent a start if membership changes. |

**No temporary group.** Opening, browsing, viewing a profile, confirming,
cancelling and closing on error must make zero calls to create, edit, join,
leave or disband a group. Never rewrite a group limit, leader, autonomy,
queue or social event. No cleanup step should have to reconstruct anything.
Even a perfectly restored group ID would not prove that an event survived.

### Starting a scene after a selection

The gameplay mod checks event duties before routing the pair and again
before playback. When an invitation depends on group membership, pass
the same [optional condition](../addons.md#keep-a-shared-gameplay-group)
to `validate_start` and the actual start.

| Intended roster | Condition on current SceneZOI builds |
| --- | --- |
| Any combination, including Zois in different groups | Omit `expected_group_id` on a host advertising `features.preserve_groups_by_default == 1`. |
| All ungrouped | Use `expected_group_id = "none"`. |
| Everyone in one specified group, including a subset of its members | Use the group's ID, for example `expected_group_id = "60"`. |

Preflight checks the format. The simulation evaluates the condition at
startup and refuses a mismatch. For a background debug start SceneZOI
checks each selected Zoi's membership independently. The public API
has no per-participant membership condition. If an add-on depends on
specific different memberships, it must check those details itself.

Test whether native group AI pulls Zois away during playback. Compare
the event, membership, leader, group autonomy and other members’ queues
before play, on interruption and after Exit.

## What callers supply

Use the [existing add-on transport](../addons.md#supported-transport).
Add `features.participant_picker == 1` to `get_version` once the capability
works. Keep `open_partner_picker` and its event intact for existing clients.
A caller requiring isolation must never silently fall back to Create Group.

The gameplay add-on handles the B2 simulation rules and listens for results.
SceneZOI handles B1, the local client that owns the window. Only SceneZOI
ships UI assets. Add-ons do not need to register a UI app or patch the
native picker.

### Can the controlled Zoi be deselected?

Make this explicit in every roster request. One `self` parameter covers
three cases. `initial_ids` determines the starting selection for the
optional case. It never overrides a lock.

| Caller | `self` | On open | After clicking the controlled portrait |
| --- | --- | --- | --- |
| Debug session start | `"optional"` | The controlled Zoi starts as number 1. | Remove or add that Zoi. Two other Zois can start a background scene together. |
| HZoi Gameplay venue invitation | `"required"` | The controlled inviter is locked as number 1. | Explain the lock. The only editable choice is the partner. |
| A mod casting other Zois only | `"excluded"` | Show the viewer for context, outside the count. | Keep the viewer out of the cast. |

Enforce the rule in the host as well as the card, portrait, keyboard and
review controls. Reject a forged or stale confirmation that omits a required
viewer or includes an excluded one. Never infer the flag from the add-on
name, roster size or category. For named roles the same lock is expressed
by `locked_id` on the appropriate slot.

The [debug example](#cast-a-scene) and [invitation example](#have-sex-here)
use the same view. Switching the control policy requires no UI code in
the caller.

### Request contract

The B2 add-on sends `client:request(owner, request_id, "open_participant_picker", arguments)`
on the controlled Zoi. SceneZOI derives the **viewer** from that owner and
checks possession. Selecting other Zois does not change who sees the profile
or whose relationships the meters describe. The built-in debug launcher
can call this same picker internally without going through an add-on.

| Proposed argument | Meaning |
| --- | --- |
| `title`, `confirm` | Localized plain text for this action. Default to “Choose Zois” and “Choose”. SceneZOI owns common controls, counts, tooltips and errors in the 15 game languages. Escape text, never accept markup. |
| `candidate_ids` | Required ordered array of distinct positive decimal strings, including the viewer for required or selectable self. Stable display order. An empty array with no fixed participants opens an empty state. Missing or malformed data is an error. Never widen to nearby Zois. |
| `disabled` | Optional map from a listed ID to a short localized reason. Show the card dimmed, without a selectable check. Omit a person entirely if the interaction would be hidden. |
| `mode = "roster"` | `min` and `max` count all selected Zois. `self` is `required`, `optional` or `excluded`. Optional `initial_ids` seed an ordered selection. Required self is locked first. Optional self can be removed and reselected. |
| `mode = "roles"` | An ordered `slots` array. Each required slot has a unique `role` and a localized `label`. Optional slot `candidate_ids` narrow the request list. Optional `locked_id` fixes a valid occupant. A viewer can fill an eligible slot like anyone else. |
| `scene_id` | Optional in roles mode. Require exactly the authored role keys and intersect slot eligibility with the scene's technical role requirements. Without a scene, role labels belong to the caller. |

Validate the entire shape before acquiring input. Reject duplicate IDs,
unknown references, locked conflicts, impossible bounds and contradictory
arguments. An empty list is valid when no required or seeded ID is missing.
A well-formed list with too few *available* people is a valid
empty or incomplete state. Explain it and allow cancellation. Respect the
existing 64 KiB request limit. Transmit neither textures nor Lua functions.

**Three separate questions** determine what a player sees.

1. Who belongs on the list? The caller supplies candidates in one pass using
   the same rules as the initiating interaction. A player cannot expand this
   set with a tab. The framework imposes no universal romance, age, species,
   ghost, household or group rule on browsing.
2. Which cards can fill this slot? Apply disabled reasons, existing picks
   and role constraints. Use a single active slot and show its name. With
   named slots, a number is the slot position. Clearing slot 2 leaves
   number 3 in place. Expose vacant slots in the count review.
3. Which cards does the player want to see? Intersect the result with one
   of the six browse tabs. Use native relationship category membership
   where available. Never derive a tab by translating a meter label or
   testing whether a gauge happens to be present.

Separate **viewer**, **ordered participants**, **role bindings** and
**initiator**. Roster numbers describe click order only. Keep the existing
[scene matcher](../../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOI/SceneSearch.lua)
responsible for assigning compatible roles when no bindings were requested.
For named roles, preserve explicit choices and return participants in slot
order. If only B can fill the last slot, prevent assigning B to an earlier
slot when that would strand the last one. Use distinct matching on the
remaining eligible sets. Never swap a choice behind the player's back.

Build the eligibility sets, visible relationship summaries and category
indexes once per open. Cache matching by selection revision and active slot.
Scrolling and pulse animation do no simulation work. Refresh availability
on a meaningful invalidation and validate the completed roster again.
Keep the existing scene, technical, furniture and pair checks at start.
An invitation may still be declined.

### Lifecycle and ownership

1. **Accept.** B1 owns one picker at a time. Key it by host instance, owner
   entity, add-on, client and request ID. Return an immediate `accepted`
   acknowledgement before pausing. A competing open gets `picker_busy`.
   Identical retries replay the acknowledgement. Changed payloads under
   the same ID fail. Prepare all B2 data needed for browsing first.
2. **Present.** Give the view an opaque per-open token. Keep the draft
   in B1 or its local view. Handle filters, focus, portraits and profile
   return without waiting for a paused simulation tick. Validate IDs
   against B1's original request. Never trust a UI-provided binding.
3. **Finish once.** Freeze the result before dismissal. Release only the
   picker's input and pause ownership. Deliver a directed
   `participant_picker_finished` event with the original `request_id` and
   `outcome` of `confirmed`, `cancelled` or `unavailable`. Only confirmation
   carries `participants` and, for named roles, `bindings`. No session,
   reservation, walk, invitation or side effect follows automatically.
4. **Recover.** Extend `get_request_status` to expose the stored picker
   outcome under the original request, including while pending. Today's
   cached acknowledgement alone cannot recover a lost completion. Keep
   the pending entry alive, bound completed entries and deduplicate result
   handling in the caller. A delayed event must never send a second invite.
5. **Cancel safely.** × and Escape cancel the draft. Close a child profile
   first. A proposed `cancel_participant_picker` takes `picker_request_id`
   from the owning client. Cancel on control change, owner loss, world
   teardown or UI failure. Invalidate old tokens and discard late clicks.
   If the host disappears, clear local state on re-negotiation. Never save
   or resume a draft across loads.

Use timeouts for a failed open or lost transport, never for reading a card.
The SDK's 12-second retry window concerns the acknowledgement. A pre-paused
game may delay B2 delivery. The view must still close immediately and the
result must wait for normal delivery without forcing play.

## Examples and integration

These fragments are proposed `arguments` and result data, using invented
IDs. They are not requests the released SDK can send yet.

### Have Sex Here

The venue belongs to the invitation. Keep the selected sofa, bed or ground
location in the caller's request state. The picker only needs the possible
participants. The controlled Zoi is fixed in slot 1.

```json
{
  "title": "Choose a partner",
  "nearby": true,
  "confirm": "Invite",
  "mode": "roster",
  "self": "required",
  "min": 2,
  "max": 2,
  "candidate_ids": ["1001", "1002", "1003"]
}
```

1. In HZoi Gameplay, include the controlled inviter and loaded Zois
   who meet the direct invitation’s relationship score threshold. Use
   `nearby = true` for the debug picker's proximity rule. Grey out
   qualifying ghosts. Show a notice if no partner is selectable.
2. Keep the controlled Zoi in the first slot even on a grouped date.
   Let the player choose the second Zoi.
3. On `{"outcome":"confirmed","participants":["1001","1002"]}`,
   re-resolve both Zois and check invitation and event rules before
   walking. Recheck any required group condition at startup.
   Cancelling a selection has no relationship consequences.
4. Keep direct invitations and autonomous invitations out of the picker.
   Separate the existing five-minute wait in Gameplay from player reading
   time. Keep bounded waits for failed transport and routing.

### Cast a scene

Keep the [debug launcher's current one-to-three limit](../group-support.md#solo-launcher-and-debug-picker).
The four places in the native Basic group are unrelated to this cap.

```json
{
  "title": "Choose Zois",
  "confirm": "Start",
  "mode": "roster",
  "self": "optional",
  "min": 1,
  "max": 3,
  "candidate_ids": ["1001", "1002", "1003"],
  "initial_ids": ["1001"]
}
```

With 1001 controlled, remove 1001 and choose 1003 then 1002. The result must
be `{"outcome":"confirmed","participants":["1003","1002"]}`. Start the
compatible background session between **only those two**. For a ground
start, 1003 sets the place. For a furniture start, preserve the clicked
venue. Keep 1001 in control, outside the cast, free to act and still the
viewer for relationship data. Never append the viewer to the result.

A single valid selection can use **Start Solo**. A foreground add-on start
still requires the controlled initiator. For an NPC-only cast use the
[supported background path](../addons.md#background-placement-and-lifetime)
with a loaded participant as initiator. All Zois keep their groups,
including the unselected viewer.

### A vampire scene with distinct roles

A vampire mod may supply its own feeding rules and labels. Here the viewer
is the vampire. The other role has its own candidate set. The mod can
allow a ghost or exclude one without changing SceneZOI.

```json
{
  "title": "Choose who to feed on",
  "confirm": "Choose",
  "mode": "roles",
  "candidate_ids": ["1001", "1002", "1003", "1004"],
  "slots": [
    {"role": "vampire", "label": "Vampire", "locked_id": "1001"},
    {"role": "target", "label": "Target", "candidate_ids": ["1002", "1004"]}
  ]
}
```

```json
{
  "outcome": "confirmed",
  "participants": ["1001", "1004"],
  "bindings": {"vampire": "1001", "target": "1004"}
}
```

Only pass these bindings unchanged to [scene search](../addons.md#search-and-session-restrictions)
if the pack uses those role keys. Otherwise map them explicitly. The
add-on controls the feeding task, interruption and consequences. The same
contract works for a photographer and subject, a dance instructor and
students or a group photo.

## Native UI feasibility

**Prototype the face, profile and pause path before building the whole
grid.** A convincing static layout does not settle any of those questions.
The retail group screen proves the game can display them. It says little
about which helpers an independent mod can safely call.

| What we saw or found | First implementation test | If it fails |
| --- | --- | --- |
| In the live picker, opening a profile added a second pause reason. Closing it removed only that reason. | Open a separate SceneZOI modal at play, fast speed and while already paused. Verify stopped simulation time, live UI input and exact restoration after a nested profile. | Test a SceneZOI-owned native modal. Do not use a pause cheat, clear global pause flags or ship a broken input path. |
| The ModKit lists `UB1RelationshipSelectZoiWidget.OnClickZoiProfileButton(InSelfEntityId, InTargetEntityId)` with native entity IDs. | With Create Group completely closed, look for the standalone HUD profile route behind that callback. Open a known and unfamiliar target from a minimal test button. Check both tabs, information locks and return focus. | Omit the button pending a safe route. Do not open an invisible group screen, borrow a pooled row or implement a second relationship editor. |
| `UB1RelationshipEntryData.Portrait` and `UB1PortraitComponent` expose texture candidates. Six nearby character records had empty `portrait_url` values while the picker showed faces. | Use the live portrait texture in a native image with `SetBrushFromTexture`. Test whether ModKit can present the same texture in its web UI with correct lifetime and clipping. | Prefer native cards if the web bridge lacks textures. Use a neutral silhouette for an individual missing portrait. Never write portrait files to disk. |
| The live contact and visitor lists had different populations and limited labels. The relationship widgets expose icon, label and signed gauge helpers. | Compare a known household member, a stranger and a relative. Check `UB1RelationshipGaugeTagWidget.SetRelationship`, `UB1RelationshipIconWidget.RefreshUI` and `UB1RelationshipGaugeWidget` with the correct viewer. | Render only data the viewer has unlocked. Suppress unknown rows. Do not guess levels, bands or membership from a string. |
| An [earlier investigation](https://github.com/acepleiades/SceneZOI/blob/e0cb40d64bb8c313d5c7309c3c5605b231569892/docs/investigations/participant-selection-options.md) did not establish a callable general selector. The installed `UB1CoopSelectUIHandler` declaration exposes `SelfEntityId`. | Check for a genuinely independent selector that accepts an allowlist, arbitrary cardinality and a result callback. | Own the selection model in SceneZOI regardless of which presentation primitives work. |

The symbols above are leads in the installed ModKit's
`Content/Data/Lua/luals-defs`, not a promise of runtime access. In B2,
inspect `FindProfileUnlockedData`, `FindRelationshipData` and
`FindRelationshipStatData` on `FB2RelationshipComponent` for the authorized
summary. Never send a full private profile to the web view. In B1,
[MenuRules](../../modkit/SceneZOI_93C44199/workspace/lua/B1/SceneZOIStarter/MenuRules.lua)
has an existing texture assignment example.

### Presentation and pause

Try a separate, initially inactive `scenezoi-picker` app in the
[UI registry](../../modkit/SceneZOI_93C44199/ui/uimod_apps.json). Give it
its own namespaced open, ready, action and closed messages. Keep the
selection model independent of the renderer so a native widget can use
the same contract. Use the installed ModKit's `ws_uimod.md` and modal
dialog template as starting points. Verify the actual retail behavior.

- The current overlay's normal request loop has a pause guard. Do not
  depend on it or a B2 tick for the next click. Verify a UI event can
  wake the picker, dismiss it and release input while the world is stopped.
- The native group picker can pause. A previous mod dialog captured clicks
  without stopping the simulation. Measure the game clock and pause owners
  on every close path, including a profile closed by the game.
- A renderer that cannot safely pause and release input is a blocker.
  Independent native profiles are a separate capability. Accurate portraits
  and gauges are the quality target. Decide the renderer after these tests.

## Verification and rollout

| Test | Evidence required before migration |
| --- | --- |
| Group isolation | Compare actual group IDs, leader, ordered membership, autonomy settings, active event and action queues before open, after selection, on cancel and on confirmation with no downstream action. Instrument the group mutation calls and assert zero. |
| Guarded playback | Test two ungrouped Zois, a subset of a group, two groups, one grouped Zoi, a shared date and a group change while walking. No accidental departure on rejection, interruption or exit. |
| Eligibility | Compare direct invitations and venue cards at the same instant. Check a household member, unrelated guest, busy participant, ghost accepted by one caller and excluded by another, and an empty allowlist. |
| Selection | Try 0, 1, max and one beyond max. Remove self and a middle choice. Hide choices with Family. Review and remove a hidden choice. Fill slots out of order. Verify locked positions, duplicate prevention and a last-slot conflict. |
| Controlled Zoi | In debug, remove A and start B + C. Confirm A is still controlled and can act. In Gameplay, try removing A from the portrait and count review, then inject a result containing only B + C. All must fail without issuing an invitation. |
| Profiles and input | Open two profiles, switch tabs, close one layer at a time. Check a locked profile and a disappearing target. Verify clock, camera, WASD, mouse and Escape on return. No click reaches the world. |
| Failure handling | Duplicate open, simultaneous callers, double confirmation, late portrait, stale IDs, lost completion, timeout, control switch, reload and host replacement. One terminal outcome per live request and no stale start. |
| Visual and performance | Compare 1920 × 1080 at scale 1, 1280 × 720, ultrawide, larger UI scale, long translations and a long list. Check bottom row, focus and scroll. Count eligibility calls while idle and scrolling. Expect zero. |

Log the request correlation, counts by eligibility reason, active slot,
picker stage, final outcome, group guard result and pause release in
SceneZOI diagnostics. Keep profile details and images out. A caller should
log invitation and routing results separately.

1. **Prove the risky pieces** with one portrait, one profile button and
   nested pause. Verify zero group mutations with all group UI closed.
2. **Build the picker in SceneZOI** and test it with a neutral sample
   caller. Ship the negotiated operation only after lifecycle checks pass.
3. **Migrate the debug launcher and HZoi Gameplay independently.** Keep
   older clients working. Compare actual event state through start and
   exit before enabling the new path for players.
4. **Evaluate mixed groups** through both debug and add-on starts.
   Verify that a different group for each Zoi survives the session.
