class QuestTrackerController
{
	private var m_storeQuest		: CScriptedFlashValueStorage;

	private var m_lastTick			: float;
	private var m_bootMsgShown		: bool;

	private var m_nextConfigTime	: float;
	private var m_cfgFastReads		: int;
	private var m_nextConfigForceTime : float;
	private var m_nextExtraForceTime : float;

	private var m_lastConfigSig		: string;
	private var m_lastExtraSig		: string;
	private var m_cfgSends			: int;
	private var m_extraSends		: int;

	private var m_exCombat			: bool;
	private var m_exWeaponDrawn		: bool;
	private var m_exFocus			: bool;
	private var m_exHideAll			: bool;

	private var m_questMode			: int;
	private var m_hideCombat		: bool;
	private var m_nearOn			: bool;
	private var m_nearRange			: float;
	private var m_updOn				: bool;
	private var m_lastQuestSig		: string;
	private var m_questSigInit		: bool;
	private var m_nextQuestSigTime	: float;
	private var m_slotMode			: bool;
	private var m_nextHideTime		: float;
	private var m_payloadTitle		: string;
	private var m_payloadNames		: array< string >;
	private var m_payloadHl			: array< bool >;
	private var m_payloadHas		: bool;
	private var m_payloadDirty		: bool;
	private var m_pendingSig		: string;
	private var m_pendingSince		: float;
	private var m_fadeDelay			: float;
	private var m_lastShowTime		: float;
	private var m_lastMovePos		: Vector;
	private var m_nextMoveCheck		: float;
	private var m_isMoving			: bool;
	private var m_exShow			: bool;
	private var m_questCorner		: int;
	private var m_questScale		: float;
	private var m_questOpacity		: float;
	private var m_questOffY			: float;
	private var m_questCurrentOnly	: bool;
	private var m_questDist			: bool;
	private var m_questDistM		: float;
	private var m_nextQuestDistTime	: float;

	public function GetStatus() : string
	{
		return "store(quest)=" + StorageText( m_storeQuest )
			+ " cfgSends=" + m_cfgSends
			+ " extraSends=" + m_extraSends;
	}

	private function StorageText( storage : CScriptedFlashValueStorage ) : string
	{
		if( storage )
		{
			return "1";
		}
		return "0";
	}

	public function ForceConfigRefresh() : void
	{
		m_nextConfigTime = 0;
		m_nextConfigForceTime = 0;
	}

	public function SetSlotMode() : void
	{
		m_slotMode = true;
	}

	public function ResetFlashHandles() : void
	{
		m_storeQuest = NULL;
		m_nextConfigTime = 0;
		m_cfgFastReads = 0;
		m_nextConfigForceTime = 0;
		m_nextExtraForceTime = 0;
		m_lastConfigSig = "";
		m_lastExtraSig = "";
		m_nextQuestDistTime = 0;
		m_lastQuestSig = "<reset>";
		m_nextQuestSigTime = 0;
	}

	public function Update( hud : CR4ScriptedHud ) : void
	{
		var now : float;

		now = theGame.GetEngineTimeAsSeconds();
		if( now - m_lastTick < 0.1 )
		{
			return;
		}
		m_lastTick = now;

		if( !m_storeQuest )
		{
			AcquireStorages( hud );
		}

		if( now >= m_nextConfigTime )
		{
			RefreshSettings();
			if( m_cfgFastReads < 30 )
			{
				m_cfgFastReads += 1;
				m_nextConfigTime = now + 1.0;
			}
			else
			{
				m_nextConfigTime = now + 3.0;
			}
		}

		SendConfig( now );

		CollectAndSendExtra( hud, now );

		if( m_slotMode )
		{
			HideVanillaQuests( hud, now );
		}
	}

	private function AcquireStorages( hud : CR4ScriptedHud ) : void
	{
		if( !m_storeQuest )
		{
			if( m_slotMode )
			{
				m_storeQuest = GetModuleStorage( hud, "TestModule" );
			}
			else
			{
				m_storeQuest = GetModuleStorage( hud, "QuestsModule" );
			}
		}

		if( m_storeQuest )
		{
			m_lastConfigSig = "";
			m_lastExtraSig = "";
			if( !m_bootMsgShown )
			{
				m_bootMsgShown = true;
				hud.HudConsoleMsg( "Quest Tracker: online" );
			}
		}
	}

