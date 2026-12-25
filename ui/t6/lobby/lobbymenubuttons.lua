-- Standalone test: preserve original lobby definitions and add one mutator entry.
local ok,err=pcall(require,"ui.t6.lobby.lobbymenubuttons_og")
if not ok then error(err) end
if not CoD or not CoD.LobbyButtons then return end
CoD.LobbyButtons.ZRBT_MUTATORS=nil
local probe=pcall(require,"ui.bridge_test.probe")
local profile=pcall(require,"ui.bridge_test.profile_menu")
if not probe or not profile or not LUI or not LUI.createMenu or type(LUI.createMenu.ZRBTProfileMenu)~="function" then return end
local opening={}
CoD.LobbyButtons.ZRBT_MUTATORS={
    stringRef="BRIDGE TEST / MUTATORS",
    customId="btnZRBTMutators",
    starterPack=CoD.LobbyButtons.STARTERPACK_UPGRADE,
    action=function(menu,element,controller)
        if not menu or type(controller)~="number" or controller<0 or controller>3 or controller%1~=0 or opening[controller] then return false end
        local opener=OpenOverlay
        if type(opener)~="function" then opener=OpenPopup end
        if type(opener)~="function" then return false end
        opening[controller]=true
        local success,result=pcall(opener,menu,"ZRBTProfileMenu",controller)
        opening[controller]=nil
        return success and result~=false
    end
}
