class MutUTOptimizer extends Mutator;

enum EMasterServer
{
	MS_333networks,
	MS_Errorist,
	MS_333networksAndErrorist,
	MS_FragNet
};

enum EPropType
{
	PT_bool,
	PT_int,
	PT_float
};

// Bits of RepFlags. The selected master server is stored above OPT_MasterShift.
const OPT_SaveCache          = 1;
const OPT_FixCacheSizeMegs   = 2;
const OPT_FixReduceMouseLag  = 4;
const OPT_FixNetSettings     = 8;
const OPT_FixRenderer        = 16;
const OPT_Fix90FPS           = 32;
const OPT_FixMasterServer    = 64;
const OPT_DeleteServerCache  = 128;
const OPT_FixDrawDistanceLOD = 256;
const OPT_MasterShift        = 9;

const MASTER_PORT = 28902;

var config bool bSaveCache;
var config bool bFixCacheSizeMegs;
var config bool bFixReduceMouseLag;
var config bool bFixNetSettings;
var config bool bFixRenderer;
var config bool bFix90FPS;
var config bool bFixMasterServer;
var config EMasterServer SelectedMasterServer;
var config bool bDeleteServerCache;
var config bool bFixDrawDistanceLOD;

// The server's settings packed into one non-config int. Config properties are only replicated
// when they are non-zero (UnChan.cpp: the baseline zeroes them), so a server-side false/0 never
// reached clients, which then used their own defaults. A non-config int is compared against 0
// and always arrives whole in the initial bunch.
var int RepFlags;

replication
{
	reliable if (Role == ROLE_Authority)
		RepFlags;
}

static function FillPlayInfo(PlayInfo PlayInfo)
{
	Super.FillPlayInfo(PlayInfo);

	PlayInfo.AddSetting("UTOptimizer", "bSaveCache", "Never clear cache", 0, 1, "Check");
	PlayInfo.AddSetting("UTOptimizer", "bFixCacheSizeMegs", "Fix CacheSizeMegs", 0, 1, "Check");
	PlayInfo.AddSetting("UTOptimizer", "bFixReduceMouseLag", "Fix ReduceMouseLag", 0, 1, "Check");
	PlayInfo.AddSetting("UTOptimizer", "bFixNetSettings", "Fix net settings", 0, 1, "Check");
	PlayInfo.AddSetting("UTOptimizer", "bFixRenderer", "Fix renderer settings", 0, 1, "Check");
	PlayInfo.AddSetting("UTOptimizer", "bFix90FPS", "Fix 90FPS limit", 0, 1, "Check");
	PlayInfo.AddSetting("UTOptimizer", "bFixMasterServer", "Fix player's master server", 0, 1, "Check");
	PlayInfo.AddSetting("UTOptimizer", "SelectedMasterServer", "Master server(s) to use:", 0, 1, "Select", "MS_333networks;333networks;MS_Errorist;Errorist;MS_333networksAndErrorist;333networks+Errorist;MS_FragNet;master.frag-net.com");
	PlayInfo.AddSetting("UTOptimizer", "bDeleteServerCache", "Delete server browser cache", 0, 1, "Check");
	PlayInfo.AddSetting("UTOptimizer", "bFixDrawDistanceLOD", "Fix draw distance", 0, 1, "Check");
}

static event string GetDescriptionText(string PropName)
{
	switch (PropName)
	{
		case "bSaveCache": return "PurgeCacheDays=0; prevent redownloading every 30 days";
		case "bFixCacheSizeMegs": return "CacheSizeMegs=1; reduce OOM crashes";
		case "bFixReduceMouseLag": return "ReduceMouseLag=False; reduces input latency at same FPS while also increasing FPS";
		case "bFixNetSettings": return "KeepAliveTime=0.2, Max(Internet)ClientRate=100000000, bDynamicNetSpeed=False, Netspeed 100000000, MaxSimultaneousPings=50, bStandardServersOnly=False";
		case "bFixRenderer": return "DesiredRefreshRate=0, UseVSync=False, D3D/D3D9: UseHardwareTL=True, UseHardwareVS=True, D3D: OverrideDesktopRefreshRate=False, OpenGL: UseVBO=True for >30% higher CPU FPS. D3D11Drv: UseVSync=False only";
		case "bFix90FPS": return "If MaxClientFrameRate<120 or is 200, set to 240";
		case "bFixMasterServer": return "Replaces a player's Epic/OpenSpy master server entries with the server(s) selected below, or removes them if those are already listed. Other entries are kept.";
		case "SelectedMasterServer": return "333networks/Errorist lower ping to EU, master.frag-net.com lower ping to NA";
		case "bDeleteServerCache": return "Deletes GUI2K4.UT2k4ServerBrowser ServerCache";
		case "bFixDrawDistanceLOD": return "DrawDistanceLOD=1.0; full fog distance in maps with distance fog";
	}

	return Super.GetDescriptionText(PropName);
}