	private function GetModuleStorage( hud : CR4ScriptedHud, moduleName : string ) : CScriptedFlashValueStorage
	{
		var moduleRef : CHudModule;

		moduleRef = hud.GetHudModule( moduleName );
		if( !moduleRef )
		{
			return NULL;
		}
		return moduleRef.GetModuleFlashValueStorage();
	}

	private function CollectAndSendExtra( hud : CR4ScriptedHud, now : float ) : void
	{
		var sig			: string;
		var forceSend	: bool;

		if( !m_storeQuest )
		{
			return;
		}
		if( !thePlayer )
		{
			return;
		}

		m_exFocus = theGame.IsFocusModeActive();

		m_exCombat = thePlayer.IsCombatMusicEnabled();
		m_exWeaponDrawn = thePlayer.GetCurrentMeleeWeaponType() != PW_None;

		m_exHideAll = theGame.IsCurrentlyPlayingNonGameplayScene()
			|| theInput.GetContext() == 'Scene'
			|| !hud.IsHudVisibilityAllowedByUser();

		RefreshQuestDistance( now );
		CheckQuestUpdated( now );
		m_exShow = ComputeShow( now );

		forceSend = false;
		if( now >= m_nextExtraForceTime )
		{
			m_nextExtraForceTime = now + 1.0;
			forceSend = true;
		}

		sig = "x|" + RoundF( m_questDistM )
			+ "|" + QuestTrackerBoolText( m_exFocus )
			+ "|" + QuestTrackerBoolText( m_exCombat )
			+ "|" + QuestTrackerBoolText( m_exWeaponDrawn )
			+ "|" + QuestTrackerBoolText( m_exShow )
			+ "|" + QuestTrackerBoolText( m_exHideAll );
		if( !forceSend && sig == m_lastExtraSig )
		{
			return;
		}
		m_lastExtraSig = sig;

		SendExtraTo( m_storeQuest );
		m_extraSends += 1;
	}

	private function SendExtraTo( storage : CScriptedFlashValueStorage ) : void
	{
		var extraObject : CScriptedFlashObject;

		if( !storage )
		{
			return;
		}

		extraObject = storage.CreateTempFlashObject();
		extraObject.SetMemberFlashBool( "combat", m_exCombat );
		extraObject.SetMemberFlashBool( "weaponDrawn", m_exWeaponDrawn );
		extraObject.SetMemberFlashBool( "focus", m_exFocus );
		extraObject.SetMemberFlashBool( "show", m_exShow );
		extraObject.SetMemberFlashBool( "hideAll", m_exHideAll );
		extraObject.SetMemberFlashNumber( "questDistM", m_questDistM );
		storage.SetFlashObject( "hud.questtracker.extra", extraObject );
	}

	private function IsPlayerMoving() : bool
	{
		var now		: float;
		var playerPos	: Vector;

		now = theGame.GetEngineTimeAsSeconds();
		if( now >= m_nextMoveCheck )
		{
			playerPos = thePlayer.GetWorldPosition();
			m_isMoving = VecDistance2D( playerPos, m_lastMovePos ) > 0.4;
			m_lastMovePos = playerPos;
			m_nextMoveCheck = now + 0.25;
		}
		return m_isMoving;
	}

	private function IsMounted() : bool
	{
		return thePlayer.IsInState( 'HorseRiding' ) || thePlayer.IsSailing();
	}

