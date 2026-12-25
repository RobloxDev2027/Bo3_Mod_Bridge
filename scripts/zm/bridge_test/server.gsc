#using scripts\shared\system_shared;
#using scripts\shared\callbacks_shared;
#insert scripts\shared\shared.gsh;
#namespace zrbt_server;

#precache( "lui_menu", "ZRBTBridgeProbe" );
#precache( "lui_menu", "ZRBTClientProbe" );
#precache( "lui_menu_data", "ZRBT.challenge" );
#precache( "lui_menu_data", "ZRBT.number" );
#precache( "lui_menu_data", "ZRBT.fixed" );
#precache( "lui_menu_data", "ZRBT_STATIC" );
#precache( "lui_menu_data", "ZRBT.ack" );
#precache( "lui_menu_data", "ZRBT.header" );
#precache( "lui_menu_data", "ZRBT.tx0" );
#precache( "lui_menu_data", "ZRBT.tx1" );
#precache( "lui_menu_data", "ZRBT.tx2" );
#precache( "lui_menu_data", "ZRBT.tx3" );
#precache( "lui_menu_data", "ZRBT.tx4" );
#precache( "lui_menu_data", "ZRBT.tx5" );
#precache( "lui_menu_data", "ZRBT.tx6" );
#precache( "lui_menu_data", "ZRBT.tx7" );
#precache( "eventstring", "zrbt_probe_event" );
#precache( "eventstring", "zrbt_four_event" );
#precache( "eventstring", "zrbt_packet_event" );
#precache( "eventstring", "zrbt_fast_packet_event" );
#precache( "eventstring", "zrbt_packet_ack" );
#precache( "eventstring", "zrbt_fast_ack" );
#precache( "eventstring", "zrbt_return_event" );
#precache( "eventstring", "zrbt_tick" );
#precache( "eventstring", "zrbt_xp_event" );

REGISTER_SYSTEM( "zrbt_server", &__init__, undefined )

function __init__()
{
    callback::on_spawned(&on_spawn);
    callback::on_connect(&connected);
    SetDvar("zrbt_registered","02");
}

// Explicitly callable from the stock loader AND the stock clientids system.
// Registration and the fallback scanner are separate. Never start twice.
function start_watch()
{
    if (isdefined(level.zrbt_watch_started)) return;
    level.zrbt_watch_started = true;
    SetDvar("zrbt_server_stage","WATCH02");
    level thread scan_players();
}

function scan_players()
{
    level endon("end_game");
    for (i=0;i<480;i++)
    {
        foreach (player in GetPlayers())
        {
            if (isdefined(player) && isdefined(player.sessionstate) && player.sessionstate == "playing")
                player on_spawn();
        }
        wait(0.25);
    }
}

function connected()
{
    if (isdefined(self.zrbt_connect_seen)) return;
    self.zrbt_connect_seen = true;
    SetDvar("zrbt_connect","02");
    self thread wait_for_playing();
}

function wait_for_playing()
{
    self endon("disconnect");
    level endon("end_game");
    for (i=0;i<360;i++)
    {
        if (isdefined(self.zrbt_started)) return;
        if (isdefined(self.sessionstate) && self.sessionstate == "playing")
        {
            self on_spawn();
            return;
        }
        wait(0.25);
    }
}

function on_spawn()
{
    if (isdefined(self.zrbt_started)) return;
    self.zrbt_started = true;
    SetDvar("zrbt_server_stage","PLAYER02");
    self.zrbt_seen = [];
    self.zrbt_counts = [];
    self.zrbt_last_count = [];
    self.zrbt_seq = 0;
    self thread listen();
    self thread run();
}

function accepted(kind)
{
    if (isdefined(self.zrbt_challenge) && (!isdefined(self.zrbt_last_count[kind]) || self.zrbt_last_count[kind]!=self.zrbt_challenge))
    {
        self.zrbt_last_count[kind]=self.zrbt_challenge;
        if (!isdefined(self.zrbt_counts[kind])) self.zrbt_counts[kind]=0;
        self.zrbt_counts[kind]++;
    }
    if (!isdefined(self.zrbt_seen[kind]))
    {
        self.zrbt_seen[kind] = true;
        if (kind == "ID_MISMATCH" || kind == "ID_UNAVAILABLE") self IPrintLn("BT RESULT " + kind);
        else self IPrintLn("BT PASS " + kind);
    }
}

