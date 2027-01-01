# Warzone test checklist

The simulator imitates chests, turtles and Create machines. It is not the server. CSN 1.0 is released only when the **core** tests below have passed on Warzone.

**How to use it**
- Go from top to bottom. Each test says what to do and what must happen. Use cheap items first.
- Before a test marked **count**, write down how many of each item there are in storage and machines together. Afterwards nothing may be missing.
- Report the number of the test, what you saw, and the **More, Network** screen. Or run `csn-diag` on a computer on the cable and send `csn-report.txt` (it lists your blocks and contents; `pastebin put` makes it public).
- Passed in an earlier version on Warzone (v0.1.0): finding chests, storing, sending, crafting through several levels with a turtle. Repeat 1 to 4 and 10 anyway: that code has changed.

## A. Starting (core)
| # | Do | Must happen | OK? |
|---|---|---|---|
| 1 | `csn-update`, `reboot`, on the controller first, then each turtle and terminal | The bottom line shows no version problem; storage, machines and accounts are as before | |
| 2 | More, Setup, **First steps** | Storage, deposit, output, turtle and recipes are ticked, with the right chests | |
| 3 | Log in. Count the seconds | Under 10 seconds. *The time cannot be simulated* | |

## B. Items (core)
| # | Do | Must happen | OK? |
|---|---|---|---|
| 4 | Put 5 different stacks in the deposit chest | Gone within about 3 seconds, amounts on **Items** are right | |
| 5 | Right-click an item. Then tap another, choose 10, **Send** | A stack, then exactly 10, in the output chest | |
| 6 | Take a stack out of a storage chest by hand, and put another kind in | Both seen within 10 seconds (up to 20 with more than 64 chests) | |
| 7 | One each of: chest, barrel, item vault, drawer. Store and send from each | Amounts right, also a drawer with more than one stack | |
| 8 | Store an enchanted tool, a renamed item, a damaged tool | Each is its own line and comes back unchanged | |
| 9 | **Full storage**, count: fill everything, then deposit more | A warning. The rest stays in the deposit chest. Nothing is lost when you make room | |

## C. Crafting with a turtle (core)
| # | Do | Must happen | OK? |
|---|---|---|---|
| 10 | **Nested**: 1 chest from logs only | Planks, then the chest | |
| 11 | **Alternatives**: 5 chests with 24 oak and 20 birch planks | Uses both kinds, makes 5 | |
| 12 | Order something you lack materials for | The list names each missing material and why, for example which machine is not there | |
| 13 | **Returned containers**, count: 1 cake with milk buckets | 3 empty buckets in the storage, nothing on the floor | |
| 14 | 200 sticks with one turtle, then with two or more | The second is clearly faster; each turtle is empty afterwards | |
| 15 | Andesite alloy, shaft, cogwheel, each once | The server's own (KubeJS) recipe is used; the preview shows the real ingredients | |

## D. Create machines (core, as far as you have them)
Set each up with Machines, **Find machines**. Make 3 of something, count.

| # | Machine | Suggested | OK? |
|---|---|---|---|
| 16 | Deployer over a depot | **Andesite casing**, then **brass casing** | |
| 17 | The same, with **sand paper** in storage | **Electron tube** from rose quartz. CSN gives the deployer the sand paper and takes it back | |
| 18 | The same bench | **1 Precision Mechanism**. Jobs shows the step. Failed attempts are repeated | |
| 19 | Press over a depot | Iron sheet | |
| 20 | Mixer over a basin | Andesite alloy, if Warzone has that recipe | |
| 21 | **Heated basin**, burners fed by a deployer | Brass ingot. No fuel is burnt before or after | |
| 22 | Press over a basin | Any compacting recipe | |
| 23 | Millstone; crushing wheels over a depot | Gravel; crushed raw iron, with by-products stored | |
| 24 | Furnace | Iron ingot. Charcoal is supplied | |
| 25 | Saw, spout (bench stations) | Any cutting and filling recipe | |
| 26 | **Mechanical crafters** | Crushing wheel, or any recipe larger than 3x3 | |
| 27 | Electrolyzer, distillation tower | 500 mB desalted oil, then naphtha | |

