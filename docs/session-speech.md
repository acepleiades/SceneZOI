# Add a conversation to a scene

Two add-ons can give the same Zoi something to say. Submit each conversation to
SceneZOI as one exchange. The framework shows its native speech bubbles in
order and leaves a short gap when the speaker changes. The add-on chooses the
words, speakers and gameplay consequences. No extra panel is needed.

In SceneZOI 1.16.0 and later, each running session has an independent queue. Pass its session ID even
when the player controls someone else. Changing control leaves speech,
task holds and handoffs intact. Keep handoffs bounded so a decision can
time out safely if the player never opens that session's panel.

## A passing remark

Use the [B2 SDK](../sdk/README.md) to check that the active host reports
`get_version.result.features.session_speech == 1`. A scene creator can submit
an exchange directly. An add-on observing someone else's scene first registers
the `presentation` integration capability. Include `tasks` in that same
registration if the exchange should hold scene tasks. Keep ticking the SDK to
renew the integration. Subscribe to `speech_changed` if you want notifications.

Suppose your add-on defines a native SpeechBubble row named `MyMod_NiceView`.
After a scene enters playback, use its current snapshot and a real
participant ID. Each SDK transport request needs its own request ID.

```lua
client:request(owner, requestId(), "queue_speech", {
    session_id = scene.id,
    revision = scene.revision,
    key = "view." .. scene.revision,
    priority = 10,
    expires_in = 4,
    lines = {{
        speaker_id = guideId,
        row = "MyMod_NiceView",
        text_table = "/MyMod/String/ST_Conversation.ST_Conversation",
        text_key = "NiceView",
    }},
})
```

The native row provides the visible text. The optional StringTable reference
lets SceneZOI budget reading time in the player's language. A missing lookup
gets about 4.67 seconds. For deliberate pacing, supply `seconds` (3–30 real
seconds) instead. This is the **whole line**, including its native fade-in.
Set the native row's `LifeTime` long enough for the fastest supported game
speed. SceneZOI explicitly removes its row when the line ends.

## A decision with a reply

Send the question and answer in the **same request**. A third Zoi or a third
line goes in the same list. A loaded bystander may speak to a participant, or
receive a participant's line. At least one endpoint of every line must belong
to this session. Omitting `target_id` makes the speaker the target.

```lua
client:request(owner, requestId(), "queue_speech", {
    session_id = scene.id,
    revision = scene.revision,
    key = "route-choice.1",
    priority = 100,
    lines = {
        {speaker_id = guideId, target_id = guestId, row = "MyMod_AskRoute", seconds = 6},
        {speaker_id = guestId, target_id = guideId, row = "MyMod_ChooseRoute", seconds = 7},
    },
    hold_tasks = {{participant_id = guestId, task_id = "attention"}},
    handoff_seconds = 3,
})
```

Here `attention` represents a task defined for this scene. SceneZOI freezes
only the specified participant/task pairs, including completion, as soon as
it accepts the request. Animation continues. Holds cover waiting, speech and
the gaps between lines. Other add-ons' task controls still apply after the
exchange releases its own holds.

Set `handoff_seconds` (up to five seconds) only if a gameplay change must
settle before progress resumes. On `handoff`, apply the change and send
`finish_speech` with `session_id` and `key` after acknowledgement. For
`set_participant_policy`, pass the same `speech_key` to require that your
handoff is still active when SceneZOI executes the change. If the add-on
disappears, the deadline releases the hold. For a question awaiting player input,
submit only the question, let it finish normally, and submit a new exchange
when the player actually answers.

## Priority and timing

| Priority convention | When to use it | While another exchange is playing |
| --- | --- | --- |
| 10 or below | An ambient remark that only makes sense in the moment | A newer pending remark from the same caller replaces its waiting ambient remark. An active ambient line can yield to higher priority after its first 4.5 seconds, or sooner if its full authored time is shorter. |
| 50 (default) | A greeting or a witness reaction | Goes ahead of waiting ambient speech. Once it begins, its question and replies stay together. |
| 100 | A decision the player needs to understand | Goes ahead of waiting reactions. An already speaking non-ambient exchange finishes its turn. |

Priority accepts integers from 0 to 1000. Ties use submission order. One
exchange is active per session. Each line starts its reading clock
after the simulation receives the native show command. The 0.325-second gap and
reading time use unpaused real seconds. Every exchange supports 1–12 lines.
`expires_in` applies only while waiting (0.5–90 seconds, default 6 for ambient
and 30 otherwise). At 32 waiting exchanges, a higher priority request can
displace the lowest priority waiting one. An equal or lower priority request
gets a queue-full response.

## Ownership, interruptions and retries

- Supply a stable `key` for one occurrence. The same caller and key return the
  existing ticket. Use a new key for an intentional second exchange. The host
  retains the most recent 64 terminal tickets per session.
- The submitting client can use `get_speech`, `cancel_speech` and
  `finish_speech` with `{session_id, key}`. Poll through the same SDK client and Zoi carrier that submitted the ticket.
  If that carrier has no subscription, the host can deliver speech events to
  another subscribed carrier of the same add-on and client. Status includes `ticket`, `key`, `state`,
  `line_index` (count of lines delivered to the native renderer) and an optional
  `reason`. Native acknowledgement confirms dispatch. Verify readability in game.
- The owner receives `speech_changed` for queued, speaking, gap, handoff and
  terminal states. Polls can also observe `starting` during native dispatch.
  `finished` means normal completion. `failed`, `cancelled` and `expired`
  release all exchange holds. Handle all three before applying a consequence.
- Navigation, a stage change, session exit and integration
  release invalidate outstanding exchanges. Saving/loading does not replay old
  tickets. An offscreen encounter can resolve its gameplay without presenting
  a conversation. Ordinary inZOI speech and add-ons calling the game directly
  run outside this queue.

## Released examples

- **HZoi Gameplay** queues a walk-in reaction with a speaker outside the
  roster at priority 50. It can wait for a higher-priority exchange and
  lets scene tasks continue while the witness speaks.
  [Witness reaction code](https://github.com/acepleiades/HZoi-Gameplay/blob/v1.2.1/prototype/queen-bed/HZoiGameplay_4BD2AC16/lua/B2/EncounterWitness.lua) ·
  [Queue submission](https://github.com/acepleiades/HZoi-Gameplay/blob/v1.2.1/prototype/queen-bed/HZoiGameplay_4BD2AC16/lua/B2/Components/VenueInvite.lua)
- **SceneZOI Pregnancy** queues protection decisions at priority 100, holds
  the pair's Excitement tasks and uses handoff for a confirmed change that
  needs to settle before progress resumes.
  [Speech producer](https://github.com/acepleiades/SceneZOI-Pregnancy/blob/v1.1.0/workspace/lua/B2/SceneZOIPregnancy/SessionSpeech.lua) ·
  [Protection decisions](https://github.com/acepleiades/SceneZOI-Pregnancy/blob/v1.1.0/workspace/lua/B2/SceneZOIPregnancy/StagedProtection.lua)

For other integration operations, see [live controls](addon-controls.md).
