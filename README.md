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

| File | Purpose |
| --- | --- |
| [server.gsc](server.gsc) | Server test, packet transmission, acknowledgement and XP transaction |
| [ZRBridgeTest.lua](ZRBridgeTest.lua) | LUI factories, packet decoding, identity checks and local persistence |

A matching CSC script is required for the CSC-specific tests; it is not included in this snapshot.

## Getting started

1. Install Black Ops III and its Mod Tools.
2. Add the GSC source to your mod's scripts and register it in your existing script/zone configuration.
3. Include the Lua source in your mod's LUI assets and load it after CoD, LUI and Engine are available. The script registers the `ZRBTBridgeProbe` and `ZRBTClientProbe` menu factories.
4. Include the matching CSC integration if testing client models and echo.
5. Build and link your mod, then start a Zombies test match. Inspect the diagnostic overlay.

Exact asset paths and loader integration depend on your mod's existing build configuration.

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

Experimental v0.11 snapshot. Earlier in-game testing demonstrated bridge communication and identity checks, but local writes failed. Successful v0.11 persistence across restarts has not yet been verified. No automatic directory creation, Steam Cloud integration or migration from earlier DAT files is provided. Use disposable test data only.
