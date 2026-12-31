# Security audit of CSN v0.5.2-alpha

Done by reading every program before v0.6.0 was written. **Attacker** means another player on the server. Three positions are considered: *radio* (any computer with an Ender Modem, anywhere), *cable* (a computer joined to the CSN cable), *screen* (somebody standing at a CSN computer or monitor).

Severity: **Critical** = items or control lost at once. **High** = control of a part, or a lasting stop. **Medium** = needs a further condition. **Low** = nuisance or information.

| # | Finding in v0.5.2 | Severity | Where | From | What v0.6.0 does |
|---|---|---|---|---|---|
| 1 | Every screen on the cable had full rights without any login: controller, monitors, terminal computers. | Critical | `ui.lua`, `terminals.lua` | screen | Accounts and roles. Every screen starts locked. |
| 2 | Terminal messages were not authenticated. A computer on the cable could draw a terminal for itself and send clicks. | Critical | `net.lua`, `terminals.lua` | cable | Each terminal has its own key; messages are encrypted, authenticated and accepted once. |
| 3 | Workers were believed by name. `hello` could register a "turtle" or a "machine" with any chests as input and output; CSN would deliver ingredients there. | Critical | `net.lua`, `csn-controller.lua` | cable | Workers must be enrolled by an administrator. A key is bound to one block name. |
| 4 | Answers could be forged: "crafted", "inventory is empty". Items could be reported as made or lost. | High | `net.lua`, `jobs.lua` | cable | Answers only count inside the worker's own authenticated connection. |
| 5 | `config` messages changed the settings of machine computers; `run` and `stop` switched machines. | High | `csn-machine.lua` | cable | Accepted only from the controller it was enrolled with. |
| 6 | A machine computer could change what its machine is (inputs, outputs) and the controller used it at once. | High | `csn-controller.lua` | cable, screen | Changed settings wait for approval by an administrator. |
| 7 | One forged "another controller" message stopped crafting until the next restart. | High | `csn-controller.lua` | cable | It is only a warning, and it fades. Nothing hostile can stop CSN for good. |
| 8 | Permissions were checked by the button, not by the action behind it. | High | `ui.lua` | radio, screen | One gate in the controller (`guard.lua`) checks and logs every action. Screens have no other way to act. |
| 9 | A pocket computer without a PIN was enough to use CSN. | High | `radio.lua` | stolen device | A device is no longer a person: log in on it, with automatic locking. |
| 10 | No limits: one `use` device could take everything. | High | everywhere | stolen device, member | Allowances, reserves, protected resources, approvals. |
| 11 | Updates ran whatever GitHub delivered, unchecked, and replaced files one by one. | High | `install.lua`, `csn-update.lua` | supply chain | Signed release list, checked with a key already on the computer; switched in one recoverable step; way back. |
| 12 | Recipes came unchecked from the `main` branch. A changed recipe could waste resources. | Medium | `recipes.lua` | supply chain | The signed release pins the recipe pack by SHA-256. Other packs still work and are marked as unsigned. |
| 13 | Holding Ctrl+T at the controller gave a shell, and with it every chest. | High | start-up program | screen | Ctrl+T is ignored on enrolled computers on the cable. See the limits below. |
| 14 | Device keys were in the same file as ordinary settings, so a shared settings file gave them away. | Medium | `config` | shared files | Keys and accounts have files of their own; exports never contain them. |
| 15 | Randomness for keys depended on few sources right after a start. | Medium | `crypt.lua` | radio | Timing noise is collected, and a seed is kept between starts. |
| 16 | An unfinished pairing stayed listed and there was no record of who paired what. | Low | `radio.lua` | - | One pending enrollment, 10 minutes, logged. |
| 17 | No record of who took what, or of refused attempts. | Medium | everywhere | - | Audit log with a hash chain. |
| 18 | The number of messages was limited per device, not in total, and not on the cable. | Medium | `radio.lua`, `net.lua` | radio, cable | Limits per device, per channel and in total. |
| 19 | Malformed worker messages (missing or wrong fields) could raise errors inside the job engine. | Medium | `jobs.lua`, `csn-controller.lua` | cable | Every field is checked before use. |

**Checked and found sound in v0.5.2:** pocket messages could not be read, changed, forged or replayed; the pairing code has 100 bits; the message counter cannot be reused; SHA-256, HMAC and ChaCha20 match their published examples; no secrets are in the repository or in the installer; no network message can make a computer run code.

**Cannot be fixed by any software:** a computer joined to the storage cable can move items by itself without asking CSN, and whoever can use the shell or the files of a CSN computer owns it. [SECURITY.md](SECURITY.md) describes how to build so that this does not happen.