// Runs on the server only (not simulated).
function PostBeginPlay()
{
	local int F;

	if (bSaveCache)         F = OPT_SaveCache;
	if (bFixCacheSizeMegs)  F = F | OPT_FixCacheSizeMegs;
	if (bFixReduceMouseLag) F = F | OPT_FixReduceMouseLag;
	if (bFixNetSettings)    F = F | OPT_FixNetSettings;
	if (bFixRenderer)       F = F | OPT_FixRenderer;
	if (bFix90FPS)          F = F | OPT_Fix90FPS;
	if (bFixMasterServer)   F = F | OPT_FixMasterServer;
	if (bDeleteServerCache) F = F | OPT_DeleteServerCache;
	if (bFixDrawDistanceLOD) F = F | OPT_FixDrawDistanceLOD;
	RepFlags = F | (int(SelectedMasterServer) << OPT_MasterShift);

	// Nothing to apply on a dedicated server; stop Tick from running all match.
	if (Level.NetMode == NM_DedicatedServer)
		Disable('Tick');
}

// Sets ClassName.Prop to Value (and saves it) if the current value differs. Returns true if it did.
simulated final function bool SetProperty(PlayerController PC, string ClassName, string Prop, EPropType PropType, string Value)
{
	local string Existing;
	local bool bDiffers;

	Existing = PC.ConsoleCommand("get" @ ClassName @ Prop);
	switch (PropType)
	{
		case PT_bool:
			bDiffers = bool(Existing) != bool(Value);
			break;
		case PT_int:
			bDiffers = int(Existing) != int(Value);
			break;
		case PT_float:
			bDiffers = float(Existing) != float(Value);
			break;
	}

	if (bDiffers)
	{
		log("UTOptimizer: Modifying" @ ClassName @ Prop @ "old value=" $ Existing @ "new value=" $ Value);
		PC.ConsoleCommand("set" @ ClassName @ Prop @ Value);
	}
	return bDiffers;
}