	private function CheckQuestUpdated( now : float ) : void
	{
		var manager		: CWitcherJournalManager;
		var objectives	: array< SJournalQuestObjectiveData >;
		var trackedQuest	: CJournalQuest;
		var highlighted	: CJournalQuestObjective;
		var objectiveName	: string;
		var isHighlighted	: bool;
		var sig			: string;
		var i			: int;

		if( now < m_nextQuestSigTime )
		{
			return;
		}
		m_nextQuestSigTime = now + 0.5;

		manager = theGame.GetJournalManager();
		if( !manager )
		{
			return;
		}

		m_payloadTitle = "";
		m_payloadNames.Clear();
		m_payloadHl.Clear();
		m_payloadHas = false;

		trackedQuest = manager.GetTrackedQuest();
		if( trackedQuest )
		{
			sig = "q" + manager.GetEntryIndex( trackedQuest );
			manager.GetTrackedQuestObjectivesData( objectives );
			m_payloadTitle = GetLocStringById( trackedQuest.GetTitleStringId() );
			highlighted = manager.GetHighlightedObjective();
			for( i = 0; i < objectives.Size(); i += 1 )
			{
				sig += "|" + manager.GetEntryIndex( objectives[ i ].objectiveEntry ) + ":" + (int)objectives[ i ].status;
				if( objectives[ i ].status == JS_Active )
				{
					objectiveName = GetLocStringById( objectives[ i ].objectiveEntry.GetTitleStringId() ) + GetQuestObjectiveCounterText( objectives[ i ].objectiveEntry );
					isHighlighted = objectives[ i ].objectiveEntry == highlighted;
					m_payloadNames.PushBack( objectiveName );
					m_payloadHl.PushBack( isHighlighted );
					sig += "~" + objectiveName;
					if( isHighlighted )
					{
						sig += "*";
					}
				}
			}
			m_payloadHas = m_payloadNames.Size() > 0;
		}
		else
		{
			sig = "";
		}

		if( sig != m_lastQuestSig )
		{
			if( sig != m_pendingSig )
			{
				m_pendingSig = sig;
				m_pendingSince = now;
			}
			else if( now - m_pendingSince >= 1.5 )
			{
				if( m_questSigInit && m_updOn )
				{
					m_lastShowTime = now;
				}
				m_lastQuestSig = sig;
				m_questSigInit = true;
				m_payloadDirty = true;
			}
		}
		else
		{
			m_pendingSig = sig;
		}

		if( m_payloadDirty && m_storeQuest )
		{
			m_payloadDirty = false;
			SendQuestPayload( m_storeQuest );
		}
	}

	private function SendQuestPayload( storage : CScriptedFlashValueStorage ) : void
	{
		var payloadObject	: CScriptedFlashObject;
		var rowObject		: CScriptedFlashObject;
		var rowsArray		: CScriptedFlashArray;
		var i				: int;

		payloadObject = storage.CreateTempFlashObject();
		payloadObject.SetMemberFlashString( "title", m_payloadTitle );
		payloadObject.SetMemberFlashBool( "has", m_payloadHas );
		rowsArray = storage.CreateTempFlashArray();
		for( i = 0; i < m_payloadNames.Size(); i += 1 )
		{
			rowObject = storage.CreateTempFlashObject();
			rowObject.SetMemberFlashString( "name", m_payloadNames[ i ] );
			rowObject.SetMemberFlashBool( "hl", m_payloadHl[ i ] );
			rowsArray.PushBackFlashObject( rowObject );
		}
		payloadObject.SetMemberFlashArray( "objs", rowsArray );
		storage.SetFlashObject( "hud.questtracker.quest", payloadObject );
	}

	private function HideVanillaQuests( hud : CR4ScriptedHud, now : float ) : void
	{
		var moduleRef	: CHudModule;
		var flashSprite	: CScriptedFlashSprite;

		if( now < m_nextHideTime )
		{
			return;
		}
		m_nextHideTime = now + 0.25;
		moduleRef = hud.GetHudModule( "QuestsModule" );
		if( !moduleRef )
		{
			return;
		}
		flashSprite = moduleRef.GetModuleFlash();
		if( flashSprite )
		{
			flashSprite.SetVisible( false );
		}
	}

	private function ComputeShow( now : float ) : bool
	{
		var triggered : bool;

		if( m_hideCombat && ( m_exCombat || m_exWeaponDrawn ) )
		{
			return false;
		}
		if( m_questMode == 0 )
		{
			return true;
		}

		if( m_questMode == 1 )
		{
			triggered = IsPlayerMoving() && !IsMounted();
		}
		else if( m_questMode == 2 )
		{
			triggered = m_exFocus;
		}
		else
		{
			triggered = false;
		}

		if( m_nearOn && m_questDistM >= 0 && m_questDistM <= m_nearRange )
		{
			triggered = true;
		}

		if( triggered )
		{
			m_lastShowTime = now;
			return true;
		}
		return m_lastShowTime > 0 && now - m_lastShowTime <= m_fadeDelay;
	}

