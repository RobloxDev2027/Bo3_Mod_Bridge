# BO3 Bridge Test integration

The repository contains the original bridge-specific source from the standalone v0.11 test; it does not redistribute BO3's stock loader scripts, stock lobby sources, original lobby bytecode, compiled fastfiles or player save records. Patch your own installed Mod Tools files or existing mod equivalents as described below.

## 1. Source layout

Copy `scripts/zm/bridge_test/`, `ui/bridge_test/`, and the supplied configuration files into a fresh Zombies mod project. Use your own project metadata; do not replace the production ZR mod with this diagnostic.

### Server loader

In your project's `scripts/zm/_load.gsc`, add this import:

```gsc
#using scripts\zm\bridge_test\server;
```

Inside the existing `main()`, after `system::wait_till( "all" );` add:

```gsc
zrbt_server::start_watch();
```

The tested build also includes the same import in `scripts/zm/gametypes/_clientids.gsc`. In its existing `init()` call `zrbt_server::start_watch();`, and at the end of its existing `on_player_connect()` call `self zrbt_server::connected();`. These are guarded against duplicate starts. Preserve stock functions and registrations.

### Client loader

In `scripts/zm/_load.csc`, add:

```csc
#using scripts\zm\bridge_test\client;
```

Inside its existing `main()`, after `system::wait_till( "all" );` add:

```csc
zrbt_client::fallback_start();
```

The client registers its normal local-client callback, loads `ui.bridge_test.probe`, and mirrors the controller challenge into `ZRBT.cscEcho`. Menu/event precaches belong in GSC, not CSC. Do not move the GSC `#precache("lui_menu",...)` directives to CSC.

## 2. Optional lobby profile UI

The bridge itself and in-game XP test do not require replacing the lobby menus. To enable the tested frontend:

- Use the original `lobbymenubuttons` module from your licensed game/mod setup under its alias `ui/t6/lobby/lobbymenubuttons_og.luac`. This stock bytecode is not included.
- Copy the supplied bridge-specific [lobby button wrapper](../ui/t6/lobby/lobbymenubuttons.lua) to `ui/t6/lobby/lobbymenubuttons.lua`. It loads the original alias before adding the Bridge Test entry.
- In your own `ui/t6/lobby/lobbymenus.lua`, append the following inside the existing `CoD.LobbyMenus.ZMButtonsOnline`, `ZMButtonsCustomGame` and `ZMButtonsLAN` definitions after the GobbleGum/Bubblegum button. Do not replace the rest of the menu definitions.

```lua
if CoD.LobbyButtons.ZRBT_MUTATORS then
    AddLargeButton(InstanceRef, ButtonList, CoD.LobbyButtons.ZRBT_MUTATORS)
end
```

The wrapper loads both `ui.bridge_test.probe` and `ui.bridge_test.profile_menu`. Select **BRIDGE TEST / MUTATORS** then **CONNECT TO STEAM ACCOUNT** to check the already authenticated controller's identity and local XP. It does not ask for a password or sign in to Steam externally.

## 3. Zone registration

Merge the provided [core_mod.zone](../zone_source/core_mod.zone) and [zm_mod.zone](../zone_source/zm_mod.zone) entries into your own zone recipes. Resolve the stock loader and menu dependencies using the patched local copies above.

For in-game-only testing without the frontend wrapper, omit the three `ui/t6/lobby/` rawfile entries from the core recipe; keep both `ui/bridge_test/` Lua rawfiles. Always include both bridge scriptparsetrees and the patched GSC/CSC loader entries in the Zombies recipe.

Compile and link core_mod and zm_mod using the BO3 Mod Tools and a compatible Lua-capable linker. Restart BO3, load the isolated test mod and start a disposable solo match.

## 4. Persistence

Configure the numeric workshop ID in `ui/bridge_test/probe.lua` to the actual published item for your project. v0.11 uses the fixed path `players/311210/<workshop-id>/`; the directory must exist and be writable by the in-game Lua runtime. SteamID is an exact text value, not a Lua number. Do not confuse the Workshop ID with Steam's application ID or a player account ID.

After verified identity, the GSC transaction requests loading existing test XP, waits ten seconds, requests exactly +100 XP, and accepts the Lua readback acknowledgement. Quit and rejoin to test persistence across sessions. The files are disposable local records, not official Steam statistics or trusted multiplayer progression.
