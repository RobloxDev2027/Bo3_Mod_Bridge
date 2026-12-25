if not CoD or not LUI or not LUI.createMenu or not Engine then
    if Engine and type(Engine.SetDvar)=="function" then pcall(Engine.SetDvar,"zrbt_lua_stage","WAIT_GLOBALS02") end
    return
end
if CoD.ZRBridgeTest and CoD.ZRBridgeTest.version==11 and LUI.createMenu.ZRBTBridgeProbe==CoD.ZRBridgeTest.serverFactory then return end
local B={version=11}
CoD.ZRBridgeTest=B
local function stage(s) if type(Engine.SetDvar)=="function" then pcall(Engine.SetDvar,"zrbt_lua_stage",s) end end
stage("LOADED02")
local hexdigits="0123456789abcdef"
local function integer(n,limit) return type(n)=="number" and n==n and n>=0 and n<=limit and n%1==0 end
local function controllerOK(c) return integer(c,3) end
local function number(v) if type(v)=="number" or type(v)=="string" then return tonumber(v) end end
local function challenge(v) local n=number(v);if integer(n,999999) and n>=100000 then return n end end
local function log(message) if type(print)=="function" then pcall(print,"[BT] "..message) end end

-- Use small digits, never a floating-point SteamID64.
function B.normalizeID(v)
    if type(v)~="string" or #v>24 then return nil end
    local hex=v:match("^[xX]64_([%da-fA-F]+)$") or v:match("^0[xX]([%da-fA-F]+)$")
    if not hex and #v==16 and v:match("^[%da-fA-F]+$") then hex=v end
    if hex then
        if #hex~=16 or hex:match("^0+$") then return nil end
        return hex:lower()
    end
    if #v<17 or #v>20 or not v:match("^[1-9]%d+$") then return nil end
    local d={};for i=1,16 do d[i]=0 end
    for i=1,#v do
        local carry=v:byte(i)-48
        for j=1,16 do local x=d[j]*10+carry;d[j]=x%16;carry=math.floor(x/16) end
        if carry~=0 then return nil end
    end
    local out={};for i=16,1,-1 do out[#out+1]=hexdigits:sub(d[i]+1,d[i]+1) end
    return table.concat(out)
end
-- Exact native XUID conversion functions observed in the user's v0.6
-- engine inventory. Accept textual 64-bit data only, not floating-point values.
function B.nativeToText(obj)
    if type(obj)~="userdata" then return nil,"NOT USERDATA" end
    local found,source
    for _,name in ipairs({"UInt64ToString","Int64AsString"}) do
        if type(Engine[name])=="function" then
            local ok,raw=pcall(Engine[name],obj)
            local id=ok and B.normalizeID(raw)
            if id then
                if found and found~=id then return nil,"CONFLICT native converters" end
                found=id;source=source or name
            end
        end
    end
    return found,source and "USERDATA "..source or "NO EXACT CONVERTER"
end

local function apiIdentity(name,c)
    if type(Engine[name])~="function" then return nil,"MISSING" end
    local ok,v=pcall(Engine[name],c)
    if not ok then return nil,"ERROR" end
    if v==nil or v=="" or v=="0" or v==0 then return nil,"EMPTY" end
    if type(v)~="string" then
        if type(v)=="userdata" then
            local converted,source=B.nativeToText(v)
            if converted or source:find("CONFLICT",1,true) then return converted,source end
            local got,asText=pcall(tostring,v)
            if got and B.normalizeID(asText) then return B.normalizeID(asText),"USERDATA exact-shaped text" end
            for _,name in ipairs({"ToString","toString"}) do
                local okMethod,method=pcall(function()return v[name]end)
                if okMethod and type(method)=="function" then
                    local converted,raw=pcall(method,v);local exact=converted and B.normalizeID(raw)
                    if exact then return exact,"USERDATA "..name end
                end
            end
            return nil,"USERDATA no exact text"
        end
        return nil,type(v):upper().." (NOT SAFE)"
    end
    local normalized=B.normalizeID(v)
    if not normalized then return nil,"UNRECOGNIZED STRING len="..#v end
    return normalized,"STRING len="..#v
end
function B.identityInfo(c)
    local a,at=apiIdentity("GetXUIDStringForController",c)
    local b,bt=apiIdentity("GetXUID64",c)
    if (at and at:find("CONFLICT",1,true)) or (bt and bt:find("CONFLICT",1,true)) or (a and b and a~=b) then return nil,at,bt,"CONFLICT" end
    return a or b,at,bt,a and "PRIMARY" or b and "SECONDARY" or "UNAVAILABLE"
end

-- No full account IDs, userdata addresses or values in diagnostic output.
function B.steamShape(id)
    if not id then return "NO ID" end
    if #id==16 and id:sub(1,8)=="01100001" and id:sub(9)~="00000000" then return "STEAM INDIVIDUAL" end
    return "OTHER 64-BIT ID"
end
-- Lossless format conversion of 16 hex digits into decimal digits.
function B.hexToDecimal(id)
    if type(id)~="string" or #id~=16 or not id:match("^[0-9a-f]+$") then return nil end
    local digits={0}
    for i=1,16 do
        local carry=hexdigits:find(id:sub(i,i),1,true)-1
        for j=1,#digits do local x=digits[j]*16+carry;digits[j]=x%10;carry=math.floor(x/10) end
        while carry>0 do digits[#digits+1]=carry%10;carry=math.floor(carry/10) end
    end
    local out={};for i=#digits,1,-1 do out[#out+1]=tostring(digits[i]) end;return table.concat(out)
end
local function mappedController(v)
    if v==nil or v==false then return -1 end
    if type(v)=="string" and v:match("^%-?%d+$") then v=tonumber(v) end
    if type(v)=="number" and v==v and v%1==0 and v>=-1 and v<=3 then return v end
end
function B.inverseMap(c,id)
    if not controllerOK(c) or B.steamShape(id)~="STEAM INDIVIDUAL" then return false,"INVALID ID" end
    if type(Engine.GetControllerForXuid)~="function" then return false,"API MISSING" end
    local idx=hexdigits:find(id:sub(16),1,true)-1
    -- Distinct adjacent-shaped IDs exposed only to the native read-only lookup.
    -- If an unknown ID silently maps to controller zero, reject the apparent pass.
    local near1=id:sub(1,15)..hexdigits:sub((idx+1)%16+1,(idx+1)%16+1)
    local near2=id:sub(1,15)..hexdigits:sub((idx+2)%16+1,(idx+2)%16+1)
    if near1:sub(9)=="00000000" then near1=id:sub(1,15)..hexdigits:sub((idx+3)%16+1,(idx+3)%16+1) end
    if near2:sub(9)=="00000000" then near2=id:sub(1,15)..hexdigits:sub((idx+3)%16+1,(idx+3)%16+1) end
    local formats={}
    -- Native text-to-object functions shown on the v0.6 panel. Treat errors,
    -- numeric results and converters that collapse adjacent IDs as failures.
    local function typed(name,style)
        return function(x)
            local arg=style=="DEC" and B.hexToDecimal(x) or x
            local got,obj=pcall(Engine[name],arg)
            if not got or type(obj)~="userdata" then return nil end
            local roundtrip,detail=B.nativeToText(obj)
            if detail and detail:find("CONFLICT",1,true) then return nil end
            if roundtrip and roundtrip~=x then return nil end
            return obj
        end
    end
    if type(Engine.StringToXUIDDecimal)=="function" then formats[#formats+1]={"StringToXUIDDecimal",typed("StringToXUIDDecimal","DEC")} end
    if type(Engine.StringToUInt64)=="function" then
        formats[#formats+1]={"StringToUInt64 DEC",typed("StringToUInt64","DEC")}
        formats[#formats+1]={"StringToUInt64 HEX",typed("StringToUInt64","HEX")}
    end
    formats[#formats+1]={"HEX",function(x)return x end};formats[#formats+1]={"DECIMAL",B.hexToDecimal};formats[#formats+1]={"X64",function(x)return "x64_"..x end};formats[#formats+1]={"0X",function(x)return "0x"..x end};formats[#formats+1]={"UPPERHEX",function(x)return x:upper() end}
    local failedControl,hadResult=false,false
    local function lookup(convert,x)
        local arg=convert(x);if arg==nil then return false,nil end
        local ok,v=pcall(Engine.GetControllerForXuid,arg);return ok,ok and mappedController(v) or nil
    end
    for _,format in ipairs(formats) do
        local convert=format[2]
        local ok,actual=lookup(convert,id)
        if ok and actual~=nil then hadResult=true end
        if ok and actual==c then
            local ok1,a=lookup(convert,near1)
            local ok2,b=lookup(convert,near2)
            if ok1 and ok2 and a~=nil and b~=nil and a~=c and b~=c then return true,"PASS "..format[1].." + 2 controls" end
            failedControl=true
        end
    end
    return false,failedControl and "CONTROL FAILED" or hadResult and "NO LOCAL MAPPING" or "API REJECTED TEXT"
end
function B.objectMap(c)
    if type(Engine.GetXUID64)~="function" or type(Engine.GetControllerForXuid)~="function" then return "API MISSING" end
    local got,obj=pcall(Engine.GetXUID64,c);if not got or type(obj)~="userdata" then return "NO USERDATA" end
    local ok,n=pcall(Engine.GetControllerForXuid,obj)
    if ok and mappedController(n)==c then return "PASS local object maps" end
    return "OBJECT NOT MAPPED"
end

function B.identityInventory(c)
    local names,meta,seen={}, {}, {}
    local apiSeen={}
    local function collectAPI(t,prefix)
        if type(t)~="table" then return end
        for k,v in pairs(t) do
            if type(k)=="string" and type(v)=="function" then
                local lower=k:lower();local name=prefix..k
                if (lower:find("xuid",1,true) or lower:find("steam",1,true) or lower:find("account",1,true) or lower:find("int64",1,true) or lower:find("id64",1,true)) and not apiSeen[name] then apiSeen[name]=true;names[#names+1]=name end
            end
        end
    end
    pcall(function()collectAPI(Engine,"") end)
    pcall(function()collectAPI(CoD,"CoD.") end)
    pcall(function()
        if type(getmetatable)=="function" then local mt=getmetatable(Engine);if type(mt)=="table" then collectAPI(mt.__index,"") end end
    end)
    pcall(function()
        for _,name in ipairs({"GetXUIDStringForController","GetXUID64"}) do
            if type(Engine[name])=="function" and not apiSeen[name] then apiSeen[name]=true;names[#names+1]=name end
        end
    end)
    pcall(function()
        if type(Engine.GetXUID64)~="function" or type(getmetatable)~="function" then return end
        local obj=Engine.GetXUID64(c)
        if type(obj)~="userdata" then return end
        local mt=getmetatable(obj)
        local function collect(t)
            if type(t)~="table" then return end
            for k in pairs(t) do
                if type(k)=="string" and #k<=64 and k:match("^[%w_]+$") and not seen[k] then seen[k]=true;meta[#meta+1]=k end
            end
        end
        collect(mt)
        if type(mt)=="table" then collect(mt.__index) end
    end)
    table.sort(names,function(a,b)
        local function score(s)local v=s:lower();if (v:find("xuid",1,true) or v:find("int64",1,true) or v:find("id64",1,true)) and (v:find("string",1,true) or v:find("convert",1,true)) then return 0 elseif v:find("getxuid",1,true) or v:find("controllerforxuid",1,true) or v:find("steamid",1,true) then return 1 elseif v:find("xuid",1,true) then return 2 else return 3 end end
        local ax,bx=score(a),score(b);if ax~=bx then return ax<bx end;return a<b
    end)
    table.sort(meta)
    return table.concat(names,", "),table.concat(meta,", "),names,meta
end

function B.receiver()
    local lastHeader,packet
    return {push=function(h,words)
        if not integer(h,16777215) or h==lastHeader then return end
        local seq=h%256;local channel=math.floor(h/256)%16;local block=math.floor(h/4096)%16;local total=math.floor(h/65536)
        if channel>1 or total<5 or total>245 or block>=math.ceil(total/16) then return end
        local chars={}
        for i=1,8 do
            local v=words[i]
            if not integer(v,4194303) or math.floor(v/16384)~=seq then return end
            chars[i]=string.char(math.floor(v/128)%128,v%128)
        end
        local bytes=table.concat(chars);local used=math.min(16,total-block*16)
        if bytes:sub(used+1)~=string.rep(string.char(0),16-used) then return end
        local gen=(seq-block)%256;lastHeader=h
        if block==0 then packet={gen=gen,channel=channel,total=total,parts={},received=0} end
        local p=packet
        if not p or p.gen~=gen or p.channel~=channel or p.total~=total then return end
        if not p.parts[block+1] then p.received=p.received+1 end
        p.parts[block+1]=bytes:sub(1,used)
        if p.received~=math.ceil(total/16) then return end
        packet=nil
        local wire=table.concat(p.parts)
        if #wire~=total or not wire:sub(1,5):match("^%d%d%d%d%d$") then return end
        local data=wire:sub(6);local hash=1
        for i=1,#data do local ch=data:byte(i);if ch<32 or ch>126 then return end;hash=(hash*33+ch)%65521 end
        if tonumber(wire:sub(1,5))~=hash then return end
        return data,channel
    end}
end

-- Event lanes are atomic per notification: challenge, small header, two words.
-- Do not acknowledge incomplete, padded, corrupted or stale packets.
function B.eventReceiver()
    local p,done
    return {push=function(d)
        if type(d)~="table" then return end
        local n,h,a,b=challenge(d[1]),number(d[2]),number(d[3]),number(d[4])
        if not n or not integer(h,15743) or not integer(a,2097151) or not integer(b,2097151) or n==done then return end
        local block,total=h%64,math.floor(h/64)
        if total<5 or total>245 or block>=math.ceil(total/6) then return end
        local function unpack(w)return string.char(math.floor(w/16384)%128,math.floor(w/128)%128,w%128)end
        local bytes=unpack(a)..unpack(b);local used=math.min(6,total-block*6)
        if bytes:sub(used+1)~=string.rep(string.char(0),6-used) then return end
        if block==0 and (not p or p.n~=n or p.total~=total) then p={n=n,total=total,parts={},count=0} end
        if not p or p.n~=n or p.total~=total then return end
        local part=bytes:sub(1,used)
        if p.parts[block+1] and p.parts[block+1]~=part then p=nil;return end
        if not p.parts[block+1] then p.parts[block+1]=part;p.count=p.count+1 end
        if p.count~=math.ceil(total/6) then return end
        local wire=table.concat(p.parts);p=nil
        if #wire~=total or not wire:sub(1,5):match("^%d%d%d%d%d$") then return end
        local data=wire:sub(6);local hash=1
        for i=1,#data do local ch=data:byte(i);if ch<32 or ch>126 then return end;hash=(hash*33+ch)%65521 end
        if tonumber(wire:sub(1,5))~=hash then return end
        done=n;return data,n
    end}
end

local function probeFile(path,token)
    local ok,IO=pcall(require,"io")
    if not ok or type(IO)~="table" or type(IO.open)~="function" then return "IO_UNAVAILABLE" end
    local function read()
        local f,err,code=IO.open(path,"r")
        if not f then return nil,err,code end
        local data=f:read(64);f:close();return data or ""
    end
    local success,result=pcall(function()
        local existing,err,code=read()
        if existing~=nil then return existing==token and "PASS_EXISTING" or "FOREIGN_FILE_PROTECTED" end
        local msg=type(err)=="string" and err:lower() or ""
        if code~=2 and not msg:find("no such file",1,true) and not msg:find("not found",1,true) then return "READ_UNAVAILABLE" end
        -- Append to the known-absent test file; never truncate an existing file.
        local f,err,code=IO.open(path,"a");if not f then log("Probe open failed: "..tostring(err).." (code "..tostring(code)..")");return "WRITE_UNAVAILABLE code="..tostring(code) end
        local w=f:write(token);local closed=f:close();if not w or not closed then return "WRITE_FAILED" end
        local actual=read();return actual==token and "PASS_WRITE_READ" or "READBACK_FAILED"
    end)
    return success and result or "IO_ERROR"
end

local WORKSHOP_ID = "3862890447"
local SAVE_ROOT = "players/311210/" .. WORKSHOP_ID .. "/"

function B.saveRoot()
    return SAVE_ROOT
end

function B.ioProbe(c)
    if not controllerOK(c) then return "INVALID_CONTROLLER" end
    local root,why=B.saveRoot();if not root then return why end
    return probeFile(root.."zrbt_probe_c"..c..".txt","ZRBT_TEST_ONLY:"..c..":v1")
end
-- Disposable per-ID marker only. Server-provided ID is NOT local account proof.
function B.profileProbe(id)
    if type(id)~="string" or not id:match("^[0-9a-f]+$") or B.steamShape(id)~="STEAM INDIVIDUAL" then return "NOT_STEAM_INDIVIDUAL" end
    local root,why=B.saveRoot();if not root then return why end
    return probeFile(root.."zrbt_identity_"..id.."_test.txt","ZRBT_PROFILE_TEST_ONLY:v1")
end

-- Standalone XP experiment, modeled on ZMod's owner-bound alternating slots
-- and verified write/readback. Never open production ZR or Steam save paths.
local connected={}
function B.verifyProfile(c,id)
    if not controllerOK(c) or B.steamShape(id)~="STEAM INDIVIDUAL" then return false,"INVALID ID" end
    local actual,_,_,status=B.identityInfo(c)
    if status=="CONFLICT" then return false,"IDENTITY CONFLICT" end
    if actual then if actual==id then connected[c]=id;return true,"EXACT LOCAL ID" end;return false,"ACCOUNT MISMATCH" end
    local ok,why=B.inverseMap(c,id);if ok then connected[c]=id end;return ok,why
end
function B.connectProfile(c)
    if not controllerOK(c) then return nil,"INVALID CONTROLLER" end
    local id,_,_,status=B.identityInfo(c)
    if status=="CONFLICT" then return nil,"IDENTITY CONFLICT" end
    if id and B.steamShape(id)=="STEAM INDIVIDUAL" then
        local ok,why=B.verifyProfile(c,id);if ok then return id,why end;return nil,why
    end
    local hint=connected[c]
    if hint then local ok,why=B.verifyProfile(c,hint);if ok then return hint,why end end
    return nil,"LOCAL ID UNAVAILABLE - START TEST MATCH"
end
local function xpPath(root,id,slot)return root.."zrbt_xp_"..id.."_"..slot..".txt" end
local function xpHash(data)local h=1;for i=1,#data do h=(h*33+data:byte(i))%65521 end;return tostring(h)end
local function xpId(id)return type(id)=="string" and id:match("^[0-9a-f]+$") and B.steamShape(id)=="STEAM INDIVIDUAL" end
local function xpIO()local ok,ioLib=pcall(require,"io");if ok and type(ioLib)=="table" and type(ioLib.open)=="function" then return ioLib end end
local function xpRead(ioLib,root,id,slot)
    local ok,f,err,code=pcall(ioLib.open,xpPath(root,id,slot),"r")
    if not ok then return nil,"READ_FAILED" end
    if not f then
        local msg=type(err)=="string" and err:lower() or ""
        if code==2 or msg:find("no such file",1,true) or msg:find("file not found",1,true) then return nil,"missing" end
        return nil,"READ_FAILED"
    end
    local read,text,readErr=pcall(function()return f:read(192)end)
    if not read and type(f.seek)=="function" then
        local found,size=pcall(function()return f:seek("end")end)
        if found and type(size)=="number" and size<=191 then
            local reset,pos=pcall(function()return f:seek("set",0)end)
            if reset and pos~=nil then read,text,readErr=pcall(function()return f:read("*a")end)end
        end
    end
    pcall(function()f:close()end)
    if not read or readErr or type(text)~="string" or #text>=192 then return nil,"CORRUPT_OR_UNREADABLE" end
    local owner,rev,xp,op,sum=text:match("^BTXP1|([0-9a-f]+)|(%d+)|(%d+)|(%d+)|(%d+)$")
    if owner~=id or not rev then return nil,"OWNER_OR_FORMAT" end
    local r,x,o=tonumber(rev),tonumber(xp),tonumber(op)
    if not integer(r,10000) or r<1 or not integer(x,1000000) or x~=r*100 or not challenge(o) or rev~=tostring(r) or xp~=tostring(x) or op~=tostring(o) then return nil,"CORRUPT" end
    local body="BTXP1|"..owner.."|"..rev.."|"..xp.."|"..op
    if sum~=xpHash(body) then return nil,"CORRUPT" end
    return {xp=x,rev=r,op=o,slot=slot,root=root},"ok"
end
local function xpLoadAt(ioLib,root,id)
    local a,sa=xpRead(ioLib,root,id,"a");local b,sb=xpRead(ioLib,root,id,"b")
    if (not a and sa~="missing") or (not b and sb~="missing") then return nil,"PROTECTED_CORRUPT_OR_UNREADABLE" end
    if not a and not b then return {xp=0,rev=0,op=0,root=root},"new" end
    if a and b then
        if a.rev==b.rev and (a.xp~=b.xp or a.op~=b.op) then return nil,"CONFLICT" end
        if math.abs(a.rev-b.rev)>1 then return nil,"REVISION_GAP" end
    end
    return a and (not b or a.rev>=b.rev) and a or b,"ok"
end
local function xpLoadForRoot(ioLib,root,id)
    return xpLoadAt(ioLib,root,id)
end

function B.xpLoad(id)
    if not xpId(id) then return nil,"INVALID_ID" end
    local root,why=B.saveRoot();if not root then return nil,why end
    local ioLib=xpIO();if not ioLib then return nil,"IO_UNAVAILABLE" end
    return xpLoadForRoot(ioLib,root,id)
end
local function xpWrite(ioLib,root,id,slot,rev,xp,op)
    local body="BTXP1|"..id.."|"..rev.."|"..xp.."|"..op;local wire=body.."|"..xpHash(body)
    local opened,f,err,code=pcall(ioLib.open,xpPath(root,id,slot),"w");if not opened or not f then log("XP open failed: "..tostring(err).." (code "..tostring(code)..")");return nil,"WRITE_FAILED_CHECK_SAVE_DIR" end
    local wrote,result,werr=pcall(function()return f:write(wire)end)
    local flushed,fres,ferr=true,true,nil
    if type(f.flush)=="function" then flushed,fres,ferr=pcall(function()return f:flush()end)end
    local closed,cres,cerr=pcall(function()return f:close()end)
    if not wrote or result==false or werr or not flushed or fres==false or ferr or not closed or cres==false or cerr then return nil,"WRITE_FAILED" end
    local readback=xpRead(ioLib,root,id,slot)
    if not readback or readback.rev~=rev or readback.xp~=xp or readback.op~=op then return nil,"READBACK_FAILED" end
    return readback,"ok"
end
function B.xpCommit(c,id,op,xp,expected)
    if not xpId(id) or not challenge(op) or not integer(expected,9999) or not integer(xp,1000000) or xp~=(expected+1)*100 then return nil,"INVALID_TRANSACTION" end
    if not B.verifyProfile(c,id) then return nil,"ACCOUNT_UNVERIFIED" end
    local root,rootError=B.saveRoot();if not root then return nil,rootError end
    local ioLib=xpIO();if not ioLib then return nil,"IO_UNAVAILABLE" end
    local old,why=xpLoadForRoot(ioLib,root,id);if not old then return nil,why end
    local replay=old.rev==expected+1 and old.xp==xp and old.op==op
    if not replay and old.rev~=expected then return nil,"STALE_REVISION" end
    if B.saveRoot()~=root or not B.verifyProfile(c,id) then return nil,"ACCOUNT_OR_ROOT_CHANGED" end
    if replay then return old,"REPLAY" end
    if B.saveRoot()~=root or not B.verifyProfile(c,id) then return nil,"ACCOUNT_OR_ROOT_CHANGED" end
    local slot=old.slot=="a" and "b" or "a";local rev=expected+1
    local written,detail=xpWrite(ioLib,root,id,slot,rev,xp,op);if not written then return nil,detail end
    local latest=xpLoadAt(ioLib,root,id)
    if not latest or latest.rev~=rev or latest.xp~=xp or latest.op~=op or B.saveRoot()~=root or not B.verifyProfile(c,id) then return nil,"SAVE_UNCONFIRMED" end
    return latest,"SAVED"
end

local sessions={}
local rows={"FACTORY","CSC LOAD","GSC NUMBER","FIXED STRING","CSC ECHO","CLIENTFIELD","NOTIFY EVENT","EVENT FOUR","SAFE 250ms","SAFE PACKET ACK","FAST 100ms","FAST PACKET ACK","EVENT ACK","RETURN ACK","GSC ID","ID PRIMARY","ID SECONDARY","INVERSE MAP","OBJECT MAP","ID MATCH","LOCAL IO","DUMMY ID SAVE"}
local function makeMenu(c,name)
    stage("FACTORY_ENTER02")
    if not controllerOK(c) then error("BT invalid controller") end
    local menu=CoD.Menu.NewForUIEditor(name);menu.id=name;menu.menuName=name;menu:setOwner(c)
    menu:setLeftRight(true,true,0,0);menu:setTopBottom(true,true,0,0)
    local root=Engine.GetModelForController(c)
    local s=sessions[c]
    if not s or s.root~=root then s={root=root,results={},receiver=B.receiver(),eventRx=B.eventReceiver(),events=0,fastEvents=0,packetAcks=0,fastAcks=0,safeSeen={},fastSeen={},safeAcked={},fastAcked={},receiptRetries={},fastRx=B.eventReceiver(),sent={},io=nil,profileTests={},mapTests={},packetSeen={},packetCounts={0,0}};sessions[c]=s end
    local isServer=name=="ZRBTBridgeProbe"
    if isServer or not s.primary or s.primary.btClosed then
        if s.primary and s.primary~=menu then pcall(function()s.primary:setAlpha(0)end) end
        s.primary=menu;s.receiver=B.receiver();s.eventRx=B.eventReceiver();s.fastRx=B.eventReceiver();s.sent={}
    else pcall(function()menu:setAlpha(0)end) end
    local models={}
    local function get(key)
        if not models[key] then models[key]=Engine.GetModel(root,"ZRBT."..key) or Engine.CreateModel(root,"ZRBT."..key) end
        return models[key]
    end
    local function value(key) local m=get(key);if m then return Engine.GetModelValue(m) end end
    local textRows={}
    local bg=LUI.UIImage.new();menu:addElement(bg);bg:setLeftRight(true,false,35,545);bg:setTopBottom(true,false,85,684);bg:setRGB(.025,.035,.045);bg:setAlpha(.88)
    local function label(txt,y)
        local t=LUI.UIText.new();menu:addElement(t);t:setFont(RegisterFont("fonts/default.ttf"));t:setLeftRight(true,false,52,535);t:setTopBottom(true,false,y,y+23);t:setText(txt);return t
    end
    label("BO3 BRIDGE TEST 0.11  |  CONTROLLER "..c,92):setRGB(1,.65,.25)
    for i,key in ipairs(rows) do textRows[key]=label(key..": WAIT",119+(i-1)*22) end
    label("Legacy model/DVAR retired | no ZMod saves modified",650):setRGB(.7,.8,.9)
    local function result(key,msg)
        s.results[key]=msg
        local t=textRows[key];if t and t.btText~=msg then t.btText=msg;t:setText(key..": "..msg);if msg:match("^PASS") then t:setRGB(.35,1,.55) elseif msg:find("FAILED") or msg:find("MISMATCH") or msg:find("UNAVAILABLE") then t:setRGB(1,.45,.35) else t:setRGB(.87,.88,.91) end end
    end
    local function send(wire,force)
        if s.sent[wire] and not force then return end
        local ok,res=pcall(Engine.SendMenuResponse,menu,name,wire)
        if ok and res~=false then s.sent[wire]=true;return true end
    end
    local function report(kind,n)
        if n then send("BT|"..kind.."|"..n) end
    end
    local function active() return s.primary==menu and not menu.btClosed end
    local function tryXP()
        if not active() or not isServer or not s.xpToken or not s.profileID then return end
        local id=s.profileID;local verified,why=B.verifyProfile(c,id)
        if not verified then result("XP LOAD","WAIT account verification");result("XP SAVE",why);return end
        local session=s.xpSession
        if session and (session.id~=id or session.token~=s.xpToken) then result("XP SAVE","ACCOUNT OR SESSION CHANGED");return end
        if not session then
            if not s.io or not s.io:match("^PASS") then result("XP LOAD","WAIT writable save directory");result("XP SAVE","WRITE_UNAVAILABLE");return end
            local rec,status=B.xpLoad(id)
            if not rec then result("XP LOAD",status);return end
            session={id=id,token=s.xpToken,xp=rec.xp,rev=rec.rev,tries=0,root=B.saveRoot()};s.xpSession=session
            result("XP LOAD",(status=="new" and "NEW " or status=="legacy" and "LEGACY LOAD " or "PASS RELOAD ")..rec.xp.." XP")
            result("XP SAVE","WAIT GSC load acknowledgement")
        end
        if not session.loaded and session.tries<6 then
            session.tries=session.tries+1
            send("BTXP|LOAD|"..session.token.."|"..session.xp.."|"..session.rev,true)
        end
    end
    local function xpEvent(d)
        local token=challenge(d[1]);local phase,xp,rev=number(d[2]),number(d[3]),number(d[4])
        if not token or not integer(phase,3) or not integer(xp,1000000) or not integer(rev,10000) then return end
        if phase==0 then
            if s.xpToken and s.xpToken~=token then result("XP SAVE","SESSION CHANGED");return end
            s.xpToken=token;tryXP();return
        end
        local session=s.xpSession
        if not isServer or not session or session.token~=token or B.saveRoot()~=session.root or not B.verifyProfile(c,session.id) then return end
        if phase==2 and xp==session.xp and rev==session.rev then
            session.loaded=true;result("XP LOAD","PASS GSC loaded "..xp);if not session.saved then result("XP SAVE","+100 in 10 seconds") end
        elseif phase==1 and xp==session.xp+100 and rev==session.rev then
            session.loaded=true
            local saved,status=B.xpCommit(c,session.id,token,xp,rev)
            if not saved then result("XP SAVE",status or "SAVE_FAILED");return end
            session.saved=true;result("XP SAVE","PASS disk "..saved.xp.." XP")
            send("BTXP|ACK|"..token.."|"..saved.xp.."|"..saved.rev,true)
        elseif phase==3 and session.saved and xp==session.xp+100 and rev==session.rev+1 then
            result("XP GSC ACK","PASS verified "..xp.." XP")
        end
    end
    local function receive()
        if not active() then return end
        local h=number(value("header"));if not h then return end
        local w,valid,tagged={},0,0;for i=0,7 do local v=number(value("tx"..i));w[i+1]=v;if integer(v,4194303) then valid=valid+1;if math.floor(v/16384)==h%256 then tagged=tagged+1 end end end
        -- model lanes remain tested by FAST/SLOW; rows now focus on ID ownership
        local p,ch=s.receiver.push(h,w);if not p then return end
        local n,id=p:match("^BT1|(%d+)|([%w_:%-]+)|0123456789ABCDEF$")
        n=challenge(n)
        if not n or challenge(value("challenge"))~=n then return end
        local which=ch==0 and "FAST" or "SLOW"
        local key=which..":"..n
        if not s.packetSeen[key] then s.packetSeen[key]=true;s.packetCounts[ch+1]=s.packetCounts[ch+1]+1 end
        report(which,n)
        local expected=B.normalizeID(id);local actual,at,bt,status=B.identityInfo(c)
        result("ID PRIMARY",at);result("ID SECONDARY",bt)
        if expected and actual then
            if expected==actual then result("ID MATCH","PASS exact 64-bit");report("ID_MATCH",n)
            else result("ID MATCH","MISMATCH");report("ID_MISMATCH",n) end
        else result("ID MATCH","UNAVAILABLE ("..status..")");report("ID_UNAVAILABLE",n) end
    end
    local function event(model)
        if not active() or type(CoD.GetScriptNotifyData)~="function" then return end
        local ok,kind=pcall(Engine.GetModelValue,model);if not ok then return end
        local known={zrbt_probe_event=true,zrbt_four_event=true,zrbt_packet_event=true,zrbt_fast_packet_event=true,zrbt_packet_ack=true,zrbt_fast_ack=true,zrbt_return_event=true,zrbt_xp_event=true}
        if not known[kind] then
            if type(IsParamModelEqualToString)~="function" then return end
            for k in pairs(known) do local matched,yes=pcall(IsParamModelEqualToString,model,k);if matched and yes then kind=k;break end end
        end
        if not known[kind] then return end
        local got,d=pcall(CoD.GetScriptNotifyData,model)
        if not got or type(d)~="table" then return end
        if kind=="zrbt_xp_event" then xpEvent(d);return end
        local n=challenge(d[1]);if not n then return end
        if kind=="zrbt_probe_event" and number(d[2])==4321 then
            s.eventChallenge=n;result("NOTIFY EVENT","PASS challenge");report("EVENT",n)
        elseif kind=="zrbt_four_event" and number(d[2])==2097151 and number(d[3])==16777215 and number(d[4])==4321 then
            s.eventChallenge=n;result("EVENT FOUR","PASS exact 4 args");report("EVENT_FOUR",n)
        elseif kind=="zrbt_return_event" and number(d[2])==9876 and s.eventChallenge==n then
            result("EVENT ACK","PASS GSC roundtrip");report("EVENT_ACK",n)
        elseif kind=="zrbt_packet_ack" and number(d[2])==9877 and s.eventChallenge==n and s.safeSeen[n] then
            if not s.safeAcked[n] then s.safeAcked[n]=true;s.packetAcks=s.packetAcks+1 end
            result("SAFE PACKET ACK","PASS "..s.packetAcks.."/6");report("PACKET_ACK",n)
        elseif kind=="zrbt_fast_ack" and number(d[2])==9878 and s.eventChallenge==n and s.fastSeen[n] then
            if not s.fastAcked[n] then s.fastAcked[n]=true;s.fastAcks=s.fastAcks+1 end
            result("FAST PACKET ACK","PASS "..s.fastAcks.."/6");report("FAST_PACKET_ACK",n)
        elseif (kind=="zrbt_packet_event" or kind=="zrbt_fast_packet_event") and s.eventChallenge==n then
            local fast=kind=="zrbt_fast_packet_event"
            local packet,actualN=(fast and s.fastRx or s.eventRx).push(d)
            if not packet then return end
            local serial,id,alt=packet:match("^BT3|(%d+)|([%w_:%-]+)|([%w_:%-]+)|0123456789ABCDEF$")
            if challenge(serial)~=actualN then return end
            if fast then
                if not s.fastSeen[n] then s.fastSeen[n]=true;s.fastEvents=s.fastEvents+1 end
                result("FAST 100ms","PASS checksum "..s.fastEvents.."/6");report("FAST_PACKET",n);return
            end
            if not s.safeSeen[n] then s.safeSeen[n]=true;s.events=s.events+1 end
            result("SAFE 250ms","PASS checksum "..s.events.."/6");report("EVENT_PACKET",n)
            local first,second=B.normalizeID(id),B.normalizeID(alt);local expected=first or second
            if first and second and first~=second then expected=nil;result("GSC ID","FORMATS DIFFER")
            elseif expected then result("GSC ID",B.steamShape(expected).." (masked)")
            else result("GSC ID","UNAVAILABLE / unsupported") end
            if expected then
                s.profileID=expected
                result("OBJECT MAP",B.objectMap(c))
                if not s.profileTests[expected] then s.profileTests[expected]=B.profileProbe(expected) end
                result("DUMMY ID SAVE",s.profileTests[expected])
                if not s.mapTests[expected] or not s.mapTests[expected].ok then local ok,status=B.inverseMap(c,expected);s.mapTests[expected]={ok=ok,status=status} end
                result("INVERSE MAP",s.mapTests[expected].status)
            end
            local actual,at,bt,status=B.identityInfo(c);result("ID PRIMARY",at);result("ID SECONDARY",bt)
            if expected and actual and expected==actual then result("ID MATCH","PASS exact 64-bit");report("ID_MATCH",n)
            elseif expected and actual then result("ID MATCH","MISMATCH");report("ID_MISMATCH",n)
            elseif status=="CONFLICT" then result("ID MATCH","CONFLICT native identity");report("ID_UNAVAILABLE",n)
            elseif expected and s.mapTests[expected] and s.mapTests[expected].ok then result("ID MATCH","PASS native controller lookup");report("ID_MATCH",n)
            else result("ID MATCH","UNAVAILABLE local or GSC");report("ID_UNAVAILABLE",n) end
            if s.xpToken and not s.xpSession then tryXP() end
        end
    end
    local function poll()
        if not active() then return end
        result("FACTORY",isServer and "PASS GSC menu" or "PASS CSC menu")
        if number(value("cscReady"))==1 then result("CSC LOAD","PASS controller root") end
        local cf=number(value("cfCount"));if cf and cf>0 then result("CLIENTFIELD","PASS callback count "..cf);send("BT|CF_SIGNAL") else result("CLIENTFIELD",number(value("cfEnabled"))==1 and "WAIT callback" or "OPTIONAL variant") end
        local n=challenge(value("challenge"))
        if n then
            if number(value("number"))==16777215 then result("GSC NUMBER","PASS 24-bit exact");report("NUM",n) end
            if value("fixed")=="ZRBT_STATIC" then result("FIXED STRING","PASS precached");report("FIXED",n) end
            if number(value("cscReady"))==1 and challenge(value("cscEcho"))==n then result("CSC ECHO","PASS GSC > CSC > Lua");report("CSC",n) end
            if challenge(value("ack"))==n then result("RETURN ACK","PASS full roundtrip");report("ACK",n) end
            if s.io and s.io:match("^PASS") then report("IO",n) end
        end
        if type(Engine.GetDvarString)=="function" then
            local ok,v=pcall(Engine.GetDvarString,"zrbt_listen_probe");local dn=ok and challenge(v)
            if dn then report("DVAR",dn) end
        end
        receive()
    end
    local function retryReceipts()
        if not active() then return end
        local n=s.eventChallenge;if not n then return end
        local function retry(kind,seen,acked,confirm)
            if not seen[n] then return end
            local key=kind..":"..n
            local limit=acked[n] and 1 or 3
            if acked[n] then key=confirm..":"..n end
            local attempts=s.receiptRetries[key] or 0
            if attempts>=limit then return end
            s.receiptRetries[key]=attempts+1
            send("BT|"..(acked[n] and confirm or kind).."|"..n,true)
        end
        retry("EVENT_PACKET",s.safeSeen,s.safeAcked,"PACKET_ACK")
        retry("FAST_PACKET",s.fastSeen,s.fastAcked,"FAST_PACKET_ACK")
    end
    local function protect(fn) return function(...)local ok,err=pcall(fn,...);if not ok and not menu.btError then menu.btError=true;log("probe callback failed (details withheld)") end end end
    local origClose=menu.close;menu.close=function(self,...)self.btClosed=true;return origClose(self,...)end
    if active() then
        for key,msg in pairs(s.results) do result(key,msg) end
        local _,at,bt=B.identityInfo(c);result("ID PRIMARY",at);result("ID SECONDARY",bt)
        if not s.io then s.io=B.ioProbe(c) end;result("LOCAL IO",s.io)
    end
    if active() then
        result("OBJECT MAP",B.objectMap(c))
        local api,meta,apiNames,metaNames=B.identityInventory(c)
        log("Identity API names: "..(api~="" and api or "not enumerable"))
        log("XUID metatable names: "..(meta~="" and meta or "not exposed"))
        local invBg=LUI.UIImage.new();menu:addElement(invBg);invBg:setLeftRight(true,false,560,1015);invBg:setTopBottom(true,false,85,604);invBg:setRGB(.025,.035,.045);invBg:setAlpha(.88)
        local function rightLabel(txt,y,heading)
            local t=LUI.UIText.new();menu:addElement(t);t:setFont(RegisterFont("fonts/default.ttf"));t:setLeftRight(true,false,575,1003);t:setTopBottom(true,false,y,y+22);t:setText(txt);if heading then t:setRGB(1,.65,.25) else t:setRGB(.85,.9,.95) end;return t
        end
        rightLabel("STEAM XP SAVE TEST",95,true)
        for i,key in ipairs({"XP LOAD","XP SAVE","XP GSC ACK"}) do
            local t=rightLabel(key..": WAIT",119+(i-1)*25,false);textRows[key]=t
            if s.results[key] then result(key,s.results[key]) end
        end
        rightLabel("SAVE: "..(B.saveRoot() or "UNAVAILABLE"),195,false)
        rightLabel("LOCAL ID API NAMES (no values)",219,true)
        if #apiNames==0 then rightLabel("Engine table not enumerable",242,false) end
        for i=1,math.min(9,#apiNames) do rightLabel(apiNames[i],242+22*(i-1),false) end
        if #apiNames>9 then rightLabel("More names in console",450,false) end
        rightLabel("XUID USERDATA METATABLE",478,true)
        if #metaNames==0 then rightLabel("No accessible metatable names",501,false) end
        for i=1,math.min(5,#metaNames) do rightLabel(metaNames[i],501+22*(i-1),false) end
        if #metaNames>5 then rightLabel("More names in console",588,false) end
    end
    -- Each factory's hello is independent of model transport. Never treat
    -- SendMenuResponse's local return as proof of server receipt.
    send(isServer and "BT|HELLO" or "BT|HELLO_CSC");log(name.." factory controller "..c)
    for _,key in ipairs({"challenge","number","fixed","cscReady","cscEcho","cfEnabled","cfCount","ack"}) do
        local m=get(key);if m then menu:subscribeToModel(m,protect(poll)) end
    end
    for _,key in ipairs({"header","tx0","tx1","tx2","tx3","tx4","tx5","tx6","tx7"}) do
        local m=get(key);if m then menu:subscribeToModel(m,protect(receive)) end
    end
    if type(menu.subscribeToGlobalModel)=="function" then
        pcall(function()menu:subscribeToGlobalModel(c,"PerController","scriptNotify",protect(event))end)
    else local m=Engine.GetModel(root,"scriptNotify");if m then menu:subscribeToModel(m,protect(event)) end end
    if LUI.UITimer and type(LUI.UITimer.new)=="function" and type(menu.registerEventHandler)=="function" then
        local ticks=0
        local timer=LUI.UITimer.new(500,"zrbt_tick",false,menu);menu:addElement(timer)
        menu:registerEventHandler("zrbt_tick",protect(function()
            if menu.btClosed then return end
            ticks=ticks+1
            if ticks<=24 and ticks%2==0 then send(isServer and "BT|HELLO" or "BT|HELLO_CSC",true) end
            if ticks<=180 then poll();retryReceipts() end
            if ticks==180 then pcall(function()timer:close()end) end
        end))
    end
    poll();stage("FACTORY_OK02");return menu
end
LUI.createMenu.ZRBTBridgeProbe=function(c)return makeMenu(c,"ZRBTBridgeProbe")end
LUI.createMenu.ZRBTClientProbe=function(c)return makeMenu(c,"ZRBTClientProbe")end
B.serverFactory=LUI.createMenu.ZRBTBridgeProbe
log("Lua module loaded")