	private function GetSettingFloat( varName : name, defaultValue : float, minValue : float, maxValue : float ) : float
	{
		var stringValue	: string;
		var floatValue	: float;

		stringValue = theGame.GetInGameConfigWrapper().GetVarValue( 'QuestTracker', varName );
		if( stringValue == "" )
		{
			return defaultValue;
		}
		floatValue = StringToFloat( stringValue, defaultValue );
		if( floatValue <= 0 )
		{
			return defaultValue;
		}
		if( floatValue < minValue )
		{
			floatValue = minValue;
		}
		if( floatValue > maxValue )
		{
			floatValue = maxValue;
		}
		return floatValue;
	}

	private function GetSettingRange( varName : name, defaultValue : float, minValue : float, maxValue : float ) : float
	{
		var stringValue	: string;
		var floatValue	: float;

		stringValue = theGame.GetInGameConfigWrapper().GetVarValue( 'QuestTracker', varName );
		if( stringValue == "" )
		{
			return defaultValue;
		}
		floatValue = StringToFloat( stringValue, defaultValue );
		if( floatValue < minValue )
		{
			floatValue = minValue;
		}
		if( floatValue > maxValue )
		{
			floatValue = maxValue;
		}
		return floatValue;
	}

	private function GetSettingBool( varName : name, defaultValue : bool ) : bool
	{
		var stringValue : string;

		stringValue = theGame.GetInGameConfigWrapper().GetVarValue( 'QuestTracker', varName );
		if( stringValue == "" )
		{
			return defaultValue;
		}
		return stringValue == "true";
	}

	private function GetSettingInt( varName : name, defaultValue : int, minValue : int, maxValue : int ) : int
	{
		var stringValue	: string;
		var intValue	: int;

		stringValue = theGame.GetInGameConfigWrapper().GetVarValue( 'QuestTracker', varName );
		if( stringValue == "" )
		{
			return defaultValue;
		}
		intValue = StringToInt( stringValue, defaultValue );
		if( intValue < minValue )
		{
			intValue = minValue;
		}
		if( intValue > maxValue )
		{
			intValue = maxValue;
		}
		return intValue;
	}

	private function RefreshSettings() : void
	{
		m_questMode			= GetSettingInt( 'MQTMode', 1, 0, 3 );
		m_hideCombat		= GetSettingBool( 'MQTHideCombat', true );
		m_nearOn			= GetSettingBool( 'MQTNear', false );
		m_updOn				= GetSettingBool( 'MQTShowUpdate', true );
		m_nearRange			= GetSettingRange( 'MQTNearRange', 50, 10, 200 );
		m_fadeDelay			= GetSettingRange( 'MQTFade', 10, 0, 60 );
		m_questCorner		= GetSettingInt( 'MQTCorner', 2, 0, 3 );
		m_questScale		= GetSettingFloat( 'MQTScale', 110, 50, 200 ) / 100;
		m_questOpacity		= GetSettingFloat( 'MQTOpacity', 100, 30, 100 ) / 100;
		m_questOffY			= GetSettingRange( 'MQTOffY', 28, -216, 216 ) * 10;
		m_questCurrentOnly	= GetSettingBool( 'MQTCurrentOnly', false );
		m_questDist			= GetSettingBool( 'MQTDist', true );
	}

	private function SendConfig( now : float ) : void
	{
		var sig			: string;
		var forceSend	: bool;

		if( !m_storeQuest )
		{
			return;
		}

		forceSend = false;
		if( now >= m_nextConfigForceTime )
		{
			m_nextConfigForceTime = now + 3.0;
			forceSend = true;
		}

		sig = "c|" + m_questMode + "|" + m_questCorner + "|" + m_questScale
			+ "|" + m_questOpacity + "|" + m_questOffY
			+ "|" + QuestTrackerBoolText( m_questCurrentOnly )
			+ "|" + QuestTrackerBoolText( m_questDist );
		if( !forceSend && sig == m_lastConfigSig )
		{
			return;
		}
		m_lastConfigSig = sig;

		SendConfigTo( m_storeQuest );
		m_cfgSends += 1;
	}

	private function SendConfigTo( storage : CScriptedFlashValueStorage ) : void
	{
		var configObject : CScriptedFlashObject;

		if( !storage )
		{
			return;
		}

		configObject = storage.CreateTempFlashObject();
		configObject.SetMemberFlashInt( "questMode", m_questMode );
		configObject.SetMemberFlashInt( "questCorner", m_questCorner );
		configObject.SetMemberFlashNumber( "questScale", m_questScale );
		configObject.SetMemberFlashNumber( "questOpacity", m_questOpacity );
		configObject.SetMemberFlashNumber( "questOffY", m_questOffY );
		configObject.SetMemberFlashBool( "questCurrentOnly", m_questCurrentOnly );
		configObject.SetMemberFlashBool( "questDist", m_questDist );
		storage.SetFlashObject( "hud.questtracker.config", configObject );
	}

