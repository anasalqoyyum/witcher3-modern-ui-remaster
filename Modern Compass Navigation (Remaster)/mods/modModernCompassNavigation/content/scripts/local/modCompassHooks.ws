

@addField( W3PlayerWitcher )
var modernCompassScanning : bool;

@addField( CR4ScriptedHud )
var modernCompassController : ModernCompassController;

@addField( CR4ScriptedHud )
var modernCompassDefaultsApplied : bool;

@addField( CR4ScriptedHud )
var modernCompassNextCreateTime : float;

@addField( CR4ScriptedHud )
var modernCompassAttempts : int;

@wrapMethod( CR4HudModuleBase )
function AddHudModuleReference( hudModule : CR4HudModuleBase )
{
	wrappedMethod( hudModule );
	ModernCompassMaintain();
}

@wrapMethod( CR4HudModuleBase )
function CanTick( timeDelta : float ) : bool
{
	ModernCompassMaintain();
	return wrappedMethod( timeDelta );
}

@wrapMethod( CR4HudModuleQuests )
function OnQuestTrackingStarted( journalQuest : CJournalQuest )
{
	if( ModernCompassIsScanning() )
	{
		return;
	}
	wrappedMethod( journalQuest );
}

@wrapMethod( CR4HudModuleQuests )
function OnTrackedQuestUpdated( journalQuest : CJournalQuest )
{
	if( ModernCompassIsScanning() )
	{
		return;
	}
	wrappedMethod( journalQuest );
}

@wrapMethod( CR4HudModuleQuests )
function OnTrackedQuestObjectivesUpdated( journalObjective : CJournalQuestObjective )
{
	if( ModernCompassIsScanning() )
	{
		return;
	}
	wrappedMethod( journalObjective );
}

@wrapMethod( CR4HudModuleQuests )
function OnTrackedQuestObjectiveCounterUpdated( journalObjective : CJournalQuestObjective )
{
	if( ModernCompassIsScanning() )
	{
		return;
	}
	wrappedMethod( journalObjective );
}

@wrapMethod( CR4Game )
function OnConfigValueChanged( varName : name, value : string ) : void
{
	var hud : CR4ScriptedHud;

	wrappedMethod( varName, value );

	if( StrBeginsWith( NameToString( varName ), "MCN" ) )
	{
		hud = (CR4ScriptedHud)theGame.GetHud();
		if( hud && hud.modernCompassController )
		{
			hud.modernCompassController.ForceConfigRefresh();
		}
	}
}

function ModernCompassMaintain() : void
{
	var hud : CR4ScriptedHud;
	var now : float;

	hud = (CR4ScriptedHud)theGame.GetHud();
	if( !hud )
	{
		return;
	}

	if( !hud.modernCompassDefaultsApplied )
	{
		hud.modernCompassDefaultsApplied = true;
		ModernCompassApplyDefaultSettings();
	}

	if( !hud.GetHudModule( "PickedItemsInfoModule" ) && hud.modernCompassAttempts < 6 )
	{
		now = theGame.GetEngineTimeAsSeconds();
		if( now >= hud.modernCompassNextCreateTime )
		{
			hud.modernCompassNextCreateTime = now + 4.0;
			hud.modernCompassAttempts += 1;
			if( hud.hudModulesNames.FindFirst( 'PickedItemsInfoModule' ) == -1 )
			{
				hud.hudModulesNames.PushBack( 'PickedItemsInfoModule' );
				hud.CreateHudModule( "PickedItemsInfoModule" );
			}
		}
	}

	if( !hud.modernCompassController )
	{
		hud.modernCompassController = new ModernCompassController in hud;
	}
	hud.modernCompassController.Update( hud );
}

exec function compassquests()
{
	var hud : CR4ScriptedHud;

	hud = (CR4ScriptedHud)theGame.GetHud();
	if( !hud || !hud.modernCompassController )
	{
		return;
	}
	hud.HudConsoleMsg( "compass quests: " + hud.modernCompassController.GetQuestCacheInfo() );
}

exec function compassstart()
{
	var hud : CR4ScriptedHud;

	hud = (CR4ScriptedHud)theGame.GetHud();
	if( !hud )
	{
		return;
	}
	hud.modernCompassAttempts = 0;
	hud.modernCompassNextCreateTime = 0;
	ModernCompassMaintain();
	hud.HudConsoleMsg( "Modern Compass: creation retriggered" );
}

exec function compassinfo()
{
	var hud : CR4ScriptedHud;
	var statusText : string;

	hud = (CR4ScriptedHud)theGame.GetHud();
	if( !hud )
	{
		LogChannel( 'ModernCompass', "no scripted hud" );
		return;
	}

	statusText = "compass:";
	if( hud.GetHudModule( "PickedItemsInfoModule" ) )
	{
		statusText += " hostModule=yes";
	}
	else
	{
		statusText += " hostModule=no";
	}
	if( hud.modernCompassController )
	{
		if( hud.modernCompassController.IsFlashReady() )
		{
			statusText += " flash=yes";
		}
		else
		{
			statusText += " flash=no";
		}
	}
	else
	{
		statusText += " controller=no";
	}
	statusText += " attempts=" + hud.modernCompassAttempts;
	statusText += " enabled=" + ModernCompassReadVar( theGame.GetInGameConfigWrapper(), 'MCNEnabled' );
	if( hud.modernCompassController )
	{
		statusText += " env=" + hud.modernCompassController.GetEnvStatus();
	}

	hud.HudConsoleMsg( statusText );
	LogChannel( 'ModernCompass', statusText );

}
