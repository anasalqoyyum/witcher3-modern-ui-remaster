@addField( CR4ScriptedHud )
var questTrackerController : QuestTrackerController;

@addField( CR4ScriptedHud )
var questTrackerDefaultsApplied : bool;

@wrapMethod( CR4HudModuleBase )
function AddHudModuleReference( hudModule : CR4HudModuleBase )
{
	wrappedMethod( hudModule );
	QuestTrackerMaintain();
}

@wrapMethod( CR4HudModuleBase )
function CanTick( timeDelta : float ) : bool
{
	QuestTrackerMaintain();
	return wrappedMethod( timeDelta );
}

@wrapMethod( CR4Game )
function OnConfigValueChanged( varName : name, value : string ) : void
{
	var hud : CR4ScriptedHud;

	wrappedMethod( varName, value );

	if( StrBeginsWith( NameToString( varName ), "MQT" ) )
	{
		hud = (CR4ScriptedHud)theGame.GetHud();
		if( hud && hud.questTrackerController )
		{
			hud.questTrackerController.ForceConfigRefresh();
		}
	}
}

function QuestTrackerMaintain() : void
{
	var hud : CR4ScriptedHud;

	hud = (CR4ScriptedHud)theGame.GetHud();
	if( !hud )
	{
		return;
	}

	if( !hud.questTrackerDefaultsApplied )
	{
		hud.questTrackerDefaultsApplied = true;
		QuestTrackerApplyDefaultSettings();
	}

	if( !hud.questTrackerController )
	{
		hud.questTrackerController = new QuestTrackerController in hud;
	}
	hud.questTrackerController.Update( hud );
}

exec function questtrackerinfo()
{
	var hud : CR4ScriptedHud;
	var statusText : string;

	hud = (CR4ScriptedHud)theGame.GetHud();
	if( !hud )
	{
		LogChannel( 'QuestTracker', "no scripted hud" );
		return;
	}

	statusText = "questtracker:"
		+ " quests=" + QuestTrackerModuleStatus( hud, "QuestsModule" );

	if( hud.questTrackerController )
	{
		statusText += " " + hud.questTrackerController.GetStatus();
	}
	else
	{
		statusText += " controller=no";
	}
	statusText += " mode=" + theGame.GetInGameConfigWrapper().GetVarValue( 'QuestTracker', 'MQTMode' );

	hud.HudConsoleMsg( statusText );
	LogChannel( 'QuestTracker', statusText );
}
