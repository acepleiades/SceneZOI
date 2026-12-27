# How would you create a gameplay mod for SceneZOI?

You can add pregnancy, STIs or other consequences to scenes that already
play in your game, start your own encounters, or keep attachments visually
consistent across animation packs. The examples below show what to listen for,
which framework features to use and where your mod makes the gameplay decisions.

[Pregnancy](#how-would-you-create-a-pregnancy-mod-for-scenezoi) ·
[STIs](#how-would-you-create-an-sti-mod-for-scenezoi) ·
[Prostitution](#how-would-you-create-a-prostitution-mod-for-scenezoi) ·
[Succubi and incubi](#how-would-you-create-a-succubus-or-incubus-mod-for-scenezoi) ·
[Vampires](#how-would-you-create-a-vampire-mod-for-scenezoi) ·
[Universal male genital override](#how-would-you-create-a-universal-male-genital-override-mod-for-scenezoi)

## Listen to sessions from any add-on

Set up the Lua SDK using the [add-on authoring guide](addon-authoring.md#wire-the-sdk).
This subscription uses `request` and `owner` from that guide. Use
`scope = "all"` to receive events from manual starts, HZoi Gameplay and other
add-ons. Choose only the events your mod needs.

```lua
request(owner, "subscribe", {
    scope = "all",
    events = {
        "session_started", "node_entered", "node_leaving",
        "task_completed", "session_ended",
    },
})
```

Use `session_started` to confirm playback, `node_entered` and `node_leaving`
to follow activity changes, and `task_completed` for the exact moment a Zoi
finishes a task. For consequences that need the Zois back in normal gameplay,
wait for `session_ended` and check `result_facts.cleanup_complete`. If your mod
loads during a session, use `list_sessions` and `get_session` to establish what
is currently running. A snapshot can show a completion count without telling
you what was happening when that completion occurred.

Keep your gameplay records on your side. For a task consequence, use the host
instance, session, participant, task and completion index to tell one event
from another. A booking or a pending native outcome can have its own saved ID
so it settles only once across reloads. SceneZOI retains recent results in the
current host, so resolve missed events promptly.
[Events and ownership](addons.md#events-and-ownership) ·
[Session results and history](addon-controls.md#observation-and-outcomes)

## How would you create a pregnancy mod for SceneZOI?

[SceneZOI Pregnancy](https://github.com/acepleiades/SceneZOI-Pregnancy) is a
released add-on licensed under **GPL-3.0-only**. It watches compatible
SceneZOI encounters, lets Zois talk about protection, and can start a native
pregnancy after an eligible unprotected finish. You can use it in manually
started scenes or with staged encounters from HZoi Gameplay.

Start by reading its [gameplay rules and algorithms](https://github.com/acepleiades/SceneZOI-Pregnancy/blob/main/docs/gameplay-and-algorithms.md).
If you have a different idea for what should qualify, how likely pregnancy
should be, or how Zois should respond, fork the project or use its source as
a reference for your own add-on. If your change fits the original mod, open a
pull request with the rule you want to change and an example of how it plays.
[Pregnancy source tour](../examples/addon/README.md#scenezoi-pregnancy)

### Identify the right completion

Listen for `task_completed` during a playing loop. Check that the completed
task is `excitement` and its `completion_event` is `orgasm`. Read the directed
actions in that event. SceneZOI copies the current scene before following
any completion route, so a later query can show a different scene.

For vaginal sex, match a `vaginal_sex` action whose **actor** is the completing
Zoi. Its **target** is the receiving Zoi. The SDK resolves role names to
Zoi IDs, so this also works when a scene has more than two roles. Use
`actor` and `target` for this check. `performer` tells you who drives the
movement and can be either Zoi.
[Action fields](scene-metadata.md#scene-fields) · [Completion events](scene-tasks.md#completion-and-subscriptions)

```lua
local Client = require("SceneZOIAddon.Client")

-- Call from the event handler. Return one unambiguous candidate to check.
local function conceptionTarget(event)
    local task, actor = event.task, event.participant_id
    if event.name ~= "task_completed" or event.phase ~= "playing"
        or event.node_kind ~= "loop" or not actor or not task
        or task.id ~= "excitement" or task.completed ~= true
        or task.completion_event ~= "orgasm" then
        return
    end

    local target
    for _, action in ipairs(Client.actions(event, actor)) do
        if action.actor == actor and action.type == "anal_sex" then return end
        if action.actor == actor and action.type == "vaginal_sex" then
            if not action.target or action.target == actor
                or (target and target ~= action.target) then return end
            target = action.target
        end
    end
    return target
end
```

SceneZOI Pregnancy uses the standard action and task for this check. Standing,
bed, sofa and shower scenes can all qualify. Pack authors can use the directed
`vaginal_sex` action and an Excitement task that reports an orgasm, with no
extra finish metadata. The example finds a candidate. Pregnancy also checks
the native pair, encounter origin and committed protection state before rolling.
[Pack author checklist](https://github.com/acepleiades/SceneZOI-Pregnancy/blob/main/docs/group-scenes.md#supporting-conception-in-a-content-pack)

### Use inZOI's pregnancy system

Check native eligibility before applying the result. inZOI exposes
`CanPregnancy` for checking a pair and `FB2BioComponent` for reading
pregnancy state. The native condition includes physical sex, existing
pregnancy and household capacity. Check its behavior with your script
context, including autonomous starts. An appearance body or attachment
doesn't determine whether inZOI can represent the pregnancy.
[Native condition](https://mod-docs.playinzoi.com/docs/modkit-docs/wiki/script-condition/cond-canpregnancy/)

Let inZOI handle the pregnancy test, progression, birth and genetics.
SceneZOI Pregnancy records each qualifying finish and draw once. After
successful cleanup it waits for any active emergency contraception window
to close, then rechecks native eligibility before starting a pregnancy. It
checks native state and parentage afterward. Follow its save journal if your add-on also needs a
pending decision to survive reload without rolling twice.
[Native handoff](../examples/addon/README.md#scenezoi-pregnancy) ·
[Native pregnancy commands](https://mod-docs.playinzoi.com/docs/modkit-docs/wiki/script-execution/exec-pregnancy/)

### Read the condom state

SceneZOI Barrier Protection supplies the controls and shares each wearer's
state through the participant policy API. On the same `task_completed` event
you used to identify the action, read `event.participant_policies` and find
`barrier_protection.external`. In that policy's `participants` table, use the
completing Zoi's ID to find their `on` value. Skip the conception roll when
`on` is `true`. A known `false` lets you consider a roll if the completion
and target are eligible. A missing policy or participant means protection is
unknown. The same gameplay state applies if a skeleton mismatch leaves the
scene playing with the original mesh.
[Barrier Protection integration guide](https://github.com/acepleiades/SceneZOI-Barrier-Protection#integration) ·
[Participant action policies](addons.md#participant-action-policies)

A gameplay mod that models infertility can include
`flags = {"scenezoi.pregnancy.infertile"}` and `actions = {"vaginal_sex"}`
in an [AUTO rule](addons.md#customize-auto) for the affected Zoi or pair.
Pregnancy checks the flag even if a manual choice or a higher priority rule
determines the condom state. For that pair it skips the protection discussion,
conception roll and new First Aid Kit window. Previous exposures and native
family planning remain unchanged.
[Pregnancy’s AUTO integration](https://github.com/acepleiades/SceneZOI-Pregnancy/blob/main/docs/development.md#automatic-protection-rules)

If you're making a barrier with its own body-region replacement, declare its
participant policy and bind a Scene Mode action to it. SceneZOI resolves the
automatic setting before the scene plays and publishes the committed state
on its events. [Barrier Protection source tour](../examples/addon/README.md#scenezoi-barrier-protection)

In SceneZOI Pregnancy, a Zoi can ask to remove a condom because a baby feels
right, because the moment feels intimate, or because taking a risk appeals
to that Zoi. The reaction can matter even when the encounter never qualifies
for a pregnancy roll. The mod uses queued speech for autonomous exchanges
and a native choice when the player needs to answer. It holds the pair’s
Excitement tasks as needed and asks Barrier Protection to apply a confirmed
decision for that pair. See [the different checks for conversation, conception
and First Aid Kit use](https://github.com/acepleiades/SceneZOI-Pregnancy#who-qualifies).
[Session conversation guide](session-speech.md) ·
[Participant policy delegation](addons.md#participant-action-policies) ·
[Native moodlets](https://mod-docs.playinzoi.com/docs/modkit-docs/wiki/script-execution/exec-addbuff/)

## How would you create an STI mod for SceneZOI?

Watch the activities as they play. Transmission can happen without an orgasm,
so an STI mod should follow scene changes and actual contact between the
relevant roles. The same observer can work during HZoi Gameplay, another
add-on's scene or a manual start.

### Model the route of exposure

Start with a few infections. Give each one routes and body sites that match
how it can spread. An EXPLICIT rating tells you how to classify the scene.
The action and its roles tell you which body sites were involved. Read the
infection state of both Zois to decide which could have exposed the other.

| Activity | What to model |
| --- | --- |
| Vaginal or anal sex | Chlamydia and gonorrhea can spread through either. The site exposed depends on the activity and role. [CDC on chlamydia](https://www.cdc.gov/chlamydia/about/index.html) · [CDC on gonorrhea](https://www.cdc.gov/gonorrhea/about/index.html) |
| Oral sex | Gonorrhea, chlamydia, syphilis, herpes and HPV can spread through oral sex. For example, an infection can pass from the genitals to the throat or from the throat to the genitals. HIV risk from oral sex is much lower than from anal or vaginal sex. [CDC on oral sex](https://www.cdc.gov/sti/about/about-sti-risk-and-oral-sex.html) |
| Skin contact involving an affected area | Herpes, HPV and syphilis can spread through contact with an area a condom may leave uncovered. Model coverage where it matters. [CDC prevention guidance](https://www.cdc.gov/std/treatment-guidelines/clinical-primary.htm) |
| Oral–anal contact, if you include it | This route can also transmit hepatitis A and B and some intestinal infections. Give it its own rules if your content describes that contact. [CDC on oral sex](https://www.cdc.gov/sti/about/about-sti-risk-and-oral-sex.html) |

Condoms and other barriers can reduce risk where they cover the relevant
contact. For example, condoms offer protection against infections spread
by genital fluids such as chlamydia and gonorrhea. A condom may cover only
part of the area involved in a skin-contact infection. Other forms of birth
control can prevent pregnancy without providing the same protection from STIs.
Choose probabilities for your game's balance.
[CDC on condoms](https://www.cdc.gov/condom-use/index.html)

### Use Barrier Protection as a dependency

Build on the released **SceneZOI Barrier Protection** add-on for condom
controls, automatic defaults and the committed protection state for each
wearer. SceneZOI Pregnancy already reads that state when a task completes.
An STI add-on can use the same policy to track protection throughout a scene.
[Barrier Protection integration guide](https://github.com/acepleiades/SceneZOI-Barrier-Protection#integration) ·
[Pregnancy's working example](../examples/addon/README.md#scenezoi-pregnancy)

Record the action, direction and protection state for each visit. Follow
`node_entered` and `node_leaving`, and use actual playing time to distinguish
an entered scene from a sampled one. For example, compare
`result_facts.playing_game_seconds` in snapshots before and after an observed
interval. It advances during gameplay playback, so a pause doesn't add
exposure. Read `barrier_protection.external` from the event's participant
policies. Use the vaginal or anal action's actor as the wearer, or the target
for fellatio, deep-throating and penile licking. Treat a missing policy or
wearer as unknown. Subscribe to `addon_control_changed` and
`appearance_changed` and compare the wearer's `on` value in each event.
An accepted toggle may still show the previous value while SceneZOI
prepares the swap. When the committed value changes, keep the earlier
interval and start a new one. The final `played_scenes` list helps check
whether an action played.
[Playback and history fields](addon-controls.md#observation-and-outcomes)

By default, Barrier Protection’s AUTO setting enables protection only for
vaginal sex. An STI mod can register [AUTO rules](addons.md#customize-auto)
to cover supported oral and anal actions as well. See the
[examples for gameplay mods](https://github.com/acepleiades/SceneZOI-Barrier-Protection/blob/main/docs/auto-rules.md)
for interaction with temporary effects and infertility.

If your add-on needs another barrier type, support for another action, or
more detail about what a barrier covers, open an issue or contribute a pull
request to Barrier Protection. Describe the scene and what your add-on
needs to read from it. Keep the infection and testing rules in your STI mod
so other add-ons can use the same barrier features.
[Barrier Protection repository](https://github.com/acepleiades/SceneZOI-Barrier-Protection) ·
[Open an issue](https://github.com/acepleiades/SceneZOI-Barrier-Protection/issues/new)

### Make testing and disclosure part of the gameplay

Give Zois a way to book a test, get the result after some game time and
arrange treatment or follow-up. Some infections can be symptomless.
Keep the infection state separate from what a Zoi knows. A result can
say which infection or site was tested and when, so a partner can talk about
their last test rather than having a permanent **Safe** status.
[CDC on testing](https://www.cdc.gov/sti/testing/)

Start with a UI panel for test appointments and results, plus a native
interaction such as **Talk About STI Testing**. A Zoi could share a result,
say they haven't been tested or decline to discuss it. A custom entry on
the native phone would need its own prototype. The [ModKit UI guide](https://mod-docs.playinzoi.com/docs/modkit-docs/modkit/project/uimod/01-overview/)
shows how to build a panel you can use today.

Test your STI mod with Barrier Protection installed. Try an early Exit, a
scene change, a three-Zoi session where only two have the relevant contact,
and a protection change mid-scene. Include a manual start and a start from
HZoi Gameplay. Check that a missing result or duplicate event can't apply
the same outcome twice.

## How would you create a prostitution mod for SceneZOI?

Build a booking app where a Zoi can register as a sex worker, go on duty, or
hire a worker. Start with a ModKit UI panel that opens from a keybind or
an interaction. A native phone app entry would need separate verification.
You can use inZOI's custom mobile messages for a booking confirmation or
client reply. [ModKit UI triggers](https://mod-docs.playinzoi.com/docs/modkit-docs/modkit/project/uimod/02-files/#02-3-triggers) ·
[Custom mobile messages](https://mod-docs.playinzoi.com/docs/modkit-docs/wiki/script-execution/exec-custommobilemessage/)

Give each booking an ID and store the worker, client, quoted fee, venue and
any special request. Reuse HZoi Gameplay's approach to invitations, walking
to the venue, preflight and scene start. Your booking rules decide who can
make or accept an offer. Call `validate_start` before confirming a booking
that needs a particular activity or task goal, then recheck the plan when
they arrive. If nothing fits, let the player choose another offer or venue.
[HZoi Gameplay's invitation flow](https://github.com/acepleiades/HZoi-Gameplay/blob/main/docs/gameplay-authoring.md) ·
[Handling a scene that doesn't match](addon-authoring.md#handle-a-start-with-no-matching-scene)

A client could offer a bonus if a particular action actually plays, if the
client completes Excitement, or if both happen. For a required action in
Auto-mode, add a `required_stages` entry with a matching action query. For
a completion requirement, set a goal for the client's Zoi ID. When deciding
the payout, read `result_facts.played_scenes` for actions that played.
Count completed tasks from `task_completed` and reconcile against the
final task counts. A selected animation, a preflight match or a full meter
alone won't earn the bonus. [Autonomous plans](addons.md#autonomous-scenes) ·
[Outcome and playback history](addon-controls.md#observation-and-outcomes)

Settle the booking after `session_ended` and confirmed cleanup. Decide whether
an interrupted booking earns a partial fee. Give each booking one settlement
record and recover missing end events with `get_session_result` while the
host retains a result. The app can show an unresolved booking if the result
or a transfer is uncertain. For the in-game payment, prototype a balance check
on the payer and test the native `ExchangeCurrency` execution, including
which entity pays and who receives the funds. [Currency component](https://mod-docs.playinzoi.com/docs/modkit-docs/wiki/luaapi/b2/components/fb2currencycomponent/) ·
[Native currency exchange](https://mod-docs.playinzoi.com/docs/modkit-docs/wiki/script-execution/exec-exchangecurrency/)

For a fixed fee, set the native exchange minimum and maximum to that same
amount. Try it with two separate households and confirm both balances. Keep
the fee and any bonus in the same booking settlement so a retry can't pay
either one again. If the contract says the client must finish *during* a
particular action, compare the action and completing participant in the
same `task_completed` event. A final completion count and a separate list
of played actions can't establish that timing.

Make scams and violence separate booking outcomes. A dishonest client might
refuse to pay, or a risky booking could lead to a confrontation after the
Zois return to normal gameplay. Test the fight interaction or supply your
own encounter. You can give the worker a moodlet to show what happened.
Distinguish those deliberate outcomes from an animation failing to start.
[Native moodlets](https://mod-docs.playinzoi.com/docs/modkit-docs/wiki/script-execution/exec-addbuff/)

## How would you create a succubus or incubus mod for SceneZOI?

Start with a night encounter or a **Summon** ritual on an object. Use the
B2 simulation clock to check the hour. Keep a save-scoped record of which
Zois are succubi or incubi, whether they know, and their powers. That gives
you a playable supernatural Zoi, an NPC who appears at night, and a way for a
Zoi to discover their own nature through a quest or the first time they drain
someone. inZOI's playable ghosts are a useful reference for state-specific
interactions, abilities and feedback. The exposed ghost and life APIs give
you existing behavior to study. A new native life state would be a separate
prototype. [Game clock API](https://mod-docs.playinzoi.com/docs/modkit-docs/wiki/luaapi/b2/systems/fb2timemanager/) ·
[Playable ghosts](https://playinzoi.com/en/news/9309) ·
[Life component API](https://mod-docs.playinzoi.com/docs/modkit-docs/wiki/luaapi/b2/components/fb2lifecomponent/)

Subscribe to `task_completed` and `session_ended` with `scope = "all"` if
you want this to work during scenes started by another add-on. Match a
supernatural Zoi and a human participant by their IDs and check the active
scene's declared actions before applying a drain. For example, each qualifying
Excitement completion could remove a measured amount of Energy from the human
and grant the succubus or incubus a temporary buff. Record the session,
participant, task ID and completion index so the same completion applies
once. [SceneZOI events](addons.md#events-and-ownership) ·
[How HZoi Gameplay applies native need changes](https://github.com/acepleiades/HZoi-Gameplay/blob/main/prototype/queen-bed/HZoiGameplay_4BD2AC16/lua/B2/EncounterConsequences.lua)

If you want a severe drain to be fatal, track a separate vitality reserve and
decide when it runs out. Queue the outcome from the drain event, ask the scene
to stop, and apply native death after confirmed cleanup once the target is
loaded and alive. Stopping a scene started by another add-on requires the
`interrupt` capability. [Interrupting a session](addon-controls.md#cooperation-between-independent-add-ons) ·
[Native death execution](https://mod-docs.playinzoi.com/docs/modkit-docs/wiki/script-execution/exec-death/)

## How would you create a vampire mod for SceneZOI?

Author a non-sexual feeding encounter using the shared `vampire_biting`
action. It can be GENERAL when all of its actions are GENERAL. Packs can
also add vampire biting to suggestive or explicit scenes and declare the
other actions that occur there. Use separate tasks for the vampire's Feeding
and the target's Blood Depletion, with rates that give the vampire time to
release the target after feeding. [Vampire example](addon-authoring.md#a-vampire-feeding-encounter) ·
[Define a task](scene-tasks.md#register-a-definition)

For a *Vampire: The Masquerade — Bloodlines* style choice, let Feeding
completion fill the vampire's reserve and let the player decide when to
let go. Use `end_policy = {type = "addon"}` and leave Feeding out of the
plan's goals. Handle both task completions in your own code. This keeps
the scene running after the vampire is satisfied.
[End policies](addons.md#end-policies-and-safety-stops) ·
[Task completion and repeated events](scene-tasks.md#completion-and-subscriptions)

### Give the player a reason to stop

Set the task rates so Feeding can finish early, leaving time to let the
target go before Blood Depletion maxes out. Keep the scene open after the
first task completes. On the second task, record which target reached the
limit, end the session and resolve the outcome after cleanup. On an early
Exit, the final task state can tell you how far Blood Depletion got.
Use that to account for the blood taken so far. Decide whether it is enough
to satisfy the vampire and whether the target recovers, passes out or dies.
Keep blood and hunger in your own save data between sessions.

In a test save, try stopping as soon as Feeding completes, continuing
until Blood Depletion completes, and ending early through SceneZOI's
**Exit**. Repeat with the same target to check that your saved blood
reserve and the session meter agree. For a sexual version, add the other
directed actions that actually play so pregnancy, STIs or other observers
can make their own decisions.

<a id="universal-male-genital-override-mod"></a>

## How would you create a universal male genital override mod for SceneZOI?

I would make a small add-on for players who notice that the same Zoi's
genital attachment looks different when they switch animation packs. The
add-on would use one model across those packs so the Zoi keeps the same look
from scene to scene.

### Start with one model

Pick one compatible model for the first version. When a scene starts, use
SceneZOI's attachment override to swap in that model for each male Zoi who
would already have a compatible attachment. This works with scenes you start
yourself and scenes started by other mods. The choice follows the Zoi as you
switch scenes. SceneZOI swaps in your model when it can use the skeleton
required by the scene's attachment. If the skeleton differs, the scene
plays with the next compatible choice, usually the pack's model. The add-on's
choice takes effect again in a compatible scene. Empty slots stay empty, and
clothing can still cover the model.

**SceneZOI Barrier Protection** is a working example. When protection is
ON and the skeleton is compatible, it swaps in a male genital attachment
with a condom and uses the scene's existing attachment animation. Follow
the model declaration first. For a consistent appearance across packs,
register your own model as the same kind of variant and select it with a
replace-only attachment override. Barrier Protection chooses its variant
through an action policy because it needs an ON/OFF switch.
[Barrier Protection source tour](../examples/addon/README.md#scenezoi-barrier-protection) ·
[Set up one attachment across packs](appearance-variants.md#use-one-male-attachment-across-packs)

Once that works, you could let players pick from the compatible models they
have installed and save their choice. Give them a **Use the pack's model**
option so they can switch back during a scene.

### Try it with two packs

Play scenes from two packs whose models use the same skeleton. Check that
your chosen model keeps moving with each scene's animation. Try a scene
with a different skeleton and check that it keeps playing with the pack's
model. Visit a scene without an attachment, then return to a compatible one
to see your choice again. Finally, turn off the override and check that the
current pack's own model comes back.