simulated function Tick(float DeltaTime)
{
	local PlayerController PC;
	local int F, i, Num, Last;
	local string Str, RenDev, Addr, Addr2;
	local bool bHasEpicMasterServer, bHave, bHave2;

	PC = Level.GetLocalPlayerController();
	if (PC == None)
		return;

	Disable('Tick');
	F = RepFlags;

	if ((F & OPT_SaveCache) != 0)
		SetProperty(PC, "Core.System", "PurgeCacheDays", PT_int, "0");

	if ((F & OPT_FixCacheSizeMegs) != 0)
		SetProperty(PC, "Engine.GameEngine", "CacheSizeMegs", PT_int, "1");

	if ((F & (OPT_FixReduceMouseLag | OPT_FixRenderer)) != 0)
	{
		// RenderDevice is only an ini key, not a property of Engine.Engine; resolve it the way
		// GUI2K4.Settings_Tabs.GetNativeClassName does. Returns e.g. Class'D3D9Drv.D3D9RenderDevice'.
		Str = PC.ConsoleCommand("get ini:Engine.Engine.RenderDevice Class");
		if (Str ~= "Class'D3D9Drv.D3D9RenderDevice'")
			RenDev = "D3D9Drv.D3D9RenderDevice";
		else if (Str ~= "Class'D3DDrv.D3DRenderDevice'")
			RenDev = "D3DDrv.D3DRenderDevice";
		else if (Str ~= "Class'OpenGLDrv.OpenGLRenderDevice'")
			RenDev = "OpenGLDrv.OpenGLRenderDevice";
		else if (Str ~= "Class'D3D11Drv.D3D11RenderDevice'")
			RenDev = "D3D11Drv.D3D11RenderDevice";

		if (RenDev != "")
		{
			if ((F & OPT_FixReduceMouseLag) != 0)
				SetProperty(PC, RenDev, "ReduceMouseLag", PT_bool, "False");

			if ((F & OPT_FixRenderer) != 0)
			{
				SetProperty(PC, RenDev, "UseVSync", PT_bool, "False");
				// Third-party D3D11Drv: only UseVSync applies. It has no TL/VS/VBO properties, and
				// what DesiredRefreshRate=0 means there is unknown, so leave that alone.
				if (RenDev != "D3D11Drv.D3D11RenderDevice")
				{
					SetProperty(PC, RenDev, "DesiredRefreshRate", PT_int, "0");
					if (RenDev == "OpenGLDrv.OpenGLRenderDevice")
						SetProperty(PC, RenDev, "UseVBO", PT_bool, "True");
					else
					{
						SetProperty(PC, RenDev, "UseHardwareTL", PT_bool, "True");
						SetProperty(PC, RenDev, "UseHardwareVS", PT_bool, "True");
						// Only D3DDrv has this as a property.
						if (RenDev == "D3DDrv.D3DRenderDevice")
							SetProperty(PC, RenDev, "OverrideDesktopRefreshRate", PT_bool, "False");
					}
				}
			}
		}
	}

	// The viewport client class (WinDrv.WindowsClient, SDLDrv.SDLClient) is resolved through the ini,
	// as GUI2K4.UT2K4Tab_DetailSettings does. The engine only applies DrawDistanceLOD at map load
	// (UnGame.cpp), so update this map's zones too.
	if ((F & OPT_FixDrawDistanceLOD) != 0)
	{
		if (SetProperty(PC, "ini:Engine.Engine.ViewportManager", "DrawDistanceLOD", PT_float, "1.0"))
			Level.UpdateDistanceFogLOD(1.0);
	}

	if ((F & OPT_FixNetSettings) != 0)
	{
		SetProperty(PC, "IpDrv.TcpNetDriver", "KeepAliveTime", PT_float, "0.2");
		SetProperty(PC, "IpDrv.TcpNetDriver", "MaxClientRate", PT_int, "100000000");
		SetProperty(PC, "IpDrv.TcpNetDriver", "MaxInternetClientRate", PT_int, "100000000");
		if (class'PlayerController'.default.bDynamicNetSpeed || PC.bDynamicNetSpeed)
		{
			// Live instance too, so it applies to this map (PlayerController.uc checks PC.bDynamicNetSpeed).
			PC.bDynamicNetSpeed = false;
			class'PlayerController'.default.bDynamicNetSpeed = false;
			class'PlayerController'.static.StaticSaveConfig();
		}
		if (class'Player'.default.ConfiguredInternetSpeed != 100000000)
			PC.ConsoleCommand("Netspeed 100000000");
		SetProperty(PC, "Engine.Player", "ConfiguredInternetSpeed", PT_int, "100000000");
		SetProperty(PC, "Engine.Player", "ConfiguredLanSpeed", PT_int, "100000000");
		SetProperty(PC, "XInterface.GUIController", "MaxSimultaneousPings", PT_int, "50");
		SetProperty(PC, "GUI2K4.UT2k4ServerBrowser", "bStandardServersOnly", PT_bool, "False");
	}

	// Don't "get" ServerCache first: GET exports into a 256-char buffer (UnObj.cpp), which a
	// large cache would overflow.
	if ((F & OPT_DeleteServerCache) != 0)
		PC.ConsoleCommand("set GUI2K4.UT2k4ServerBrowser ServerCache ()");

	if ((F & OPT_Fix90FPS) != 0)
	{
		// Also check for 200 to fix the setting from an old version of UTOptimizer
		// (60Hz + 200 max FPS = bad frame pacing).
		if (class'LevelInfo'.default.MaxClientFrameRate < 120 || class'LevelInfo'.default.MaxClientFrameRate == 200)
		{
			class'LevelInfo'.default.MaxClientFrameRate = 240;
			class'LevelInfo'.static.StaticSaveConfig();
			// The engine reads the live Level's value (UnGame.cpp GetMaxTickRate), so apply it now too.
			Level.MaxClientFrameRate = 240;
		}
	}

	// Only the dead (Epic/OpenSpy) entries are touched: 3374 lists several master servers, each with
	// a Group field this 3369-compiled class can't name, and those must survive.
	if ((F & OPT_FixMasterServer) != 0)
	{
		// EMasterServer value, unpacked from RepFlags.
		switch ((F >>> OPT_MasterShift) & 3)
		{
			case 0: // MS_333networks
				Addr = "ut2004master.333networks.com";
				break;
			case 1: // MS_Errorist
				Addr = "ut2004master.errorist.eu";
				break;
			case 2: // MS_333networksAndErrorist
				Addr = "ut2004master.333networks.com";
				Addr2 = "ut2004master.errorist.eu";
				break;
			default: // MS_FragNet
				Addr = "master.frag-net.com";
		}

		// Pass 1: which selected servers are already listed, and is there a dead entry. This has to
		// finish before anything is replaced, or a selected server listed after a dead entry would be
		// added twice.
		bHave2 = Addr2 == "";
		Num = class'MasterServerLink'.default.MasterServerList.Length;
		for (i = 0; i < Num; i++)
		{
			Str = class'MasterServerLink'.default.MasterServerList[i].Address;
			if (Str ~= Addr)
				bHave = true;
			else if (Str ~= Addr2)
				bHave2 = true;
			else if (!bHasEpicMasterServer &&
				class'MasterServerLink'.default.MasterServerList[i].Port == MASTER_PORT &&
				(Str ~= "ut2004master1.epicgames.com" ||
				 Str ~= "ut2004master2.epicgames.com" ||
				 Str ~= "utmaster.openspy.net"))
				bHasEpicMasterServer = true;
		}

		if (bHasEpicMasterServer)
		{
			// Pass 2: each dead entry becomes a selected server that is still missing (only Address
			// changes; Port is already MASTER_PORT and 3374's Group is kept). Dead entries left over
			// once every selected server is listed are removed.
			i = 0;
			while (i < Num)
			{
				Str = class'MasterServerLink'.default.MasterServerList[i].Address;
				if (class'MasterServerLink'.default.MasterServerList[i].Port == MASTER_PORT &&
					(Str ~= "ut2004master1.epicgames.com" ||
					 Str ~= "ut2004master2.epicgames.com" ||
					 Str ~= "utmaster.openspy.net"))
				{
					if (!bHave)
					{
						class'MasterServerLink'.default.MasterServerList[i].Address = Addr;
						bHave = true;
						Last = i++;
					}
					else if (!bHave2)
					{
						class'MasterServerLink'.default.MasterServerList[i].Address = Addr2;
						bHave2 = true;
						i++;
					}
					else
					{
						class'MasterServerLink'.default.MasterServerList.Remove(i, 1);
						Num--;
					}
				}
				else
					i++;
			}

			// Both selected and only one dead entry, which took Addr: add Addr2 right after it as a
			// copy of that entry. A struct copy copies the whole runtime struct (CopySingleValue), so
			// on 3374 the new entry gets the same Group.
			if (!bHave2)
			{
				class'MasterServerLink'.default.MasterServerList.Insert(Last + 1, 1);
				class'MasterServerLink'.default.MasterServerList[Last + 1] = class'MasterServerLink'.default.MasterServerList[Last];
				class'MasterServerLink'.default.MasterServerList[Last + 1].Address = Addr2;
			}
			class'MasterServerLink'.static.StaticSaveConfig();
		}
	}
}

defaultproperties
{
	bAddToServerPackages=true
	FriendlyName="UTOptimizer"
	Description="Runs console commands on behalf of clients to reduce crashes, keep cache, fix networking, and improve performance. By default everything is enabled."
	RemoteRole=ROLE_SimulatedProxy
	bAlwaysRelevant=true
	// Info's bOnlyDirtyReplication=true and bSkipActorPropertyReplication=true are kept: RepFlags
	// never changes, so after the initial bunch the server skips this actor almost for free.

	bSaveCache=true
	bFixCacheSizeMegs=true
	bFixReduceMouseLag=true
	bFixNetSettings=true
	bFixRenderer=true
	bFix90FPS=true
	bFixMasterServer=true
	SelectedMasterServer=MS_FragNet
	bDeleteServerCache=true
	bFixDrawDistanceLOD=true
}
