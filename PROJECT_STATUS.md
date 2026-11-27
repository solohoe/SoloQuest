# Project status

## Phase 5 character and gameplay

Added a layered pixel-art character with original equipment and boss artwork, customizable hair, skin, clothing and classes, and nine pose previews. The Home and Character tabs react to studying, rest, progress and health. Character equipment, an inventory grid, locked previews, earned unlocks, skill capes, a virtual gold shop, and food and potions are implemented.

Added default, hidden and custom achievements. Achievements retain the first unlock and can grant a once-only reward. Monthly and yearly goals can become boss battles. Linked quests and study sessions deal preparation damage. Victory requires both sufficient preparation and completion of the real-world goal. Corrections can reverse victory currency while earned cosmetics stay in inventory.

## Verification

The combined Phases 1–4 source passed 16 unit tests and 2 UI tests in [simulator run 5](https://github.com/solohoe/SoloQuest/actions/runs/46053889006). Phase 5 adds unit tests for purchase deduplication, reward reversal after spending, equipment unlocks, skill capes and boss victory conditions. [Phase 5 simulator run 6](https://github.com/solohoe/SoloQuest/actions/runs/46057995346) compiled the app, passed 20 unit tests and 2 UI tests, and uploaded the simulator artifact. Physical iPhone verification remains pending.

## Storage and deployment

Schema 5 adds gameplay state. Old profiles initialize that state when read and migrate on their next successful write. Gold availability stays at or above zero if a rewarded activity is reversed after spending. Future rewards cover the difference before further purchases. The shop uses virtual gold only.

Phase 6 includes the full real-quest widgets and expanded lock-screen integration. Physical-device testing, backup and restore, and approved signing and TestFlight deployment remain later work.
