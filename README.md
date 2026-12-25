# BO3 Mod Bridge

**ZR Bridge Test v0.11 — experimental developer toolkit**

A diagnostic bridge for Call of Duty: Black Ops III Zombies mods, testing communication between server GSC, client CSC and the Lua/LUI interface, exact Steam account identity and local XP persistence.

## Architecture

```text
GSC (server) -> LUI menu data / notifications -> Lua (client UI)
CSC (client) -> controller models -> Lua
Lua -> menu responses -> GSC
Lua -> local text files (experimental)
```

## Repository

The canonical source files match the tested standalone mod layout:

| File | Purpose |
| --- | --- |
| [scripts/zm/bridge_test/server.gsc](scripts/zm/bridge_test/server.gsc) | Server startup, event packets, Steam identity and XP transactions |
| [scripts/zm/bridge_test/client.csc](scripts/zm/bridge_test/client.csc) | Client startup, CSC/Lua model echo and LUI loader |
| [ui/bridge_test/probe.lua](ui/bridge_test/probe.lua) | Lua menu factories, packet receiver, exact identity and two-slot local saves |
| [ui/bridge_test/profile_menu.lua](ui/bridge_test/profile_menu.lua) | Mutators-style Steam profile and saved XP screen |
| [ui/t6/lobby/lobbymenubuttons.lua](ui/t6/lobby/lobbymenubuttons.lua) | Optional lobby button wrapper |
| [zone_source/core_mod.zone](zone_source/core_mod.zone) | Core Lua asset registration |
| [zone_source/zm_mod.zone](zone_source/zm_mod.zone) | Zombies GSC/CSC script registration |

The root `server.gsc` and `ZRBridgeTest.lua` copies are retained for existing users; use the canonical paths above when building a mod.

## Getting started

1. Create a fresh Zombies mod in your installed Black Ops III Mod Tools.
2. Copy the bridge-specific source and register both server GSC and client CSC.
3. Apply the loader hooks and optional lobby menu changes in the [integration guide](docs/INTEGRATION.md).
4. Configure the Workshop ID and ensure its save directory exists.
5. Compile/link core_mod and zm_mod, restart BO3, load the test mod, and start a disposable solo match.

The repository deliberately excludes stock BO3 source and bytecode, compiled fastfiles, and personal save files. The integration guide shows the exact changes to apply to your own installed loader and lobby files. Both core and Zombies zone recipes must be merged with your project.

## Usage examples

### GSC to Lua notification

The server uses precached event names and numeric arguments. For example, inside a player context:

```gsc
self LUINotifyEvent(&"zrbt_four_event",4,self.zrbt_challenge,2097151,16777215,4321);
```

Use the existing challenge and registered event handlers; this is a fragment of the test, not a standalone script.

### Lua identity and save root

After loading the bridge:

```lua
local Bridge = CoD.ZRBridgeTest
local Controller = 0
local ID, Reason = Bridge.connectProfile(Controller)
local Root = Bridge.saveRoot()

if ID then
    local Record, Status = Bridge.xpLoad(ID)
    if Record then
        print("XP: " .. tostring(Record.xp))
    else
        print(tostring(Status))
    end
else
    print(tostring(Reason))
end
```

Keep account identifiers as strings; converting a 64-bit Steam identifier into a Lua double can lose precision.

### Packet receiver

```lua
local Receiver = CoD.ZRBridgeTest.receiver()
local Payload, Channel = Receiver.push(Header, Words)
```

Header and Words must come from the matching GSC packet encoder. Keep one receiver per stream. Incomplete or invalid packets return no payload. The current protocol uses printable ASCII, a five-digit checksum and a maximum wire length of 245 characters (240 payload characters). The checksum detects accidental corruption; it is not cryptographic authentication.

### Local XP persistence

The test awards 100 XP after a 10-second interval and verifies the saved revision through a GSC acknowledgement.

| Session | Loaded XP | Expected saved XP |
| --- | ---: | ---: |
| First | 0 | 100 |
| Second | 100 | 200 |
| Third | 200 | 300 |

Version 0.11 currently uses a fixed workshop ID. Change the following constant in the Lua source to your own published workshop item ID:

```lua
local WORKSHOP_ID = "3862890447"
local SAVE_ROOT = "players/311210/" .. WORKSHOP_ID .. "/"
```

311210 is the BO3 Steam application ID, not the player's Steam ID. Create the target directory manually if it does not exist. The script attempts to create text files, not directories.

```text
players/311210/<workshop-id>/
  zrbt_probe_c0.txt
  zrbt_identity_<hex-id>_test.txt
  zrbt_xp_<hex-id>_a.txt
  zrbt_xp_<hex-id>_b.txt
```

The alternating XP slots use owner checks, revisions, operation tokens, checksums and readback verification. These are local test records, not Steam Cloud saves or official game progression. Do not use them as authoritative multiplayer progression.

## Diagnostics

| Result | Meaning |
| --- | --- |
| FACTORY | LUI menu factory executed |
| CSC ECHO | GSC to CSC to Lua test |
| SAFE 250ms / FAST 100ms | Packet delivery tests |
| ID MATCH | Exact account identity comparison |
| LOCAL IO | Local file probe |
| XP LOAD / XP SAVE | Persistence transaction |
| XP GSC ACK | Server acknowledgement |

If file creation fails, check the target directory, Lua IO availability and engine filesystem restrictions. Inspect the Lua log for open errors. Changing the file extension does not bypass filesystem restrictions.

## Status and limitations

Experimental v0.11 snapshot. The standalone native test demonstrated bridge communication, identity checks and a successful 100 XP save. Repeated restart, multi-account and multiplayer persistence require separate verification. No automatic directory creation, Steam Cloud integration or migration from earlier DAT files is provided. Use disposable test data only.