function listen()
{
    self endon("disconnect");
    level endon("end_game");
    for (;;)
    {
        self waittill("menuresponse", menu, response);
        if (!isdefined(menu) || !isdefined(response) || response.size > 50) continue;
        if (menu != "ZRBTBridgeProbe" && menu != "ZRBTClientProbe") continue;
        if (response.size>=5 && GetSubStr(response,0,5)=="BTXP|")
        {
            if (menu=="ZRBTBridgeProbe") self xp_response(response);
            continue;
        }
        if (response == "BT|HELLO" && menu == "ZRBTBridgeProbe") { self accepted("HELLO"); continue; }
        if (response == "BT|HELLO_CSC" && menu == "ZRBTClientProbe") { self accepted("HELLO_CSC"); continue; }
        if (response == "BT|CF_SIGNAL") { self accepted("CF_SIGNAL"); continue; }
        if (!isdefined(self.zrbt_challenge)) continue;
        f = StrTok(response,"|");
        if (f.size != 3 || f[0] != "BT" || f[2] != "" + self.zrbt_challenge || response != "BT|" + f[1] + "|" + self.zrbt_challenge) continue;
        kinds = array("NUM","FIXED","CSC","FAST","SLOW","EVENT","EVENT_FOUR","EVENT_PACKET","EVENT_ACK","PACKET_ACK","FAST_PACKET","FAST_PACKET_ACK","DVAR","ID_MATCH","ID_MISMATCH","ID_UNAVAILABLE","IO","ACK");
        foreach (kind in kinds)
        {
            if (f[1] != kind) continue;
            self accepted(kind);
            if (kind == "NUM") self SetControllerUIModelValue("ZRBT.ack",self.zrbt_challenge);
            if (kind == "EVENT_FOUR") self LUINotifyEvent(&"zrbt_return_event",2,self.zrbt_challenge,9876);
            if (kind == "EVENT_PACKET") self LUINotifyEvent(&"zrbt_packet_ack",2,self.zrbt_challenge,9877);
            if (kind == "FAST_PACKET") self LUINotifyEvent(&"zrbt_fast_ack",2,self.zrbt_challenge,9878);
            break;
        }
    }
}

// Dummy XP is not BO3 rank or ZMod career XP. One immutable operation per
// loaded match, with an independent challenge and exact revision ACK.
function xp_uint(text,maximum)
{
    if (!isdefined(text)||text.size<1||text.size>7) return false;
    digits="0123456789";
    for (i=0;i<text.size;i++)
    {
        c=GetSubStr(text,i,i+1);found=false;
        for (j=0;j<10;j++) if (c==GetSubStr(digits,j,j+1)) {found=true;break;}
        if (!found) return false;
    }
    n=int(text);return n>=0&&n<=maximum&&text==""+n;
}

function xp_response(response)
{
    if (!isdefined(self.zrbt_xp_token)) return;
    f=StrTok(response,"|");
    if (f.size!=5||f[0]!="BTXP"||f[2]!=""+self.zrbt_xp_token||!xp_uint(f[3],1000000)||!xp_uint(f[4],10000)) return;
    if (response!="BTXP|"+f[1]+"|"+f[2]+"|"+f[3]+"|"+f[4]) return;
    xp=int(f[3]);revision=int(f[4]);if (xp!=revision*100) return;
    if (f[1]=="LOAD")
    {
        if (revision>=10000) return;
        if (isdefined(self.zrbt_xp_loaded))
        {
            if (self.zrbt_xp_base!=xp||self.zrbt_xp_revision!=revision) return;
            if (IS_TRUE(self.zrbt_xp_acked)) self LUINotifyEvent(&"zrbt_xp_event",4,self.zrbt_xp_token,3,xp+100,revision+1);
            else self LUINotifyEvent(&"zrbt_xp_event",4,self.zrbt_xp_token,2,xp,revision);
            return;
        }
        self.zrbt_xp_loaded=true;self.zrbt_xp_base=xp;self.zrbt_xp_revision=revision;self.zrbt_xp_acked=false;
        self IPrintLnBold("BT XP loaded: "+xp+" | +100 in 10 seconds");
        self LUINotifyEvent(&"zrbt_xp_event",4,self.zrbt_xp_token,2,xp,revision);
        self thread xp_cycle(xp,revision);
    }
    else if (f[1]=="ACK"&&isdefined(self.zrbt_xp_loaded)&&IS_TRUE(self.zrbt_xp_requested)&&xp==self.zrbt_xp_base+100&&revision==self.zrbt_xp_revision+1)
    {
        if (!IS_TRUE(self.zrbt_xp_acked)) self IPrintLnBold("BT XP SAVE VERIFIED: "+xp);
        self.zrbt_xp_acked=true;
        self LUINotifyEvent(&"zrbt_xp_event",4,self.zrbt_xp_token,3,xp,revision);
    }
}