	private function RefreshQuestDistance( now : float ) : void
	{
		var manager		: CCommonMapManager;
		var pins		: array< SCommonMapPinInstance >;
		var playerPos	: Vector;
		var i			: int;

		if( !m_questDist && !m_nearOn )
		{
			m_questDistM = -1;
			return;
		}
		if( now < m_nextQuestDistTime )
		{
			return;
		}
		m_nextQuestDistTime = now + 0.5;

		manager = theGame.GetCommonMapManager();
		if( !manager )
		{
			m_questDistM = -1;
			return;
		}

		pins = manager.GetMapPinInstances( manager.GetWorldPathFromAreaType( manager.GetCurrentArea() ) );
		playerPos = thePlayer.GetWorldPosition();

		for( i = 0; i < pins.Size(); i += 1 )
		{
			if( pins[ i ].isHighlighted )
			{
				m_questDistM = VecDistance2D( playerPos, pins[ i ].position );
				return;
			}
		}
		m_questDistM = -1;
	}
}


function QuestTrackerApplyDefaultSettings() : void
{
	var config : CInGameConfigWrapper;
	var wrote : bool;

	config = theGame.GetInGameConfigWrapper();
	wrote = false;

	if( QuestTrackerVarUnset( config.GetVarValue( 'QuestTracker', 'MQTMode' ) ) )
	{
		config.ApplyGroupPreset( 'QuestTracker', 0 );
		wrote = true;
	}

	wrote = QuestTrackerEnsureDefault( config, 'MQTMode', "1" ) || wrote;
	wrote = QuestTrackerEnsureDefault( config, 'MQTFade', "10" ) || wrote;
	wrote = QuestTrackerEnsureDefault( config, 'MQTHideCombat', "true" ) || wrote;
	wrote = QuestTrackerEnsureDefault( config, 'MQTNear', "false" ) || wrote;
	wrote = QuestTrackerEnsureDefault( config, 'MQTShowUpdate', "true" ) || wrote;
	wrote = QuestTrackerEnsureDefault( config, 'MQTNearRange', "50" ) || wrote;
	wrote = QuestTrackerEnsureDefault( config, 'MQTCorner', "2" ) || wrote;
	wrote = QuestTrackerEnsureDefault( config, 'MQTScale', "110" ) || wrote;
	wrote = QuestTrackerEnsureDefault( config, 'MQTOffY', "28" ) || wrote;
	wrote = QuestTrackerEnsureDefault( config, 'MQTOpacity', "100" ) || wrote;
	wrote = QuestTrackerEnsureDefault( config, 'MQTCurrentOnly', "false" ) || wrote;
	wrote = QuestTrackerEnsureDefault( config, 'MQTDist', "true" ) || wrote;

	if( wrote )
	{
		theGame.SaveUserSettings();
	}
}

function QuestTrackerVarUnset( currentValue : string ) : bool
{
	return currentValue == "" || currentValue == "-1";
}

function QuestTrackerEnsureDefault( config : CInGameConfigWrapper, varName : name, defaultValue : string ) : bool
{
	if( QuestTrackerVarUnset( config.GetVarValue( 'QuestTracker', varName ) ) )
	{
		config.SetVarValue( 'QuestTracker', varName, defaultValue );
		return true;
	}
	return false;
}


function QuestTrackerBoolText( value : bool ) : string
{
	if( value )
	{
		return "1";
	}
	return "0";
}

function QuestTrackerModuleStatus( hud : CR4ScriptedHud, moduleName : string ) : string
{
	var moduleRef : CHudModule;
	var text : string;

	moduleRef = hud.GetHudModule( moduleName );
	if( !moduleRef )
	{
		return "missing";
	}
	text = "";
	if( moduleRef.GetModuleFlash() )
	{
		text += "flash";
	}
	else
	{
		text += "noflash";
	}
	if( moduleRef.GetModuleFlashValueStorage() )
	{
		text += "+store";
	}
	else
	{
		text += "+nostore";
	}
	return text;
}