## E. Fluids (core if you use them)
| # | Do | Must happen | OK? |
|---|---|---|---|
| 28 | Fill a tank on the cable by hand | The amount is right within 10 seconds | |
| 29 | Set a tank to `deposit`, pour water in | It moves to the storage tanks | |
| 30 | Set a tank to `output`, send 1000 mB | Exactly 1000 mB arrives | |
| 31 | Order a fluid with no free tank | CSN refuses or waits with a reason, nothing overflows | |

## F. Interruptions (core; count every time)
| # | Do, while a job runs | Must happen | OK? |
|---|---|---|---|
| 32 | Hold Ctrl+R on the controller | The job goes on by itself and the amount is right | |
| 33 | The same on a turtle in the middle of crafting | The same | |
| 34 | Ctrl+R on the controller in the middle of test 18 | It goes on at the same step with the same item | |
| 35 | Stop a machine's shaft for a minute, then start it | The job says what it waits for, then goes on | |
| 36 | Take reserved items out of a chest by hand | The job waits or plans again, and says so | |
| 37 | Break the cable to a vault, mend it after a minute | Shown as offline, **not** as empty; counts again afterwards | |
| 38 | **Chunk unloading**: go far away for 5 minutes | Afterwards the job goes on; nothing lost | |
| 39 | **Server restart** during a job | The same. *After a server crash chests can be older than the computer's files; report what you see* | |
| 40 | STOP, then put something in the deposit chest | Nothing moves until RESUME ALL | |

## G. Everyday use
| # | Do | Must happen | OK? |
|---|---|---|---|
| 41 | Search `@create`, sort by name, scroll to the end | No noticeable delay | |
| 42 | **Keep** 64 of something you can craft | It is made when it falls below | |
| 43 | Pocket computer: order with **Fetch** from far away | The items wait in the output chest | |
| 44 | Let it run for an evening | Note whether the server or the screen ever lags | |

## Questions only the server can answer
| Question | How | Answer |
|---|---|---|
| How much fluid does an Explosive Arsenal vat recipe use? The server does not send it; JEI shows 1000 mB for all 32 | Fill a vat with a known amount, run one recipe, read what is left | |
| Does a deployer wear out Create's sand paper after 8 uses, and the diamond grit kind later? | Test 17, look at the sand paper that comes back | |
| Do any server recipes give something else than the export says? | A job then pauses with "made ... instead". Report both names | |

## Pending: Player-bound wireless terminal (security-critical)
Run only after the candidate is signed, in a private test claim with cheap items.

| Test | Must happen |
|---|---|
| Pair a pocket, then try to log in before binding | No storage, login or notifications |
| Bind with actual player, card, ID and private AP cable | Correct owner can log in; different CSN account cannot |
| Try wrong ID/card/UUID, disabled health or inventory components | Denied; no fallback |
| Drop pocket, die normally, give pocket to teammate, or log off | Server locks; copied files, replayed messages, password, respawn and recovery do not unlock; remove/re-enroll |
| Brief death with keepInventory; base unload then recover pocket | Record any missed death; do not claim guaranteed event detection |
| Disconnect AP cable; join it to storage; expose controller modem | Denied and auto-locked (restore the cable before re-enrolling) |
| Bind a buffer with the marker; remove marker; request one cobblestone | Exactly one enters an empty main slot, charge is recorded |
| Fill backpack; use protected items, exceed quota, hit STOP | No unsafe delivery; remaining items stay in private buffer or storage |
| Use a pocket without delivery buffer; ask to deposit personal items | Normal CSN remains available, no personal-item extraction |
| Remove the lost device while it is off; reboot it elsewhere | Old enrollment is worthless |