function xp_cycle(xp,revision)
{
    self endon("disconnect");level endon("end_game");
    wait(10);
    self.zrbt_xp_requested=true;
    self IPrintLn("BT XP +100: awaiting verified disk write");
    for(i=0;i<5&&!IS_TRUE(self.zrbt_xp_acked);i++)
    {
        self LUINotifyEvent(&"zrbt_xp_event",4,self.zrbt_xp_token,1,xp+100,revision);
        wait(1.5);
    }
    if (!IS_TRUE(self.zrbt_xp_acked)) self IPrintLn("BT XP SAVE NOT CONFIRMED - retry next match");
    else
    {
        self LUINotifyEvent(&"zrbt_xp_event",4,self.zrbt_xp_token,3,xp+100,revision+1);
        wait(0.25);
        self LUINotifyEvent(&"zrbt_xp_event",4,self.zrbt_xp_token,3,xp+100,revision+1);
    }
}

function codes()
{
    if (isdefined(level.zrbt_codes)) return level.zrbt_codes;
    result = [];
    digits="0123456789";upper="ABCDEFGHIJKLMNOPQRSTUVWXYZ";lower="abcdefghijklmnopqrstuvwxyz";
    for (i=0;i<10;i++) result[GetSubStr(digits,i,i+1)]=48+i;
    for (i=0;i<26;i++)
    {
        result[GetSubStr(upper,i,i+1)]=65+i;
        result[GetSubStr(lower,i,i+1)]=97+i;
    }
    result["|"]=124;result["_"]=95;result["-"]=45;result[":"]=58;
    level.zrbt_codes=result;
    return result;
}

function packet_word(seq,a,b) { return seq*16384+a*128+b; }
function packet_header(seq,channel,block,length) { return seq+channel*256+block*4096+length*65536; }

function send_packet(channel,wire,delay)
{
    alphabet=codes();hash=1;
    if (wire.size>240) return;
    for (i=0;i<wire.size;i++)
    {
        ch=GetSubStr(wire,i,i+1);
        if (!isdefined(alphabet[ch])) return;
        hash=(hash*33+alphabet[ch])%65521;
    }
    prefix=""+hash;
    while (prefix.size<5) prefix="0"+prefix;
    packet=prefix+wire;
    fields=array("ZRBT.tx0","ZRBT.tx1","ZRBT.tx2","ZRBT.tx3","ZRBT.tx4","ZRBT.tx5","ZRBT.tx6","ZRBT.tx7");
    for (block=0;block<int((packet.size+15)/16);block++)
    {
        seq=self.zrbt_seq;
        for (i=0;i<8;i++)
        {
            at=block*16+i*2;a=0;b=0;
            if (at<packet.size) a=alphabet[GetSubStr(packet,at,at+1)];
            if (at+1<packet.size) b=alphabet[GetSubStr(packet,at+1,at+2)];
            self SetControllerUIModelValue(fields[i],packet_word(seq,a,b));
        }
        self SetControllerUIModelValue("ZRBT.header",packet_header(seq,channel,block,packet.size));
        self.zrbt_seq=(seq+1)%256;
        wait(delay);
    }
}

// Atomic four-argument notifications carry six 7-bit ASCII characters.
// No dependence on the nine independent numeric model writes.
function event_word(packet,at,alphabet)
{
    a=0;b=0;c=0;
    if (at<packet.size) a=alphabet[GetSubStr(packet,at,at+1)];
    if (at+1<packet.size) b=alphabet[GetSubStr(packet,at+1,at+2)];
    if (at+2<packet.size) c=alphabet[GetSubStr(packet,at+2,at+3)];
    return a*16384+b*128+c;
}

function send_event_packet(wire,fast)
{
    alphabet=codes();hash=1;
    if (wire.size>240) return;
    for (i=0;i<wire.size;i++)
    {
        ch=GetSubStr(wire,i,i+1);
        if (!isdefined(alphabet[ch])) return;
        hash=(hash*33+alphabet[ch])%65521;
    }
    prefix=""+hash;
    while (prefix.size<5) prefix="0"+prefix;
    packet=prefix+wire;
    for (block=0;block<int((packet.size+5)/6);block++)
    {
        at=block*6;header=block+packet.size*64;
        if (fast)
        {
            self LUINotifyEvent(&"zrbt_fast_packet_event",4,self.zrbt_challenge,header,event_word(packet,at,alphabet),event_word(packet,at+3,alphabet));
            wait(0.1);
        }
        else
        {
            self LUINotifyEvent(&"zrbt_packet_event",4,self.zrbt_challenge,header,event_word(packet,at,alphabet),event_word(packet,at+3,alphabet));
            wait(0.25);
        }
    }
}

