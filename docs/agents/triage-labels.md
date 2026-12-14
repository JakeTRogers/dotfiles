# Triage Labels

The skills speak in terms of five canonical triage roles. This file maps those roles to the actual label strings used in this repo's issue tracker, and holds the evidence rule for tickets about the Global instructions.

| Label in mattpocock/skills | Label in our tracker | Meaning                                  |
| -------------------------- | -------------------- | ---------------------------------------- |
| `needs-triage`             | `needs-triage`       | Maintainer needs to evaluate this issue  |
| `needs-info`               | `needs-info`         | Waiting on reporter for more information |
| `ready-for-agent`          | `ready-for-agent`    | Fully specified, ready for an AFK agent  |
| `ready-for-human`          | `ready-for-human`    | Requires human implementation            |
| `wontfix`                  | `wontfix`            | Will not be actioned                     |

When a skill mentions a role (e.g. "apply the AFK-ready triage label"), use the corresponding label string from this table.

Edit the "Label in our tracker" column to match whatever vocabulary you actually use.

## Evidence before `ready-for-agent`

Every agent session loads the Global instructions (`agents/instructions.md`), so text added to them for a problem nobody has had costs every session. Check the claim in a ticket about them by its kind:

- **What the text says**, such as an outdated statement or a mismatch with a skill: reading is enough.
- **What an agent or command will do**: it needs an observed session or a test. If the ticket has neither, try the scenario in a scratch repo during triage.

Hold the ticket only after that trial: if no session, test or trial has shown the behavior, and the fix would add text to the Global instructions, apply `needs-info` and say what would settle it.
