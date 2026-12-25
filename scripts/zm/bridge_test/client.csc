#using scripts\shared\system_shared;
#using scripts\shared\callbacks_shared;
#insert scripts\shared\shared.gsh;
#namespace zrbt_client;

REGISTER_SYSTEM( "zrbt_client", &__init__, undefined )

function __init__()
{
    // Register before trying Lua; a failed early load must not prevent callback registration.
    callback::on_localclient_connect(&on_local_connect);
}

function on_local_connect(localClientNum)
{
    if (!isdefined(localClientNum)||localClientNum<0||localClientNum>3) return;
    if (!isdefined(level.zrbt_local_started)) level.zrbt_local_started=[];
    if (isdefined(level.zrbt_local_started[localClientNum])) return;
    level.zrbt_local_started[localClientNum]=true;
    thread load_and_probe(localClientNum);
}

// The stock _load.csc main calls this after system initialization. Local
// client zero is the solo/primary controller fallback; other clients use callback.
function fallback_start()
{
    if (isdefined(level.zrbt_fallback_started)) return;
    level.zrbt_fallback_started=true;
    thread fallback_retry();
}

function fallback_retry()
{
    for (i=0;i<16;i++)
    {
        if (isdefined(level.zrbt_local_loaded) && isdefined(level.zrbt_local_loaded[0])) return;
        on_local_connect(0);
        wait(1);
    }
}

function load_and_probe(localClientNum)
{
    if (GetDvarInt("zrbt_startup_only")==1) return;
    for (i=0;i<24;i++)
    {
        root=GetUIModelForController(localClientNum);
        if (isdefined(root)) break;
        wait(0.25);
    }
    if (!isdefined(root))
    {
        level.zrbt_local_started[localClientNum]=undefined;
        return;
    }
    model=GetUIModel(root,"ZRBT.cscReady");
    if (!isdefined(model)) model=CreateUIModel(root,"ZRBT.cscReady");
    if (isdefined(model)) SetUIModelValue(model,1);
    echo=GetUIModel(root,"ZRBT.cscEcho");
    if (!isdefined(echo)) echo=CreateUIModel(root,"ZRBT.cscEcho");
    if (!isdefined(level.zrbt_local_loaded)) level.zrbt_local_loaded=[];
    level.zrbt_local_loaded[localClientNum]=true;
    wait(1);
    LuiLoad("ui.bridge_test.probe");
    wait(0.5);
    LuiLoad("ui.bridge_test.probe");
    wait(1);
    OpenLUIMenu(localClientNum,"ZRBTClientProbe");
    last=undefined;
    // Finite poll, not a permanent gameplay thread. Mirror the server number
    // back to a local model only after reading the actual controller model.
    for (i=0;i<400;i++)
    {
        root=GetUIModelForController(localClientNum);
        if (!isdefined(root)) return;
        model=GetUIModel(root,"ZRBT.challenge");
        if (isdefined(model) && isdefined(echo))
        {
            value=GetUIModelValue(model);
            if (isdefined(value) && (!isdefined(last)||value!=last))
            {
                SetUIModelValue(echo,value);
                last=value;
            }
        }
        wait(0.25);
    }
}