function test_identity(xuid)
{
    if (!isdefined(xuid)||xuid==""||xuid=="0") return "NONE";
    alphabet=codes();
    if (xuid.size>64) return "UNSUPPORTED";
    for (i=0;i<xuid.size;i++)
    {
        c=GetSubStr(xuid,i,i+1);
        if (!isdefined(alphabet[c]) || c=="|") return "UNSUPPORTED";
    }
    return xuid;
}

function summary()
{
    critical=array("HELLO","NUM","FIXED","CSC","EVENT","EVENT_FOUR","EVENT_PACKET","PACKET_ACK","EVENT_ACK","IO","ACK");
    foreach(kind in critical)
    {
        if (!isdefined(self.zrbt_seen[kind])) self IPrintLn("BT NOT VERIFIED " + kind);
    }
    routes=array("EVENT_PACKET","PACKET_ACK","FAST_PACKET","FAST_PACKET_ACK");
    foreach(kind in routes)
    {
        count=0;if (isdefined(self.zrbt_counts[kind])) count=self.zrbt_counts[kind];
        self IPrintLn("BT " + kind + " " + count + "/6");
    }
    if (isdefined(self.zrbt_seen["ID_MATCH"])) self IPrintLn("BT LOCAL ID VERIFIED");
    else self IPrintLn("BT LOCAL ID UNVERIFIED - real saves protected");
    self IPrintLn("BT legacy model/DVAR retired; CSC local hello optional");
    self IPrintLn("BT FINISHED - screenshot the bridge panel");
}

function run()
{
    self endon("disconnect");
    level endon("end_game");
    while (!isdefined(self.sessionstate) || self.sessionstate != "playing") wait(0.25);
    SetDvar("zrbt_server_stage","ONLINE02");
    self IPrintLnBold("BT v0.2 GSC ONLINE");
    wait(1.5);
    self IPrintLn("BT startup confirmed - beginning bridge probes");
    wait(1.5);
    if (GetDvarInt("zrbt_startup_only")==1)
    {
        SetDvar("zrbt_server_stage","STARTUP_ONLY02");
        self IPrintLnBold("BT STARTUP-ONLY PASS");
        wait(3);
        self IPrintLn("BT STARTUP-ONLY PASS - no bridge calls made");
        return;
    }
    base=100000+RandomInt(800000);
    self.zrbt_xp_token=base;
    for (cycle=0;cycle<6;cycle++)
    {
        if (cycle==2) self IPrintLn("BT v0.2 - server running");
        if (cycle<3 && !isdefined(self.zrbt_seen["HELLO"]))
        {
            SetDvar("zrbt_server_stage","OPEN02");
            self OpenLUIMenu("ZRBTBridgeProbe",true);
            SetDvar("zrbt_server_stage","OPEN_RETURN02");
        }
        wait(0.5);
        self.zrbt_challenge=base+cycle;
        SetDvar("zrbt_server_stage","MODELS02");
        // Independently test known scalar, fixed precached string and event.
        self SetControllerUIModelValue("ZRBT.challenge",self.zrbt_challenge);
        self SetControllerUIModelValue("ZRBT.number",16777215);
        self SetControllerUIModelValue("ZRBT.fixed","ZRBT_STATIC");
        self LUINotifyEvent(&"zrbt_probe_event",2,self.zrbt_challenge,4321);
        // Native v0.3/v0.4 confirmed atomic events, not model/DVAR packets.
        raw=self GetXUID();
        xuid=test_identity(raw);
        raw_alt=self GetXUID(true);
        xuid_alt=test_identity(raw_alt);
        if (cycle==0)
        {
            if (xuid=="NONE" || xuid=="UNSUPPORTED") self IPrintLn("BT GSC ID " + xuid);
            else self IPrintLn("BT GSC ID string length " + xuid.size);
        }
        self LUINotifyEvent(&"zrbt_four_event",4,self.zrbt_challenge,2097151,16777215,4321);
        wait(0.5);
        wire="BT3|"+self.zrbt_challenge+"|"+xuid+"|"+xuid_alt+"|0123456789ABCDEF";
        self send_event_packet(wire,false);
        wait(0.5);
        self send_event_packet(wire,true);
        wait(0.25);
        if (!isdefined(self.zrbt_xp_loaded)) self LUINotifyEvent(&"zrbt_xp_event",4,self.zrbt_xp_token,0,0,0);
        wait(1.0);
    }
    SetDvar("zrbt_server_stage","FINISHED02");
    self summary();
}
