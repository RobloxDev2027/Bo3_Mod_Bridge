-- Mutator-style local profile verification (no external sign-in or real stats).
if not CoD or not LUI or not LUI.createMenu or not CoD.ZRBridgeTest then return end
local B=CoD.ZRBridgeTest
local active={}
LUI.createMenu.ZRBTProfileMenu=function(c)
    if type(c)~="number" or c<0 or c>3 or c%1~=0 then error("Invalid Bridge Test controller") end
    if active[c] then return active[c] end
    local menu=CoD.Menu.NewForUIEditor("ZRBTProfileMenu");menu.id="ZRBTProfileMenu";menu.menuName=menu.id;menu:setOwner(c)
    menu:setLeftRight(true,true,0,0);menu:setTopBottom(true,true,0,0)
    active[c]=menu
    local original=menu.close
    menu.close=function(self,...)
        if self.btClosed or self.btClosing then return end
        self.btClosing=true;local ok,result=pcall(original,self,...);self.btClosing=false
        if not ok then error(result) end
        if result==false then return false end
        self.btClosed=true;if active[c]==self then active[c]=nil end
        if self.buttonModel and type(Engine.UnsubscribeAndFreeModel)=="function" then pcall(Engine.UnsubscribeAndFreeModel,self.buttonModel) end
        return result
    end
    local panel=LUI.UIElement.new();menu:addElement(panel);panel:setLeftRight(false,false,-420,420);panel:setTopBottom(false,false,-200,200)
    local bg=LUI.UIImage.new();panel:addElement(bg);bg:setLeftRight(true,true,0,0);bg:setTopBottom(true,true,0,0);bg:setRGB(.035,.045,.06);bg:setAlpha(.97)
    local font=RegisterFont("fonts/default.ttf")
    local function text(parent,value,left,right,top,bottom)
        local t=LUI.UIText.new();parent:addElement(t);t:setLeftRight(true,false,left,right);t:setTopBottom(true,false,top,bottom);t:setFont(font);t:setText(value);return t
    end
    text(panel,"ZR BRIDGE TEST | STEAM PROFILE",24,816,18,53):setRGB(1,.65,.25)
    text(panel,"Disposable XP test - no real career or Steam stats changed",24,816,58,86)
    local status=text(panel,"ACCOUNT: NOT CHECKED",24,816,101,132)
    local xp=text(panel,"SAVED TEST XP: --",24,816,142,173)
    local info=text(panel,"SAVE: "..(B.saveRoot() or "UNAVAILABLE").." | +100 after load",24,816,184,216);info:setRGB(.73,.8,.88)
    local function check()
        if menu.btClosed or menu.btClosing or active[c]~=menu then return false end
        local ok,id,why=pcall(B.connectProfile,c)
        if not ok or not id then status:setText("ACCOUNT: "..(ok and (why or "UNAVAILABLE") or "CHECK FAILED"));status:setRGB(1,.55,.3);xp:setText("SAVED TEST XP: --");return false end
        status:setText("ACCOUNT: CONNECTED / VERIFIED (ID MASKED)");status:setRGB(.35,1,.55)
        local record,state=B.xpLoad(id)
        if not record then xp:setText("SAVED TEST XP: "..state);xp:setRGB(1,.45,.35);return false end
        xp:setText("SAVED TEST XP: "..record.xp.."    |    REVISION: "..record.rev);xp:setRGB(.35,1,.55);return true
    end
    local function close()
        if menu.btClosed then return true end
        if type(GoBack)=="function" then local ok,value=pcall(GoBack,menu,c);if ok and value~=false then return true end end
        local ok,value=pcall(menu.close,menu);return ok and value~=false
    end
    if type(Engine.GetModelForController)=="function" and type(Engine.CreateModel)=="function" then
        local ok,model=pcall(function()return Engine.CreateModel(Engine.GetModelForController(c),"ZRBTProfileMenu.buttonPrompts")end);if ok then menu.buttonModel=model;menu.anyChildUsesUpdateState=true end
    end
    local function button(id,label,left,right,fn)
        local b=LUI.UIButton.new(menu,c);b.id=id;b.m_focusable=true;panel:addElement(b);b:setLeftRight(true,false,left,right);b:setTopBottom(true,false,248,302)
        if type(b.setHandleMouse)=="function" then b:setHandleMouse(true)end
        if type(b.setButton)~="function" then b.setButton=function(self,v)self.m_button=v end end
        local tile=LUI.UIImage.new();b:addElement(tile);tile:setLeftRight(true,true,0,0);tile:setTopBottom(true,true,0,0);tile:setRGB(.13,.19,.24);tile:setAlpha(.95)
        local labelEl=text(b,label,12,right-left-12,7,47)
        local firing=false
        local function invoke(_,event)
            if firing or menu.btClosed or menu.btClosing or active[c]~=menu or (type(event)=="table" and event.controller~=nil and event.controller~=c) then return false end
            firing=true;local ok,res=pcall(fn);firing=false;return ok and res~=false
        end
        b:registerEventHandler("button_action",invoke)
        b:registerEventHandler("gain_focus",function()tile:setRGB(.30,.23,.12);labelEl:setRGB(1,1,1);return true end)
        b:registerEventHandler("lose_focus",function()tile:setRGB(.13,.19,.24);return true end)
        if type(menu.AddButtonCallbackFunction)=="function" and Enum and Enum.LUIButton and Enum.LUIButton.LUI_KEY_XBA_PSCROSS then
            local key=Enum.LUIButton.LUI_KEY_XBA_PSCROSS
            menu:AddButtonCallbackFunction(b,c,key,"ENTER",function(_,_,controller)if controller~=nil and controller~=c then return false end;return invoke()end,function(_,m)if CoD.Menu and type(CoD.Menu.SetButtonLabel)=="function" then pcall(CoD.Menu.SetButtonLabel,m,key,"MENU_SELECT")end;return true end,false)
        end
        return b
    end
    local connect=button("ZRBTConnect","CONNECT TO STEAM ACCOUNT",24,558,check)
    local back=button("ZRBTBack","BACK",578,816,close)
    connect.navigation={right=back};back.navigation={left=connect}
    menu:registerEventHandler("menu_cancel",close);menu:registerEventHandler("button_prompt_back",close)
    if type(menu.AddButtonCallbackFunction)=="function" and Enum and Enum.LUIButton and Enum.LUIButton.LUI_KEY_XBB_PSCIRCLE then menu:AddButtonCallbackFunction(menu,c,Enum.LUIButton.LUI_KEY_XBB_PSCIRCLE,nil,close,nil,false) end
    if type(menu.setForceMouseEventDispatch)=="function" then menu:setForceMouseEventDispatch(true) end
    if type(connect.processEvent)=="function" then pcall(connect.processEvent,connect,{name="gain_focus",controller=c}) end
    text(panel,"No Steam password is requested. Uses your signed-in game controller.",24,816,326,358):setRGB(.72,.8,.89)
    pcall(check)
    return menu
end
return LUI.createMenu.ZRBTProfileMenu
