

struct SModernCompassQuestPin
{
	var objective	: CJournalQuestObjective;
	var questGuid	: CGUID;
	var position	: Vector;
	var radius		: float;
	var visibleType	: name;
	var tag			: name;
	var pinId		: int;
	var questLevel	: int;
	var questType	: int;
	var hasPin		: bool;
	var retryable	: bool;
	var scanPos		: Vector;
	var scanTime	: float;
	var nextCheck	: float;
	var unchanged	: int;
	var missCount	: int;
	var highlighted	: bool;
	var questName	: string;
}

class ModernCompassController
{
	private var m_storage			: CScriptedFlashValueStorage;
	private var m_fxSetState		: CScriptedFlashFunction;
	private var m_fxSetEnv			: CScriptedFlashFunction;
	private var m_fxSetBuffed		: CScriptedFlashFunction;
	private var m_lastTick			: float;
	private var m_nextConfigTime	: float;
	private var m_nextMarkerTime	: float;
	private var m_fxAttempts		: int;
	private var m_bootMsgShown		: bool;
	private var m_failMsgShown		: bool;
	private var m_nextEnvTime		: float;
	private var m_nextEnvForceTime	: float;
	private var m_envFastSends		: int;
	private var m_envDebug			: string;
	private var m_lastEnvWeather	: string;
	private var m_lastEnvTime		: string;
	private var m_buffedDebug		: string;
	private var m_lastBuffedIcon	: string;
	private var m_nextBmForceTime	: float;
	private var m_bmFastSends		: int;
	private var m_worldPath			: string;
	private var m_questCache		: array< SModernCompassQuestPin >;
	private var m_questCacheWorld	: string;
	private var m_nextQuestScanTime	: float;
	private var m_scanQueue			: array< CJournalQuest >;
	private var m_scanActive		: bool;
	private var m_scanCurrent		: CJournalQuest;
	private var m_savedTracked		: CJournalQuest;
	private var m_savedHighlighted	: CJournalQuestObjective;
	private var m_scanStepDeadline	: float;
	private var m_scanAbsenceTime	: float;
	private var m_suppressOffTime	: float;
	private var m_quickTrackOn		: bool;
	private var m_qtHoldStart		: float;
	private var m_qtLatched			: bool;
	private var m_qtQuest			: CJournalQuest;
	private var m_qtObjective		: CJournalQuestObjective;
	private var m_scanTrustTime		: float;
	private var m_scanRetry			: array< CGUID >;
	private var m_questCacheLoaded	: bool;
	private var m_refreshActive		: bool;
	private var m_lastRefreshPos	: Vector;
	private var m_trackedSnapshot	: array< SModernCompassQuestPin >;

	private var m_enabled			: bool;
	private var m_showMode			: int;
	private var m_showLinger		: float;
	private var m_lastShowEventTime	: float;
	private var m_lastMovePos		: Vector;
	private var m_nextMoveCheck		: float;
	private var m_isMoving			: bool;
	private var m_markerMode		: int;
	private var m_hideInCombat		: bool;
	private var m_showActiveQuest	: bool;
	private var m_showOtherQuests	: bool;
	private var m_showHerbs			: bool;
	private var m_showEnemies		: bool;
	private var m_showPOI			: bool;
	private var m_showNPCs			: bool;
	private var m_showSignposts		: bool;
	private var m_showUserPins		: bool;
	private var m_showQuestGivers	: bool;
	private var m_showRoach			: bool;
	private var m_showBoats			: bool;
	private var m_showCenterName	: bool;

	private const var ROACH_MARKER_ID : int;	default ROACH_MARKER_ID = 999001;
	private var m_rangeQuests		: float;
	private var m_rangeHerbs		: float;
	private var m_rangeEnemies		: float;
	private var m_rangePOI			: float;
	private var m_rangeNPCs			: float;
	private var m_rangeSignposts	: float;
	private var m_rangeQuestGivers	: float;
	private var m_rangeRoach		: float;
	private var m_rangeBoats		: float;
	private var m_wtMode			: int;
	private var m_clockMode			: int;
	private var m_showBuffedMonster	: bool;

	public function GetEnvStatus() : string
	{
		var hud : CR4ScriptedHud;
		var hostModule : CHudModule;
		var hostFlash : CScriptedFlashSprite;
		var flashStatus : string;

		hud = (CR4ScriptedHud)theGame.GetHud();
		if( !hud )
		{
			return m_envDebug + "|no-hud";
		}
		hostModule = hud.GetHudModule( "PickedItemsInfoModule" );
		if( !hostModule )
		{
			return m_envDebug + "|no-host";
		}
		hostFlash = hostModule.GetModuleFlash();
		if( !hostFlash )
		{
			return m_envDebug + "|no-flash";
		}
		flashStatus = hostFlash.GetMemberFlashString( "cmpEnvStatus" );
		return m_envDebug + "|" + flashStatus + "|bm:" + m_buffedDebug + "|" + hostFlash.GetMemberFlashString( "cmpBmStatus" );
	}

	public function IsFlashReady() : bool
	{
		if( m_fxSetState )
		{
			return true;
		}
		return false;
	}

	public function Update( hud : CR4ScriptedHud ) : void
	{
		var now		: float;
		var heading	: float;
		var visible	: bool;
		var playerPos	: Vector;
		var stateObject : CScriptedFlashObject;
		var scanState	: int;

		now = theGame.GetEngineTimeAsSeconds();
		if( now == m_lastTick )
		{
			return;
		}
		m_lastTick = now;

		if( !m_storage || !m_fxSetState || !m_fxSetEnv || !m_fxSetBuffed )
		{
			AcquireFlashHandles( hud );
		}
		if( !m_storage )
		{
			return;
		}

		if( now >= m_nextConfigTime )
		{
			m_nextConfigTime = now + 3.0;
			RefreshSettings();
			SendLayoutConfig();
			RefreshWorldPath();
		}

		if( !thePlayer )
		{
			return;
		}

		heading = theCamera.GetCameraHeading();
		if( heading < 0 )
		{
			heading += 360.0;
		}
		visible = ComputeVisible();
		playerPos = thePlayer.GetWorldPosition();

		if( m_scanActive )
		{
			scanState = QuestScanCurrentState();
			if( scanState == 1 )
			{
				QuestScanStep( 1 );
			}
			else if( scanState == 2 && now >= m_scanAbsenceTime )
			{
				QuestScanStep( 2 );
			}
			else if( now >= m_scanStepDeadline )
			{
				QuestScanStep( 0 );
			}
		}
		else if( m_suppressOffTime > 0 && now >= m_suppressOffTime )
		{
			m_suppressOffTime = 0;
			SetScanSuppression( false );
		}
		else if( m_showOtherQuests && visible && !thePlayer.IsInCombat() && now >= m_nextQuestScanTime )
		{
			m_nextQuestScanTime = now + 3.0;
			if( m_worldPath == "" )
			{
				RefreshWorldPath();
			}
			if( !m_questCacheLoaded && SeedQuestCacheFromFacts() > 0 )
			{
				m_questCacheLoaded = true;
			}
			if( m_questCacheLoaded )
			{
				QuestScanBegin();
				if( !m_scanActive )
				{
					QuestRefreshTick( playerPos, now );
				}
			}
		}

		QuickTrackTick( heading, playerPos, visible, now );

		if( m_fxSetState )
		{
			m_fxSetState.InvokeSelfFourArgs( FlashArgNumber( heading ), FlashArgBool( visible ), FlashArgNumber( playerPos.X ), FlashArgNumber( playerPos.Y ) );
		}
		else
		{

			stateObject = m_storage.CreateTempFlashObject();
			stateObject.SetMemberFlashNumber( "h", heading );
			stateObject.SetMemberFlashBool( "v", visible );
			stateObject.SetMemberFlashNumber( "px", playerPos.X );
			stateObject.SetMemberFlashNumber( "py", playerPos.Y );
			m_storage.SetFlashObject( "hud.compass.state", stateObject );
		}

		if( now >= m_nextMarkerTime )
		{
			m_nextMarkerTime = now + 0.25;
			SendMarkers();
		}

		if( now >= m_nextEnvTime )
		{
			m_nextEnvTime = now + 1.0;
			SendEnvironment();
			SendBuffedMonster();
		}
	}

	private function SendEnvironment() : void
	{
		var weatherName	: string;
		var weatherType	: string;
		var timeText	: string;
		var forceSend	: bool;
		var gameTime	: GameTime;
		var dayPart		: EDayPart;
		var dayName		: string;
		var hours		: int;
		var minutes		: int;
		var timePeriod	: string;

		forceSend = false;
		if( theGame.GetEngineTimeAsSeconds() >= m_nextEnvForceTime )
		{
			if( m_envFastSends < 30 )
			{
				m_envFastSends += 1;
				m_nextEnvForceTime = theGame.GetEngineTimeAsSeconds() + 1.0;
			}
			else
			{
				m_nextEnvForceTime = theGame.GetEngineTimeAsSeconds() + 5.0;
			}
			forceSend = true;
		}

		if( thePlayer.GetWeatherDisplayDisabled() || thePlayer.IsCiri() )
		{
			m_envDebug = "quest-disabled";
			weatherName = "";
			timeText = "";
		}
		else
		{
			gameTime = GameTimeCreate();

			dayPart = GetDayPart( gameTime );
			if( dayPart == EDP_Dawn )
			{
				dayName = "Dawn";
			}
			else if( dayPart == EDP_Noon )
			{
				dayName = "Noon";
			}
			else if( dayPart == EDP_Dusk )
			{
				dayName = "Dusk";
			}
			else
			{
				dayName = "Midnight";
			}

			if( GetRainStrength() > 0 )
			{
				weatherType = "Rain";
			}
			else if( GetSnowStrength() > 0 )
			{
				weatherType = "Snow";
			}
			else
			{
				weatherType = "Clear";
			}
			weatherName = dayName + weatherType;

			hours = GameTimeHours( gameTime );
			minutes = GameTimeMinutes( gameTime );

			if( m_clockMode == 2 || ( m_clockMode == 0 && GetCurrentTextLocCode() != "EN" ) )
			{
				timePeriod = "";
			}
			else if( hours >= 12 )
			{
				if( hours > 12 )
				{
					hours -= 12;
				}
				timePeriod = " PM";
			}
			else
			{
				if( hours == 0 )
				{
					hours = 12;
				}
				timePeriod = " AM";
			}
			timeText = hours + ":";
			if( minutes < 10 )
			{
				timeText += "0";
			}
			timeText += minutes;
			timeText += timePeriod;
		}

		if( !forceSend && weatherName == m_lastEnvWeather && timeText == m_lastEnvTime )
		{
			return;
		}
		m_lastEnvWeather = weatherName;
		m_lastEnvTime = timeText;

		if( !m_fxSetEnv )
		{
			m_envDebug = "no-fx-handle";
			return;
		}
		if( weatherName == "" )
		{
			m_fxSetEnv.InvokeSelfTwoArgs( FlashArgString( "" ), FlashArgString( "" ) );
		}
		else
		{
			m_fxSetEnv.InvokeSelfTwoArgs( FlashArgString( weatherName ), FlashArgString( timeText + " / " + GetLocStringByKeyExt( "panel_hud_weathertype_" + weatherType ) ) );
			m_envDebug = "sent:" + weatherName + " mode:" + m_wtMode;
		}
	}

	private function SendBuffedMonster() : void
	{
		var journalManager	: CWitcherJournalManager;
		var buffedTag		: name;
		var iconName		: string;
		var forceSend		: bool;

		forceSend = false;
		if( theGame.GetEngineTimeAsSeconds() >= m_nextBmForceTime )
		{
			if( m_bmFastSends < 30 )
			{
				m_bmFastSends += 1;
				m_nextBmForceTime = theGame.GetEngineTimeAsSeconds() + 1.0;
			}
			else
			{
				m_nextBmForceTime = theGame.GetEngineTimeAsSeconds() + 5.0;
			}
			forceSend = true;
		}

		iconName = "";
		if( m_showBuffedMonster && !thePlayer.IsCiri() )
		{
			journalManager = theGame.GetJournalManager();
			if( journalManager )
			{
				buffedTag = journalManager.GetCurrentlyBuffedCreatureName();
				iconName = GetBuffedMonsterIcon( buffedTag );
			}
		}

		if( !forceSend && iconName == m_lastBuffedIcon )
		{
			return;
		}
		m_lastBuffedIcon = iconName;

		if( !m_fxSetBuffed )
		{
			m_buffedDebug = "no-fx-handle";
			return;
		}
		if( iconName == "" )
		{
			m_fxSetBuffed.InvokeSelfTwoArgs( FlashArgString( "" ), FlashArgString( "" ) );
			m_buffedDebug = "off";
		}
		else
		{
			m_fxSetBuffed.InvokeSelfTwoArgs( FlashArgString( iconName ), FlashArgString( GetLocStringById( GetBuffedMonsterLocId( buffedTag ) ) ) );
			m_buffedDebug = "sent:" + iconName;
		}
	}

	private function GetBuffedMonsterIcon( buffedTag : name ) : string
	{
		switch( buffedTag )
		{
			case 'Baba cmentarna':
				return "bestiary_gravehag";
			case 'bestiary_noonwright':
				return "bestiary_noonwraith";
			case 'bestiary_alghoul':
				return "bestiary_alghoul";
			case 'Ogar Dzikiego Gonu':
				return "bestiary_wildhuntminion";
			case 'bestiary_werewolf':
				return "bestiary_werewolf";
			case 'bestiary_moonwright':
				return "bestiary_nightwraith";
			case 'bestiary_icegiant':
				return "bestiary_icegiant";
			case 'Troll lodowy':
				return "bestiary_icetroll";
			case 'bestiary_wraith':
				return "bestiary_wraith";
			case 'Baba wodna':
				return "bestiary_waterhag";
			case 'Utopiec':
				return "bestiary_drowner";
			case 'bestiary_greater_rotfiend':
				return "bestiary_zgnilec";
		}
		return "";
	}

	private function GetBuffedMonsterLocId( buffedTag : name ) : int
	{
		switch( buffedTag )
		{
			case 'Baba cmentarna':
				return 452920;
			case 'bestiary_noonwright':
				return 577863;
			case 'bestiary_alghoul':
				return 1050729;
			case 'Ogar Dzikiego Gonu':
				return 1050491;
			case 'bestiary_werewolf':
				return 370227;
			case 'bestiary_moonwright':
				return 411515;
			case 'bestiary_icegiant':
				return 163525;
			case 'Troll lodowy':
				return 1086145;
			case 'bestiary_wraith':
				return 432590;
			case 'Baba wodna':
				return 170812;
			case 'Utopiec':
				return 170811;
			case 'bestiary_greater_rotfiend':
				return 167646;
		}
		return 0;
	}

	public function ForceConfigRefresh() : void
	{
		m_nextConfigTime = 0;
	}


	public function ResetFlashHandles() : void
	{
		m_storage = NULL;
		m_fxSetState = NULL;
		m_fxSetEnv = NULL;
		m_fxSetBuffed = NULL;
		m_fxAttempts = 0;
		m_scanActive = false;
		m_scanCurrent = NULL;
		m_savedTracked = NULL;
		m_savedHighlighted = NULL;
		m_scanQueue.Clear();
		m_suppressOffTime = 0;
		SetScanSuppression( false );
		m_lastEnvWeather = "";
		m_lastEnvTime = "";
		m_nextEnvTime = 0;
		m_nextEnvForceTime = 0;
		m_envFastSends = 0;
		m_lastBuffedIcon = "";
		m_nextBmForceTime = 0;
		m_bmFastSends = 0;
	}

	private function AcquireFlashHandles( hud : CR4ScriptedHud ) : void
	{
		var hostModule : CHudModule;
		var hostFlash : CScriptedFlashSprite;

		hostModule = hud.GetHudModule( "PickedItemsInfoModule" );
		if( !hostModule )
		{
			return;
		}

		m_storage = hostModule.GetModuleFlashValueStorage();
		hostFlash = hostModule.GetModuleFlash();
		if( hostFlash )
		{
			m_fxSetState = hostFlash.GetMemberFlashFunction( "setCompassState" );
			m_fxSetEnv = hostFlash.GetMemberFlashFunction( "setEnvData" );
			m_fxSetBuffed = hostFlash.GetMemberFlashFunction( "setBuffedMonster" );
		}

		if( m_fxSetState )
		{
			if( !m_bootMsgShown )
			{
				m_bootMsgShown = true;
				hud.HudConsoleMsg( "Modern Compass: online" );
			}
			return;
		}

		m_fxAttempts += 1;
		if( m_fxAttempts >= 100 && !m_failMsgShown )
		{
			m_failMsgShown = true;
			hud.HudConsoleMsg( "Modern Compass: compass flash missing - check bundle install/priority" );
		}
	}

	private function IsMounted() : bool
	{
		return thePlayer.IsInState( 'HorseRiding' ) || thePlayer.IsSailing();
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

	private function ComputeVisible() : bool
	{
		var triggered	: bool;
		var now			: float;

		if( !m_enabled || m_showMode == 5 )
		{
			return false;
		}
		if( m_hideInCombat && thePlayer.IsInCombat() )
		{
			return false;
		}
		if( theInput.GetContext() == 'Scene' || theGame.IsCurrentlyPlayingNonGameplayScene() )
		{
			return false;
		}
		if( m_showMode == 0 )
		{
			return true;
		}

		if( m_showMode == 1 )
		{
			triggered = theGame.IsFocusModeActive();
		}
		else if( m_showMode == 2 )
		{
			triggered = IsMounted();
		}
		else if( m_showMode == 3 )
		{
			triggered = theGame.IsFocusModeActive() || IsMounted();
		}
		else
		{
			triggered = IsPlayerMoving();
		}

		now = theGame.GetEngineTimeAsSeconds();
		if( triggered )
		{
			m_lastShowEventTime = now;
			return true;
		}
		return m_lastShowEventTime > 0 && now - m_lastShowEventTime <= m_showLinger;
	}

	private function RefreshWorldPath() : void
	{
		var manager : CCommonMapManager;

		manager = theGame.GetCommonMapManager();
		m_worldPath = manager.GetWorldPathFromAreaType( manager.GetCurrentArea() );

		if( m_worldPath != m_questCacheWorld )
		{
			m_questCacheWorld = m_worldPath;
			m_questCache.Clear();
			m_nextQuestScanTime = 0;
			m_questCacheLoaded = false;
			m_scanTrustTime = theGame.GetEngineTimeAsSeconds() + 30.0;
		}

		if( !m_questCacheLoaded && m_worldPath != "" )
		{
			if( SeedQuestCacheFromFacts() > 0 )
			{
				m_questCacheLoaded = true;
			}
		}
	}

	private function QuestCacheHasObjective( objectiveGuid : CGUID ) : bool
	{
		var i : int;

		for( i = 0; i < m_questCache.Size(); i += 1 )
		{
			if( m_questCache[ i ].objective && m_questCache[ i ].objective.guid == objectiveGuid )
			{
				return true;
			}
		}
		return false;
	}

	private function QuestScanBegin() : void
	{
		var journalManager	: CWitcherJournalManager;
		var questsList		: array< CJournalBase >;
		var questEntry		: CJournalQuest;
		var questPhase		: CJournalQuestPhase;
		var objective		: CJournalQuestObjective;
		var playerPos		: Vector;
		var i, j, k			: int;
		var needScan		: bool;

		if( m_worldPath == "" )
		{
			return;
		}

		journalManager = theGame.GetJournalManager();
		m_savedTracked = journalManager.GetTrackedQuest();
		m_savedHighlighted = journalManager.GetHighlightedObjective();

		playerPos = thePlayer.GetWorldPosition();
		for( i = m_questCache.Size() - 1; i >= 0; i -= 1 )
		{
			if( !m_questCache[ i ].objective || journalManager.GetEntryStatus( m_questCache[ i ].objective ) != JS_Active )
			{
				if( m_questCache[ i ].objective )
				{
					ForgetObjectiveFacts( m_questCache[ i ].objective );
				}
				m_questCache.Erase( i );
			}
			else if( m_questCache[ i ].retryable
				&& ( VecDistance2D( playerPos, m_questCache[ i ].scanPos ) > 10
					|| ( theGame.GetEngineTimeAsSeconds() >= m_scanTrustTime && m_questCache[ i ].scanTime < m_scanTrustTime )
					|| ( m_questCache[ i ].scanTime < m_scanTrustTime && theGame.GetEngineTimeAsSeconds() >= m_questCache[ i ].scanTime + 3.0 ) ) )
			{
				m_questCache.Erase( i );
			}
		}

		m_scanQueue.Clear();
		journalManager.GetActivatedOfType( 'CJournalQuest', questsList );

		for( i = 0; i < questsList.Size(); i += 1 )
		{
			questEntry = (CJournalQuest)questsList[ i ];
			if( !questEntry || journalManager.GetEntryStatus( questEntry ) != JS_Active )
			{
				continue;
			}
			if( m_savedTracked && questEntry.guid == m_savedTracked.guid )
			{
				continue;
			}

			needScan = false;
			for( j = 0; j < questEntry.GetNumChildren() && !needScan; j += 1 )
			{
				questPhase = (CJournalQuestPhase)questEntry.GetChild( j );
				if( !questPhase || journalManager.GetEntryStatus( questPhase ) != JS_Active )
				{
					continue;
				}
				for( k = 0; k < questPhase.GetNumChildren() && !needScan; k += 1 )
				{
					objective = (CJournalQuestObjective)questPhase.GetChild( k );
					if( objective && journalManager.GetEntryStatus( objective ) == JS_Active && !QuestCacheHasObjective( objective.guid ) )
					{
						needScan = true;
					}
				}
			}
			if( needScan )
			{
				m_scanQueue.PushBack( questEntry );
				LogChannel( 'ModernCompass', "scan queue: " + questEntry.baseName );
			}
		}

		if( m_scanQueue.Size() == 0 )
		{
			return;
		}

		m_scanRetry.Clear();
		m_scanCurrent = m_scanQueue[ 0 ];
		m_scanQueue.Erase( 0 );
		m_scanStepDeadline = theGame.GetEngineTimeAsSeconds() + 0.5;
		m_scanAbsenceTime = theGame.GetEngineTimeAsSeconds() + 0.2;
		SnapshotTrackedPins();
		m_suppressOffTime = 0;
		SetScanSuppression( true );
		journalManager.SetTrackedQuest( m_scanCurrent );
		m_scanActive = true;
	}

	private function ScanWasRetried( questGuid : CGUID ) : bool
	{
		var i : int;

		for( i = 0; i < m_scanRetry.Size(); i += 1 )
		{
			if( m_scanRetry[ i ] == questGuid )
			{
				return true;
			}
		}
		return false;
	}

	private function SnapshotTrackedPins() : void
	{
		var manager			: CCommonMapManager;
		var journalManager	: CWitcherJournalManager;
		var pins			: array< SCommonMapPinInstance >;
		var pinObjective	: CJournalQuestObjective;
		var snapItem		: SModernCompassQuestPin;
		var questTitle		: string;
		var n				: int;

		m_trackedSnapshot.Clear();
		if( !m_savedTracked )
		{
			return;
		}

		manager = theGame.GetCommonMapManager();
		journalManager = theGame.GetJournalManager();
		questTitle = GetLocStringById( m_savedTracked.GetTitleStringId() );

		pins = manager.GetMapPinInstances( m_worldPath );
		for( n = 0; n < pins.Size(); n += 1 )
		{
			if( !manager.IsQuestPinType( pins[ n ].type ) && !IsQuestVisibleType( pins[ n ].visibleType ) )
			{
				continue;
			}
			if( !IsPinPosValid( pins[ n ].position ) )
			{
				continue;
			}
			pinObjective = (CJournalQuestObjective)journalManager.GetEntryByGuid( pins[ n ].guid );
			if( !pinObjective || pinObjective.GetParentQuest().guid != m_savedTracked.guid )
			{
				continue;
			}
			snapItem.objective = pinObjective;
			snapItem.questGuid = m_savedTracked.guid;
			snapItem.questName = questTitle;
			snapItem.position = pins[ n ].position;
			snapItem.radius = pins[ n ].visibleRadius;
			snapItem.visibleType = pins[ n ].visibleType;
			snapItem.tag = pins[ n ].tag;
			snapItem.pinId = pins[ n ].id;
			snapItem.hasPin = true;
			snapItem.highlighted = pins[ n ].isHighlighted;
			m_trackedSnapshot.PushBack( snapItem );
		}
	}

	private function AppendTrackedSnapshot( out markersArray : CScriptedFlashArray, playerPos : Vector, out count : int ) : void
	{
		var i			: int;
		var distance	: float;
		var bearing		: float;
		var markerObject : CScriptedFlashObject;

		for( i = 0; i < m_trackedSnapshot.Size(); i += 1 )
		{
			if( count >= 64 )
			{
				return;
			}

			distance = VecDistance2D( playerPos, m_trackedSnapshot[ i ].position );
			bearing = VecHeading( m_trackedSnapshot[ i ].position - playerPos );
			if( bearing < 0 )
			{
				bearing += 360.0;
			}

			markerObject = m_storage.CreateTempFlashObject();
			markerObject.SetMemberFlashInt( "id", m_trackedSnapshot[ i ].pinId );
			markerObject.SetMemberFlashInt( "c", 0 );
			markerObject.SetMemberFlashNumber( "a", bearing );
			markerObject.SetMemberFlashNumber( "d", distance );
			markerObject.SetMemberFlashNumber( "x", m_trackedSnapshot[ i ].position.X );
			markerObject.SetMemberFlashNumber( "y", m_trackedSnapshot[ i ].position.Y );
			markerObject.SetMemberFlashBool( "hl", m_trackedSnapshot[ i ].highlighted );
			markerObject.SetMemberFlashString( "t", NameToString( m_trackedSnapshot[ i ].visibleType ) );
			markerObject.SetMemberFlashString( "nm", m_trackedSnapshot[ i ].questName );
			if( m_trackedSnapshot[ i ].objective )
			{
				markerObject.SetMemberFlashString( "ob", GetLocStringById( m_trackedSnapshot[ i ].objective.GetTitleStringId() ) );
			}
			markerObject.SetMemberFlashNumber( "r", m_trackedSnapshot[ i ].radius );
			markersArray.PushBackFlashObject( markerObject );

			count += 1;
		}
	}

	private function QuestRefreshTick( playerPos : Vector, now : float ) : void
	{
		var journalManager	: CWitcherJournalManager;
		var trackedQuest	: CJournalQuest;
		var questEntry		: CJournalQuest;
		var moved			: bool;
		var i				: int;

		moved = VecDistance2D( playerPos, m_lastRefreshPos ) >= 1.0;
		m_lastRefreshPos = playerPos;
		if( !moved )
		{
			return;
		}

		journalManager = theGame.GetJournalManager();
		trackedQuest = journalManager.GetTrackedQuest();

		for( i = 0; i < m_questCache.Size(); i += 1 )
		{
			if( !m_questCache[ i ].hasPin || !m_questCache[ i ].objective )
			{
				continue;
			}
			if( trackedQuest && m_questCache[ i ].questGuid == trackedQuest.guid )
			{
				continue;
			}
			if( now < m_questCache[ i ].nextCheck )
			{
				continue;
			}
			if( VecDistance2D( playerPos, m_questCache[ i ].position ) > 50 )
			{
				continue;
			}
			questEntry = m_questCache[ i ].objective.GetParentQuest();
			if( questEntry )
			{
				QuestRefreshBegin( questEntry );
			}
			return;
		}
	}

	private function QuestRefreshBegin( questEntry : CJournalQuest ) : void
	{
		var journalManager	: CWitcherJournalManager;

		journalManager = theGame.GetJournalManager();
		m_savedTracked = journalManager.GetTrackedQuest();
		m_savedHighlighted = journalManager.GetHighlightedObjective();

		m_scanQueue.Clear();
		m_scanRetry.Clear();
		m_scanCurrent = questEntry;
		m_scanStepDeadline = theGame.GetEngineTimeAsSeconds() + 1.0;
		m_scanAbsenceTime = theGame.GetEngineTimeAsSeconds() + 0.3;
		m_refreshActive = true;
		SnapshotTrackedPins();
		m_suppressOffTime = 0;
		SetScanSuppression( true );
		journalManager.SetTrackedQuest( questEntry );
		m_scanActive = true;
	}

	private function FindCacheIndex( objectiveGuid : CGUID ) : int
	{
		var i : int;

		for( i = 0; i < m_questCache.Size(); i += 1 )
		{
			if( m_questCache[ i ].objective && m_questCache[ i ].objective.guid == objectiveGuid )
			{
				return i;
			}
		}
		return -1;
	}

	private function QuestRefreshHarvest( questEntry : CJournalQuest, scanState : int ) : void
	{
		var manager			: CCommonMapManager;
		var journalManager	: CWitcherJournalManager;
		var pins			: array< SCommonMapPinInstance >;
		var pinObjective	: CJournalQuestObjective;
		var seen			: array< CGUID >;
		var cacheItem		: SModernCompassQuestPin;
		var wasSeen			: bool;
		var moved			: bool;
		var now				: float;
		var area			: int;
		var i, n, idx		: int;

		manager = theGame.GetCommonMapManager();
		journalManager = theGame.GetJournalManager();
		now = theGame.GetEngineTimeAsSeconds();
		area = NameToFlashUInt( manager.GetCurrentArea() );

		if( scanState == 1 )
		{
			pins = manager.GetMapPinInstances( m_worldPath );
			for( n = 0; n < pins.Size(); n += 1 )
			{
				if( !manager.IsQuestPinType( pins[ n ].type ) && !IsQuestVisibleType( pins[ n ].visibleType ) )
				{
					continue;
				}
				if( !IsPinPosValid( pins[ n ].position ) )
				{
					continue;
				}
				pinObjective = (CJournalQuestObjective)journalManager.GetEntryByGuid( pins[ n ].guid );
				if( !pinObjective || pinObjective.GetParentQuest().guid != questEntry.guid )
				{
					continue;
				}
				if( !ObjectiveWorldMatches( pinObjective, questEntry ) )
				{
					continue;
				}
				seen.PushBack( pinObjective.guid );
				idx = FindCacheIndex( pinObjective.guid );
				if( idx >= 0 )
				{
					if( m_questCache[ idx ].hasPin )
					{
						moved = VecDistance2D( m_questCache[ idx ].position, pins[ n ].position ) > 1.0;
						if( moved )
						{
							m_questCache[ idx ].position = pins[ n ].position;
							m_questCache[ idx ].radius = pins[ n ].visibleRadius;
							m_questCache[ idx ].unchanged = 0;
							m_questCache[ idx ].nextCheck = now + 2.0;
							StoreObjectivePinFacts( pinObjective, pins[ n ].position, pins[ n ].visibleRadius, area );
						}
						else
						{
							m_questCache[ idx ].unchanged += 1;
							if( m_questCache[ idx ].unchanged >= 3 )
							{
								m_questCache[ idx ].nextCheck = now + 5.0;
							}
							else
							{
								m_questCache[ idx ].nextCheck = now + 2.0;
							}
						}
					}
					else
					{
						m_questCache[ idx ].hasPin = true;
						m_questCache[ idx ].position = pins[ n ].position;
						m_questCache[ idx ].radius = pins[ n ].visibleRadius;
						m_questCache[ idx ].visibleType = pins[ n ].visibleType;
						m_questCache[ idx ].tag = pins[ n ].tag;
						m_questCache[ idx ].pinId = (int)NameToFlashUInt( pins[ n ].tag );
						m_questCache[ idx ].retryable = false;
						m_questCache[ idx ].unchanged = 0;
						m_questCache[ idx ].nextCheck = now + 2.0;
						StoreObjectivePinFacts( pinObjective, pins[ n ].position, pins[ n ].visibleRadius, area );
					}
					m_questCache[ idx ].missCount = 0;
				}
				else
				{
					cacheItem.objective = pinObjective;
					cacheItem.questGuid = questEntry.guid;
					cacheItem.questName = GetLocStringById( questEntry.GetTitleStringId() );
					cacheItem.questLevel = GetQuestLevel( questEntry );
					cacheItem.questType = (int)questEntry.GetType();
					cacheItem.position = pins[ n ].position;
					cacheItem.radius = pins[ n ].visibleRadius;
					cacheItem.visibleType = pins[ n ].visibleType;
					cacheItem.tag = pins[ n ].tag;
					cacheItem.pinId = (int)NameToFlashUInt( pins[ n ].tag );
					cacheItem.hasPin = true;
					cacheItem.retryable = false;
					cacheItem.nextCheck = now + 2.0;
					cacheItem.unchanged = 0;
					cacheItem.missCount = 0;
					m_questCache.PushBack( cacheItem );
					StoreObjectivePinFacts( pinObjective, pins[ n ].position, pins[ n ].visibleRadius, area );
				}
			}
		}

		for( i = m_questCache.Size() - 1; i >= 0; i -= 1 )
		{
			if( m_questCache[ i ].questGuid != questEntry.guid || !m_questCache[ i ].hasPin || !m_questCache[ i ].objective )
			{
				continue;
			}
			wasSeen = false;
			for( n = 0; n < seen.Size() && !wasSeen; n += 1 )
			{
				if( seen[ n ] == m_questCache[ i ].objective.guid )
				{
					wasSeen = true;
				}
			}
			if( wasSeen )
			{
				continue;
			}
			if( scanState == 0 )
			{
				m_questCache[ i ].nextCheck = now + 2.0;
				continue;
			}
			m_questCache[ i ].missCount += 1;
			if( m_questCache[ i ].missCount >= 5 )
			{
				m_questCache.Erase( i );
			}
			else
			{
				m_questCache[ i ].nextCheck = now + 2.0;
			}
		}
	}

	private function IsPinPosValid( pos : Vector ) : bool
	{
		return pos.X > -100000.0 && pos.X < 100000.0 && pos.Y > -100000.0 && pos.Y < 100000.0;
	}

	private function GetQuestLevel( questEntry : CJournalQuest ) : int
	{
		var questLevels	: C2dArray;
		var questName	: string;
		var questLevel	: int;
		var containers	: int;
		var rows		: int;
		var i, j		: int;

		containers = theGame.questLevelsContainer.Size();
		for( i = 0; i < containers; i += 1 )
		{
			questLevels = theGame.questLevelsContainer[ i ];
			rows = questLevels.GetNumRows();
			for( j = 0; j < rows; j += 1 )
			{
				questName = questLevels.GetValueAt( 0, j );
				if( questName == questEntry.baseName )
				{
					questLevel = StringToInt( questLevels.GetValueAt( 1, j ), 0 );
					if( FactsQuerySum( "NewGamePlus" ) > 0 && questLevel > 1 )
					{
						questLevel += theGame.params.GetNewGamePlusLevel();
						if( questLevel > GetWitcherPlayer().GetMaxLevel() )
						{
							questLevel = GetWitcherPlayer().GetMaxLevel();
						}
					}
					return questLevel;
				}
			}
		}
		return 0;
	}

	private function ObjectiveWorldMatches( objective : CJournalQuestObjective, questEntry : CJournalQuest ) : bool
	{
		var manager	: CCommonMapManager;
		var world	: name;
		var path	: string;

		world = objective.GetWorld();
		if( ( !IsNameValid( world ) || world == 'AN_Undefined' ) && questEntry )
		{
			world = questEntry.GetWorld();
		}
		if( ( !IsNameValid( world ) || world == 'AN_Undefined' ) )
		{
			return true;
		}
		manager = theGame.GetCommonMapManager();
		path = manager.GetWorldPathFromAreaType( world );
		if( path == "" )
		{
			return true;
		}
		return path == m_worldPath;
	}

	private function QuestScanCurrentState() : int
	{
		var manager			: CCommonMapManager;
		var journalManager	: CWitcherJournalManager;
		var pins			: array< SCommonMapPinInstance >;
		var pinObjective	: CJournalQuestObjective;
		var foundPending	: bool;
		var n				: int;

		if( !m_scanCurrent )
		{
			return 1;
		}

		manager = theGame.GetCommonMapManager();
		journalManager = theGame.GetJournalManager();
		pins = manager.GetMapPinInstances( m_worldPath );
		foundPending = false;
		for( n = 0; n < pins.Size(); n += 1 )
		{
			if( !manager.IsQuestPinType( pins[ n ].type ) && !IsQuestVisibleType( pins[ n ].visibleType ) )
			{
				continue;
			}
			pinObjective = (CJournalQuestObjective)journalManager.GetEntryByGuid( pins[ n ].guid );
			if( !pinObjective || pinObjective.GetParentQuest().guid != m_scanCurrent.guid )
			{
				continue;
			}
			if( IsPinPosValid( pins[ n ].position ) )
			{
				return 1;
			}
			foundPending = true;
		}
		if( foundPending )
		{
			return 0;
		}
		return 2;
	}

	private function QuestScanAbandon() : void
	{
		var journalManager		: CWitcherJournalManager;
		var currentTracked		: CJournalQuest;
		var currentObjective	: CJournalQuestObjective;

		journalManager = theGame.GetJournalManager();
		currentTracked = journalManager.GetTrackedQuest();
		currentObjective = journalManager.GetHighlightedObjective();

		m_scanActive = false;
		m_scanQueue.Clear();
		m_scanRetry.Clear();
		m_scanCurrent = NULL;
		m_savedTracked = NULL;
		m_savedHighlighted = NULL;
		m_trackedSnapshot.Clear();
		m_refreshActive = false;
		m_suppressOffTime = 0;
		SetScanSuppression( false );

		if( currentTracked )
		{
			journalManager.SetTrackedQuest( currentTracked );
			if( currentObjective )
			{
				journalManager.SetHighlightedObjective( currentObjective );
			}
		}
	}

	private function QuestScanWasOverridden( journalManager : CWitcherJournalManager ) : bool
	{
		var currentTracked : CJournalQuest;

		if( !m_scanCurrent )
		{
			return false;
		}
		currentTracked = journalManager.GetTrackedQuest();
		if( !currentTracked )
		{
			return false;
		}
		return currentTracked.guid != m_scanCurrent.guid;
	}

	private function QuestScanStep( scanState : int ) : void
	{
		var journalManager : CWitcherJournalManager;

		journalManager = theGame.GetJournalManager();

		if( QuestScanWasOverridden( journalManager ) )
		{
			QuestScanAbandon();
			return;
		}

		if( m_scanCurrent )
		{
			if( m_refreshActive )
			{
				QuestRefreshHarvest( m_scanCurrent, scanState );
			}
			else if( scanState == 1 )
			{
				QuestScanHarvest( m_scanCurrent, true );
			}
			else if( !ScanWasRetried( m_scanCurrent.guid ) )
			{
				m_scanRetry.PushBack( m_scanCurrent.guid );
				m_scanQueue.PushBack( m_scanCurrent );
			}
			else
			{
				QuestScanHarvest( m_scanCurrent, scanState == 2 );
			}
		}

		if( m_scanQueue.Size() > 0 )
		{
			m_scanCurrent = m_scanQueue[ 0 ];
			m_scanQueue.Erase( 0 );
			m_scanStepDeadline = theGame.GetEngineTimeAsSeconds() + 0.5;
			m_scanAbsenceTime = theGame.GetEngineTimeAsSeconds() + 0.2;
			journalManager.SetTrackedQuest( m_scanCurrent );
			return;
		}

		m_scanActive = false;
		journalManager.SetTrackedQuest( m_savedTracked );
		if( m_savedHighlighted )
		{
			journalManager.SetHighlightedObjective( m_savedHighlighted );
		}
		m_suppressOffTime = theGame.GetEngineTimeAsSeconds() + 1.0;
		m_scanCurrent = NULL;
		m_savedTracked = NULL;
		m_savedHighlighted = NULL;
		m_trackedSnapshot.Clear();
		m_refreshActive = false;
	}

	private function QuestScanHarvest( questEntry : CJournalQuest, pinsResolved : bool ) : void
	{
		var manager			: CCommonMapManager;
		var journalManager	: CWitcherJournalManager;
		var pins			: array< SCommonMapPinInstance >;
		var pinObjective	: CJournalQuestObjective;
		var questPhase		: CJournalQuestPhase;
		var objective		: CJournalQuestObjective;
		var cacheItem		: SModernCompassQuestPin;
		var questTitle		: string;
		var area			: int;
		var sawInvalid		: bool;
		var hadPinHere		: bool;
		var worldOk			: bool;
		var questLv			: int;
		var now				: float;
		var j, k, n			: int;

		manager = theGame.GetCommonMapManager();
		journalManager = theGame.GetJournalManager();
		questTitle = GetLocStringById( questEntry.GetTitleStringId() );
		questLv = GetQuestLevel( questEntry );
		area = NameToFlashUInt( manager.GetCurrentArea() );
		sawInvalid = false;
		now = theGame.GetEngineTimeAsSeconds();

		pins = manager.GetMapPinInstances( m_worldPath );
		for( n = 0; n < pins.Size(); n += 1 )
		{
			if( !manager.IsQuestPinType( pins[ n ].type ) && !IsQuestVisibleType( pins[ n ].visibleType ) )
			{
				continue;
			}
			pinObjective = (CJournalQuestObjective)journalManager.GetEntryByGuid( pins[ n ].guid );
			if( !pinObjective || pinObjective.GetParentQuest().guid != questEntry.guid )
			{
				continue;
			}
			if( !IsPinPosValid( pins[ n ].position ) )
			{
				sawInvalid = true;
				continue;
			}
			if( QuestCacheHasObjective( pinObjective.guid ) )
			{
				continue;
			}
			if( !ObjectiveWorldMatches( pinObjective, questEntry ) )
			{
				continue;
			}
			cacheItem.objective = pinObjective;
			cacheItem.questGuid = questEntry.guid;
			cacheItem.questName = questTitle;
			cacheItem.position = pins[ n ].position;
			cacheItem.radius = pins[ n ].visibleRadius;
			cacheItem.visibleType = pins[ n ].visibleType;
			cacheItem.tag = pins[ n ].tag;
			cacheItem.pinId = (int)NameToFlashUInt( pins[ n ].tag );
			cacheItem.questLevel = questLv;
			cacheItem.questType = (int)questEntry.GetType();
			cacheItem.hasPin = true;
			cacheItem.retryable = false;
			cacheItem.nextCheck = now + 2.0;
			cacheItem.unchanged = 0;
			m_questCache.PushBack( cacheItem );
			StoreObjectivePinFacts( pinObjective, pins[ n ].position, pins[ n ].visibleRadius, area );
		}

		for( j = 0; j < questEntry.GetNumChildren(); j += 1 )
		{
			questPhase = (CJournalQuestPhase)questEntry.GetChild( j );
			if( !questPhase || journalManager.GetEntryStatus( questPhase ) != JS_Active )
			{
				continue;
			}
			for( k = 0; k < questPhase.GetNumChildren(); k += 1 )
			{
				objective = (CJournalQuestObjective)questPhase.GetChild( k );
				if( objective && journalManager.GetEntryStatus( objective ) == JS_Active && !QuestCacheHasObjective( objective.guid ) )
				{
					worldOk = ObjectiveWorldMatches( objective, questEntry );
					hadPinHere = worldOk && FactsDoesExist( ObjectiveFactKey( objective ) + "_x" )
						&& FactsQuerySum( ObjectiveFactKey( objective ) + "_w" ) == area;
					if( !worldOk && FactsDoesExist( ObjectiveFactKey( objective ) + "_x" ) )
					{
						ForgetObjectiveFacts( objective );
					}
					cacheItem.objective = objective;
					cacheItem.questGuid = questEntry.guid;
					cacheItem.questName = questTitle;
					cacheItem.visibleType = 'SideQuest';
					cacheItem.tag = '';
					cacheItem.pinId = 0;
					cacheItem.radius = 0;
					cacheItem.questLevel = questLv;
					cacheItem.questType = (int)questEntry.GetType();
					cacheItem.hasPin = false;
					cacheItem.retryable = !pinsResolved || sawInvalid || now < m_scanTrustTime || hadPinHere;
					cacheItem.scanPos = thePlayer.GetWorldPosition();
					cacheItem.scanTime = now;
					cacheItem.nextCheck = 0;
					cacheItem.unchanged = 0;
					m_questCache.PushBack( cacheItem );
					if( pinsResolved && !sawInvalid && now >= m_scanTrustTime && !hadPinHere )
					{
						StoreObjectiveNoPinFact( objective, area );
					}
				}
			}
		}
	}

	private function ObjectiveFactKey( objective : CJournalQuestObjective ) : string
	{
		var parentQuest : CJournalQuest;

		parentQuest = objective.GetParentQuest();
		return "MCN6_RM_" + parentQuest.GetTitleStringId() + "_" + objective.GetTitleStringId() + "_" + objective.GetOrder();
	}

	private function EncodeFactCoord( value : float ) : int
	{
		return (int)( ( value + 8000.0 ) * 2.0 );
	}

	private function DecodeFactCoord( value : int ) : float
	{
		return value / 2.0 - 8000.0;
	}

	private function StoreObjectivePinFacts( objective : CJournalQuestObjective, position : Vector, radius : float, area : int ) : void
	{
		var key : string;

		if( !objective )
		{
			return;
		}
		key = ObjectiveFactKey( objective );

		FactsSet( key + "_x", EncodeFactCoord( position.X ) );
		FactsSet( key + "_y", EncodeFactCoord( position.Y ) );
		FactsSet( key + "_r", (int)radius );
		FactsSet( key + "_w", area );
	}

	private function StoreObjectiveNoPinFact( objective : CJournalQuestObjective, area : int ) : void
	{
		var key : string;

		if( !objective )
		{
			return;
		}
		key = ObjectiveFactKey( objective );
		FactsSet( key + "_n", area );
	}

	private function ForgetObjectiveFacts( objective : CJournalQuestObjective ) : void
	{
		var key : string;

		if( !objective )
		{
			return;
		}
		key = ObjectiveFactKey( objective );
		FactsRemove( key + "_x" );
		FactsRemove( key + "_y" );
		FactsRemove( key + "_r" );
		FactsRemove( key + "_w" );
		FactsRemove( key + "_n" );
	}

	private function SeedQuestCacheFromFacts() : int
	{
		var journalManager	: CWitcherJournalManager;
		var questsList		: array< CJournalBase >;
		var questEntry		: CJournalQuest;
		var questPhase		: CJournalQuestPhase;
		var objective		: CJournalQuestObjective;
		var cacheItem		: SModernCompassQuestPin;
		var questTitle		: string;
		var key				: string;
		var activeQuests	: int;
		var area			: int;
		var seeded			: int;
		var seededPins		: int;
		var questLv			: int;
		var i, j, k			: int;
		var manager			: CCommonMapManager;

		manager = theGame.GetCommonMapManager();
		area = NameToFlashUInt( manager.GetCurrentArea() );
		if( m_worldPath == "" || manager.GetWorldPathFromAreaType( manager.GetCurrentArea() ) != m_worldPath )
		{
			LogChannel( 'ModernCompass', "seed skipped: area=" + area + " world=" + m_worldPath );
			return 0;
		}
		seeded = 0;
		seededPins = 0;

		journalManager = theGame.GetJournalManager();
		journalManager.GetActivatedOfType( 'CJournalQuest', questsList );
		activeQuests = 0;

		for( i = 0; i < questsList.Size(); i += 1 )
		{
			questEntry = (CJournalQuest)questsList[ i ];
			if( !questEntry || journalManager.GetEntryStatus( questEntry ) != JS_Active )
			{
				continue;
			}
			activeQuests += 1;
			questTitle = GetLocStringById( questEntry.GetTitleStringId() );
			questLv = GetQuestLevel( questEntry );

			for( j = 0; j < questEntry.GetNumChildren(); j += 1 )
			{
				questPhase = (CJournalQuestPhase)questEntry.GetChild( j );
				if( !questPhase || journalManager.GetEntryStatus( questPhase ) != JS_Active )
				{
					continue;
				}
				for( k = 0; k < questPhase.GetNumChildren(); k += 1 )
				{
					objective = (CJournalQuestObjective)questPhase.GetChild( k );
					if( !objective || journalManager.GetEntryStatus( objective ) != JS_Active )
					{
						continue;
					}
					if( QuestCacheHasObjective( objective.guid ) )
					{
						continue;
					}
					key = ObjectiveFactKey( objective );
					cacheItem.objective = objective;
					cacheItem.questGuid = questEntry.guid;
					cacheItem.questName = questTitle;
					cacheItem.questLevel = questLv;
					cacheItem.questType = (int)questEntry.GetType();
					cacheItem.visibleType = 'SideQuest';
					cacheItem.tag = '';
					cacheItem.retryable = false;
					cacheItem.nextCheck = 0;
					cacheItem.unchanged = 0;
					if( ObjectiveWorldMatches( objective, questEntry ) && FactsDoesExist( key + "_x" ) && FactsQuerySum( key + "_w" ) == area )
					{
						cacheItem.position = Vector(
							DecodeFactCoord( FactsQuerySum( key + "_x" ) ),
							DecodeFactCoord( FactsQuerySum( key + "_y" ) ),
							0 );
						if( !IsPinPosValid( cacheItem.position ) )
						{
							LogChannel( 'ModernCompass', "seed bad pos: " + key + " rawX=" + FactsQuerySum( key + "_x" ) );
							continue;
						}
						cacheItem.hasPin = true;
						cacheItem.pinId = objective.GetTitleStringId();
						cacheItem.radius = FactsQuerySum( key + "_r" );
					}
					else if( FactsDoesExist( key + "_n" ) && FactsQuerySum( key + "_n" ) == area )
					{
						cacheItem.hasPin = false;
						cacheItem.pinId = 0;
						cacheItem.radius = 0;
					}
					else
					{
						continue;
					}
					m_questCache.PushBack( cacheItem );
					seeded += 1;
					if( cacheItem.hasPin )
					{
						seededPins += 1;
					}
				}
			}
		}

		LogChannel( 'ModernCompass', "seed: area=" + area + " active=" + activeQuests + " seeded=" + seeded + " pins=" + seededPins );
		return activeQuests;
	}

	private function SetScanSuppression( on : bool ) : void
	{
		var witcher : W3PlayerWitcher;

		witcher = GetWitcherPlayer();
		if( witcher )
		{
			witcher.modernCompassScanning = on;
		}
	}

	public function GetQuestCacheInfo() : string
	{
		var i, withPin, inRange : int;
		var playerPos	: Vector;
		var distance	: float;
		var key			: string;
		var factX		: int;

		playerPos = thePlayer.GetWorldPosition();
		for( i = 0; i < m_questCache.Size(); i += 1 )
		{
			if( m_questCache[ i ].hasPin )
			{
				withPin += 1;
				distance = VecDistance2D( playerPos, m_questCache[ i ].position );
				if( distance <= m_rangeQuests )
				{
					inRange += 1;
				}
				key = ObjectiveFactKey( m_questCache[ i ].objective );
				factX = FactsQuerySum( key + "_x" );
				LogChannel( 'ModernCompass', "cache[" + i + "] key=" + key
					+ " cacheX=" + m_questCache[ i ].position.X + " cacheY=" + m_questCache[ i ].position.Y
					+ " factDecX=" + DecodeFactCoord( factX ) + " factW=" + FactsQuerySum( key + "_w" )
					+ " d=" + distance + " q=" + m_questCache[ i ].questName );
			}
		}
		return "cache=" + m_questCache.Size() + " pins=" + withPin + " inRange=" + inRange
			+ " loaded=" + m_questCacheLoaded + " world=" + m_worldPath;
	}

	private function AppendQuestCacheMarkers( out markersArray : CScriptedFlashArray, trackedQuest : CJournalQuest, playerPos : Vector, out count : int ) : void
	{
		var i			: int;
		var distance	: float;
		var bearing		: float;
		var markerObject : CScriptedFlashObject;

		for( i = 0; i < m_questCache.Size(); i += 1 )
		{
			if( count >= 64 )
			{
				return;
			}
			if( !m_questCache[ i ].hasPin )
			{
				continue;
			}

			if( trackedQuest && m_questCache[ i ].questGuid == trackedQuest.guid )
			{
				continue;
			}

			distance = VecDistance2D( playerPos, m_questCache[ i ].position );
			if( distance > m_rangeQuests )
			{
				continue;
			}

			bearing = VecHeading( m_questCache[ i ].position - playerPos );
			if( bearing < 0 )
			{
				bearing += 360.0;
			}

			markerObject = m_storage.CreateTempFlashObject();
			markerObject.SetMemberFlashInt( "id", m_questCache[ i ].pinId );
			markerObject.SetMemberFlashInt( "c", 1 );
			markerObject.SetMemberFlashNumber( "a", bearing );
			markerObject.SetMemberFlashNumber( "d", distance );
			markerObject.SetMemberFlashNumber( "x", m_questCache[ i ].position.X );
			markerObject.SetMemberFlashNumber( "y", m_questCache[ i ].position.Y );
			markerObject.SetMemberFlashBool( "hl", false );
			markerObject.SetMemberFlashString( "t", NameToString( m_questCache[ i ].visibleType ) );
			markerObject.SetMemberFlashString( "nm", m_questCache[ i ].questName );
			if( m_questCache[ i ].objective )
			{
				markerObject.SetMemberFlashString( "ob", GetLocStringById( m_questCache[ i ].objective.GetTitleStringId() ) );
			}
			markerObject.SetMemberFlashNumber( "r", m_questCache[ i ].radius );
			if( m_questCache[ i ].questLevel > 0 )
			{
				markerObject.SetMemberFlashInt( "lv", m_questCache[ i ].questLevel - thePlayer.GetLevel() );
			}
			markerObject.SetMemberFlashInt( "qt", m_questCache[ i ].questType );
			markersArray.PushBackFlashObject( markerObject );

			count += 1;
		}
	}

	private function MarkerRangeFor( category : int ) : float
	{
		if( category == 2 )
		{
			return m_rangeEnemies;
		}
		if( category == 3 )
		{
			return m_rangeHerbs;
		}
		if( category == 4 )
		{
			return m_rangePOI;
		}
		if( category == 5 )
		{
			return m_rangeNPCs;
		}
		if( category == 6 )
		{
			return m_rangeSignposts;
		}
		if( category == 10 )
		{
			return m_rangeBoats;
		}
		return 100000;
	}

	private function SendMarkers() : void
	{
		var manager			: CCommonMapManager;
		var journalManager	: CWitcherJournalManager;
		var trackedQuest	: CJournalQuest;
		var pins			: array< SCommonMapPinInstance >;
		var pin				: SCommonMapPinInstance;
		var markersArray	: CScriptedFlashArray;
		var playerPos		: Vector;
		var dTypes			: array< name >;
		var dIdx			: array< int >;
		var dCat			: array< int >;
		var dDist			: array< float >;
		var distance		: float;
		var i, category		: int;
		var t, found		: int;
		var count			: int;

		if( !m_storage )
		{
			return;
		}
		if( m_worldPath == "" )
		{
			RefreshWorldPath();
		}

		manager = theGame.GetCommonMapManager();
		journalManager = theGame.GetJournalManager();
		if( m_scanActive && m_savedTracked )
		{
			trackedQuest = m_savedTracked;
		}
		else
		{
			trackedQuest = journalManager.GetTrackedQuest();
		}
		playerPos = thePlayer.GetWorldPosition();

		pins = manager.GetMapPinInstances( m_worldPath );
		markersArray = m_storage.CreateTempFlashArray();
		count = 0;

		AppendRoachMarker( markersArray, playerPos, count );

		if( m_markerMode == 1 )
		{
			for( i = 0; i < pins.Size(); i += 1 )
			{
				if( count >= 64 )
				{
					break;
				}

				pin = pins[ i ];
				category = ClassifyPin( pin, manager, journalManager, trackedQuest );
				if( category < 0 )
				{
					continue;
				}
				if( category == 0 || category == 1 || category == 8 )
				{
					if( m_scanActive && ( category == 0 || category == 1 ) )
					{
						continue;
					}
					AppendMarker( markersArray, pin, category, playerPos, count );
					continue;
				}
				distance = VecDistance2D( playerPos, pin.position );
				if( distance > MarkerRangeFor( category ) )
				{
					continue;
				}
				found = -1;
				for( t = 0; t < dTypes.Size(); t += 1 )
				{
					if( dTypes[ t ] == pin.type )
					{
						found = t;
						break;
					}
				}
				if( found < 0 )
				{
					dTypes.PushBack( pin.type );
					dIdx.PushBack( i );
					dCat.PushBack( category );
					dDist.PushBack( distance );
				}
				else if( distance < dDist[ found ] )
				{
					dIdx[ found ] = i;
					dDist[ found ] = distance;
				}
			}

			for( t = 0; t < dTypes.Size(); t += 1 )
			{
				if( count >= 64 )
				{
					break;
				}
				AppendMarker( markersArray, pins[ dIdx[ t ] ], dCat[ t ], playerPos, count );
			}
		}
		else
		{
			for( i = 0; i < pins.Size(); i += 1 )
			{
				if( count >= 64 )
				{
					break;
				}

				pin = pins[ i ];
				category = ClassifyPin( pin, manager, journalManager, trackedQuest );
				if( category < 0 || category == 2 || category == 3 )
				{
					continue;
				}
				if( m_scanActive && ( category == 0 || category == 1 ) )
				{
					continue;
				}
				AppendMarker( markersArray, pin, category, playerPos, count );
			}
			for( i = 0; i < pins.Size(); i += 1 )
			{
				if( count >= 64 )
				{
					break;
				}

				pin = pins[ i ];
				category = ClassifyPin( pin, manager, journalManager, trackedQuest );
				if( category != 2 && category != 3 )
				{
					continue;
				}
				AppendMarker( markersArray, pin, category, playerPos, count );
			}
		}

		if( m_scanActive && m_showActiveQuest )
		{
			AppendTrackedSnapshot( markersArray, playerPos, count );
		}

		if( m_showOtherQuests )
		{
			AppendQuestCacheMarkers( markersArray, trackedQuest, playerPos, count );
		}

		m_storage.SetFlashArray( "hud.compass.markers", markersArray );
	}

	private function AppendRoachMarker( out markersArray : CScriptedFlashArray, playerPos : Vector, out count : int ) : void
	{
		var horse			: CNewNPC;
		var horsePos		: Vector;
		var markerObject	: CScriptedFlashObject;
		var distance		: float;
		var bearing			: float;

		if( !m_showRoach || thePlayer.IsInState( 'HorseRiding' ) )
		{
			return;
		}

		horse = thePlayer.GetHorseWithInventory();
		if( !horse || !horse.IsAlive() )
		{
			return;
		}

		horsePos = horse.GetWorldPosition();
		distance = VecDistance2D( playerPos, horsePos );
		if( distance > m_rangeRoach )
		{
			return;
		}

		bearing = VecHeading( horsePos - playerPos );
		if( bearing < 0 )
		{
			bearing += 360.0;
		}

		markerObject = m_storage.CreateTempFlashObject();
		markerObject.SetMemberFlashInt( "id", ROACH_MARKER_ID );
		markerObject.SetMemberFlashInt( "c", 9 );
		markerObject.SetMemberFlashNumber( "a", bearing );
		markerObject.SetMemberFlashNumber( "d", distance );
		markerObject.SetMemberFlashNumber( "x", horsePos.X );
		markerObject.SetMemberFlashNumber( "y", horsePos.Y );
		markerObject.SetMemberFlashBool( "hl", false );
		markerObject.SetMemberFlashString( "t", "Horse" );
		markersArray.PushBackFlashObject( markerObject );

		count += 1;
	}

	private function ClassifyPin( pin : SCommonMapPinInstance, manager : CCommonMapManager, journalManager : CWitcherJournalManager, trackedQuest : CJournalQuest ) : int
	{
		var objective : CJournalQuestObjective;

		if( manager.IsQuestPinType( pin.type ) || IsQuestVisibleType( pin.visibleType ) )
		{
			if( trackedQuest )
			{
				objective = (CJournalQuestObjective)journalManager.GetEntryByGuid( pin.guid );
				if( objective && objective.GetParentQuest().guid == trackedQuest.guid )
				{
					if( m_showActiveQuest )
					{
						return 0;
					}
					return -1;
				}
			}
			if( m_showOtherQuests )
			{
				return 1;
			}
			return -1;
		}

		if( IsQuestAvailableType( pin.type ) || IsQuestAvailableType( pin.visibleType ) )
		{
			if( m_showQuestGivers )
			{
				return 8;
			}
			return -1;
		}

		if( pin.type == 'Boat' || pin.visibleType == 'Boat' )
		{
			if( m_showBoats )
			{
				return 10;
			}
			return -1;
		}

		if( pin.isDisabled )
		{
			return -1;
		}

		if( pin.type == 'Enemy' || pin.type == 'EnemyDead' )
		{
			if( m_showEnemies )
			{
				return 2;
			}
			return -1;
		}
		if( pin.type == 'Herb' )
		{
			if( m_showHerbs )
			{
				return 3;
			}
			return -1;
		}

		if( !pin.isDiscovered && !pin.isKnown )
		{
			return -1;
		}
		if( pin.visibleType == 'NotDiscoveredPOI' )
		{
			if( m_showPOI && manager.CanShowKnownEntities() )
			{
				return 4;
			}
			return -1;
		}

		if( pin.type == 'NPC' || pin.type == 'Companion' || IsServicePinType( pin.type ) )
		{
			if( m_showNPCs )
			{
				return 5;
			}
			return -1;
		}
		if( pin.type == 'RoadSign' )
		{
			if( m_showSignposts )
			{
				return 6;
			}
			return -1;
		}
		if( pin.type == 'Harbor' )
		{
			if( thePlayer.IsSailing() )
			{
				return 11;
			}
			return -1;
		}
		if( manager.IsUserPinType( pin.type ) )
		{
			if( m_showUserPins )
			{
				return 7;
			}
			return -1;
		}
		if( IsPOIPinType( pin.type ) )
		{
			if( m_showPOI )
			{
				return 4;
			}
			return -1;
		}

		return -1;
	}

	private function IsQuestVisibleType( pinType : name ) : bool
	{
		return pinType == 'StoryQuest'
			|| pinType == 'ChapterQuest'
			|| pinType == 'SideQuest'
			|| pinType == 'MonsterQuest'
			|| pinType == 'TreasureQuest'
			|| pinType == 'QuestReturn'
			|| pinType == 'HorseRace'
			|| pinType == 'BoatRace'
			|| pinType == 'QuestBelgard'
			|| pinType == 'QuestCoronata'
			|| pinType == 'QuestVermentino';
	}

	private function IsQuestAvailableType( pinType : name ) : bool
	{
		return pinType == 'QuestAvailable'
			|| pinType == 'QuestAvailableHoS'
			|| pinType == 'QuestAvailableBaW';
	}

	private function IsServicePinType( pinType : name ) : bool
	{
		return pinType == 'Shopkeeper'
			|| pinType == 'Blacksmith'
			|| pinType == 'Armorer'
			|| pinType == 'Alchemic'
			|| pinType == 'Herbalist'
			|| pinType == 'Innkeeper'
			|| pinType == 'Enchanter'
			|| pinType == 'Hairdresser'
			|| pinType == 'Prostitute'
			|| pinType == 'NoticeBoard'
			|| pinType == 'NoticeBoardFull'
			|| pinType == 'WineMerchant'
			|| pinType == 'DyeMerchant'
			|| pinType == 'Archmaster'
			|| pinType == 'Cammerlengo'
			|| pinType == 'BoatBuilder'
			|| pinType == 'Torch'
			|| pinType == 'Entrance'
			|| pinType == 'Whetstone'
			|| pinType == 'AlchemyTable'
			|| pinType == 'ArmorRepairTable'
			|| pinType == 'MutagenDismantle'
			|| pinType == 'Stables'
			|| pinType == 'Bookshelf'
			|| pinType == 'Bed'
			|| pinType == 'PlayerStash';
	}

	private function IsPOIPinType( pinType : name ) : bool
	{
		return pinType == 'MonsterNest'
			|| pinType == 'InfestedVineyard'
			|| pinType == 'PlaceOfPower'
			|| pinType == 'TreasureHuntMappin'
			|| pinType == 'SpoilsOfWar'
			|| pinType == 'BanditCamp'
			|| pinType == 'BanditCampfire'
			|| pinType == 'BossAndTreasure'
			|| pinType == 'Contraband'
			|| pinType == 'ContrabandShip'
			|| pinType == 'RescuingTown'
			|| pinType == 'DungeonCrawl'
			|| pinType == 'Hideout'
			|| pinType == 'Plegmund'
			|| pinType == 'KnightErrant'
			|| pinType == 'WineContract'
			|| pinType == 'SignalingStake'
			|| pinType == 'MagicLamp'
			|| pinType == 'Rift'
			|| pinType == 'Teleport'
			|| pinType == 'WitcherHouse'
			|| pinType == 'PlayerStashDiscoverable'
			|| pinType == 'PointOfInterestMappin';
	}

	private function AppendMarker( out markersArray : CScriptedFlashArray, pin : SCommonMapPinInstance, category : int, playerPos : Vector, out count : int ) : void
	{
		var markerObject	: CScriptedFlashObject;
		var journalManager	: CWitcherJournalManager;
		var objective		: CJournalQuestObjective;
		var parentQuest		: CJournalQuest;
		var distance		: float;
		var bearing			: float;
		var iconType		: name;

		distance = VecDistance2D( playerPos, pin.position );

		if( category == 1 && distance > m_rangeQuests )
		{
			return;
		}
		if( category == 2 && distance > m_rangeEnemies )
		{
			return;
		}
		if( category == 3 && distance > m_rangeHerbs )
		{
			return;
		}
		if( category == 4 && distance > m_rangePOI )
		{
			return;
		}
		if( category == 5 && distance > m_rangeNPCs )
		{
			return;
		}
		if( category == 6 && distance > m_rangeSignposts )
		{
			return;
		}
		if( category == 8 && distance > m_rangeQuestGivers )
		{
			return;
		}
		if( category == 10 && distance > m_rangeBoats )
		{
			return;
		}

		bearing = VecHeading( pin.position - playerPos );
		if( bearing < 0 )
		{
			bearing += 360.0;
		}

		iconType = pin.visibleType;
		if( !IsNameValid( iconType ) )
		{
			iconType = pin.type;
		}

		markerObject = m_storage.CreateTempFlashObject();
		markerObject.SetMemberFlashInt( "id", pin.id );
		markerObject.SetMemberFlashInt( "c", category );
		markerObject.SetMemberFlashNumber( "a", bearing );
		markerObject.SetMemberFlashNumber( "d", distance );
		markerObject.SetMemberFlashNumber( "x", pin.position.X );
		markerObject.SetMemberFlashNumber( "y", pin.position.Y );
		markerObject.SetMemberFlashBool( "hl", pin.isHighlighted );
		markerObject.SetMemberFlashString( "t", NameToString( iconType ) );

		if( category == 0 || category == 1 )
		{
			markerObject.SetMemberFlashNumber( "r", pin.visibleRadius );
		}

		if( category == 0 )
		{
			journalManager = theGame.GetJournalManager();
			objective = (CJournalQuestObjective)journalManager.GetEntryByGuid( pin.guid );
			if( objective )
			{
				parentQuest = objective.GetParentQuest();
				if( parentQuest )
				{
					markerObject.SetMemberFlashString( "nm", GetLocStringById( parentQuest.GetTitleStringId() ) );
				}
				markerObject.SetMemberFlashString( "ob", GetLocStringById( objective.GetTitleStringId() ) );
			}
		}

		markersArray.PushBackFlashObject( markerObject );

		count += 1;
	}

	private function QuickTrackKeyCode() : int
	{
		var pcKeys : array< EInputKey >;

		theInput.GetPCKeysForAction( 'TrackQuest', pcKeys );
		if( pcKeys.Size() > 0 )
		{
			return (int)pcKeys[ 0 ];
		}
		return -1;
	}

	private function QuickTrackTick( heading : float, playerPos : Vector, visible : bool, now : float ) : void
	{
		var actionValue	: float;

		if( !m_quickTrackOn || !visible || m_scanActive || m_suppressOffTime > 0 )
		{
			m_qtHoldStart = 0;
			return;
		}
		actionValue = theInput.GetActionValue( 'TrackQuest' );
		if( actionValue <= 0 )
		{
			m_qtHoldStart = 0;
			m_qtLatched = false;
			return;
		}
		if( m_qtLatched )
		{
			return;
		}
		if( m_qtHoldStart <= 0 )
		{
			m_qtHoldStart = now;
			return;
		}
		if( now - m_qtHoldStart < 0.3 )
		{
			return;
		}
		if( !QuickTrackPickTarget( heading, playerPos ) )
		{
			return;
		}
		m_qtLatched = true;
		m_qtHoldStart = 0;
		theGame.GetJournalManager().SetTrackedQuest( m_qtQuest );
		if( m_qtObjective )
		{
			theGame.GetJournalManager().SetHighlightedObjective( m_qtObjective );
		}
		m_qtQuest = NULL;
		m_qtObjective = NULL;
	}

	private function QuickTrackCenterDiff( heading : float, playerPos : Vector, targetPos : Vector, radius : float ) : float
	{
		var bearing : float;

		if( radius > 0 && VecDistance2D( playerPos, targetPos ) <= radius )
		{
			return 0;
		}
		bearing = VecHeading( targetPos - playerPos );
		if( bearing < 0 )
		{
			bearing += 360.0;
		}
		return AbsF( AngleDistance( heading, bearing ) );
	}

	private function QuickTrackInRange( playerPos : Vector, targetPos : Vector, radius : float ) : bool
	{
		var distance : float;

		distance = VecDistance2D( playerPos, targetPos );
		if( radius > 0 && distance <= radius )
		{
			return true;
		}
		return distance <= m_rangeQuests;
	}

	private function QuickTrackPickTarget( heading : float, playerPos : Vector ) : bool
	{
		var manager			: CCommonMapManager;
		var journalManager	: CWitcherJournalManager;
		var trackedQuest	: CJournalQuest;
		var pins			: array< SCommonMapPinInstance >;
		var pinObjective	: CJournalQuestObjective;
		var parentQuest		: CJournalQuest;
		var diff			: float;
		var bestDiff		: float;
		var trackedDiff		: float;
		var i, k			: int;

		journalManager = theGame.GetJournalManager();
		manager = theGame.GetCommonMapManager();
		trackedQuest = journalManager.GetTrackedQuest();
		bestDiff = 4.0;
		trackedDiff = 360.0;
		m_qtQuest = NULL;
		m_qtObjective = NULL;

		pins = manager.GetMapPinInstances( m_worldPath );
		for( k = 0; k < pins.Size(); k += 1 )
		{
			if( !manager.IsQuestPinType( pins[ k ].type ) && !IsQuestVisibleType( pins[ k ].visibleType ) )
			{
				continue;
			}
			if( !IsPinPosValid( pins[ k ].position ) )
			{
				continue;
			}
			pinObjective = (CJournalQuestObjective)journalManager.GetEntryByGuid( pins[ k ].guid );
			if( !pinObjective )
			{
				continue;
			}
			parentQuest = pinObjective.GetParentQuest();
			if( !parentQuest )
			{
				continue;
			}
			diff = QuickTrackCenterDiff( heading, playerPos, pins[ k ].position, pins[ k ].visibleRadius );
			if( trackedQuest && parentQuest.guid == trackedQuest.guid )
			{
				if( diff < trackedDiff )
				{
					trackedDiff = diff;
				}
				continue;
			}
			if( !QuickTrackInRange( playerPos, pins[ k ].position, pins[ k ].visibleRadius ) )
			{
				continue;
			}
			if( diff < bestDiff )
			{
				bestDiff = diff;
				m_qtQuest = parentQuest;
				m_qtObjective = pinObjective;
			}
		}

		for( i = 0; i < m_questCache.Size(); i += 1 )
		{
			if( !m_questCache[ i ].hasPin || !m_questCache[ i ].objective )
			{
				continue;
			}
			parentQuest = m_questCache[ i ].objective.GetParentQuest();
			if( !parentQuest )
			{
				continue;
			}
			if( trackedQuest && parentQuest.guid == trackedQuest.guid )
			{
				continue;
			}
			if( !QuickTrackInRange( playerPos, m_questCache[ i ].position, m_questCache[ i ].radius ) )
			{
				continue;
			}
			diff = QuickTrackCenterDiff( heading, playerPos, m_questCache[ i ].position, m_questCache[ i ].radius );
			if( diff < bestDiff )
			{
				bestDiff = diff;
				m_qtQuest = parentQuest;
				m_qtObjective = m_questCache[ i ].objective;
			}
		}

		if( !m_qtQuest )
		{
			return false;
		}
		if( trackedDiff < bestDiff )
		{
			m_qtQuest = NULL;
			m_qtObjective = NULL;
			return false;
		}
		return true;
	}

	private function GetSettingFloat( varName : name, defaultValue : float ) : float
	{
		var stringValue	: string;
		var floatValue	: float;

		stringValue = ModernCompassReadVar( theGame.GetInGameConfigWrapper(), varName );
		floatValue = StringToFloat( stringValue, defaultValue );
		if( floatValue <= 0 )
		{
			floatValue = defaultValue;
		}
		return floatValue;
	}

	private function GetSettingRange( varName : name, defaultValue : float ) : float
	{
		var stringValue : string;

		stringValue = ModernCompassReadVar( theGame.GetInGameConfigWrapper(), varName );
		if( stringValue == "" )
		{
			return defaultValue;
		}
		return StringToFloat( stringValue, defaultValue );
	}

	private function GetSettingBool( varName : name, defaultValue : bool ) : bool
	{
		var stringValue : string;

		stringValue = ModernCompassReadVar( theGame.GetInGameConfigWrapper(), varName );
		if( stringValue == "" )
		{
			return defaultValue;
		}
		return stringValue == "true";
	}

	private function GetSettingInt( varName : name, defaultValue : int ) : int
	{
		var stringValue : string;

		stringValue = ModernCompassReadVar( theGame.GetInGameConfigWrapper(), varName );
		if( stringValue == "" )
		{
			return defaultValue;
		}
		return StringToInt( stringValue, defaultValue );
	}

	private function RefreshSettings() : void
	{
		m_enabled			= GetSettingBool( 'MCNEnabled', true );
		m_showMode			= GetSettingInt( 'MCNShowMode', 0 );
		m_showLinger		= GetSettingRange( 'MCNShowLinger', 10 );
		m_markerMode		= GetSettingInt( 'MCNMarkerMode', 0 );
		m_hideInCombat		= GetSettingBool( 'MCNHideInCombat', true );
		m_showActiveQuest	= GetSettingBool( 'MCNActiveQuest', true );
		m_showOtherQuests	= GetSettingBool( 'MCNOtherQuests', true );
		m_showHerbs			= GetSettingBool( 'MCNHerbs', true );
		m_showEnemies		= GetSettingBool( 'MCNEnemies', true );
		m_showPOI			= GetSettingBool( 'MCNPOI', true );
		m_showNPCs			= GetSettingBool( 'MCNNPCs', true );
		m_showSignposts		= GetSettingBool( 'MCNSignposts', true );
		m_showUserPins		= GetSettingBool( 'MCNUserPins', true );
		m_showQuestGivers	= GetSettingBool( 'MCNQuestGivers', true );
		m_showRoach			= GetSettingBool( 'MCNRoach', true );
		m_showBoats			= GetSettingBool( 'MCNBoats', true );
		m_rangeBoats		= GetSettingRange( 'MCNRangeBoats', 50 );
		m_showCenterName	= GetSettingBool( 'MCNCenterName', true );
		m_rangeQuests		= GetSettingRange( 'MCNRangeQuests', 150 );
		m_rangeHerbs		= GetSettingRange( 'MCNRangeHerbs', 50 );
		m_rangeEnemies		= GetSettingRange( 'MCNRangeEnemies', 50 );
		m_rangePOI			= GetSettingRange( 'MCNRangePOI', 120 );
		m_rangeNPCs			= GetSettingRange( 'MCNRangeNPCs', 75 );
		m_rangeSignposts	= GetSettingRange( 'MCNRangeSignposts', 100 );
		m_rangeQuestGivers	= GetSettingRange( 'MCNRangeGivers', 150 );
		m_rangeRoach		= GetSettingRange( 'MCNRangeRoach', 100 );
		m_wtMode			= GetSettingInt( 'MCNWeatherTime', 0 );
		m_clockMode			= GetSettingInt( 'MCNClock', 0 );
		m_showBuffedMonster	= GetSettingBool( 'MCNBuffedMonster', true );
		m_quickTrackOn		= GetSettingBool( 'MCNQuickTrack', true ) && GetSettingBool( 'MCNCenterName', true );
	}

	private function SendLayoutConfig() : void
	{
		var configObject : CScriptedFlashObject;

		configObject = m_storage.CreateTempFlashObject();
		configObject.SetMemberFlashInt( "pos", GetSettingInt( 'MCNPosition', 0 ) );
		configObject.SetMemberFlashNumber( "scale", GetSettingFloat( 'MCNScale', 70 ) / 100 );
		configObject.SetMemberFlashNumber( "heightPct", GetSettingFloat( 'MCNHeight', 70 ) / 100 );
		configObject.SetMemberFlashNumber( "opacity", GetSettingFloat( 'MCNOpacity', 75 ) / 100 );
		configObject.SetMemberFlashNumber( "widthPct", GetSettingFloat( 'MCNWidth', 30 ) / 100 );
		configObject.SetMemberFlashNumber( "offX", GetSettingRange( 'MCNOffsetX', 0 ) );
		configObject.SetMemberFlashNumber( "offY", GetSettingRange( 'MCNOffsetY', 0 ) );
		configObject.SetMemberFlashBool( "showDist", GetSettingBool( 'MCNShowDistance', true ) );
		configObject.SetMemberFlashNumber( "distSize", GetSettingFloat( 'MCNDistSize', 100 ) / 100 );
		configObject.SetMemberFlashInt( "distPos", GetSettingInt( 'MCNDistPos', 0 ) );
		configObject.SetMemberFlashBool( "showCtr", GetSettingBool( 'MCNCenterName', true ) );
		configObject.SetMemberFlashInt( "ctrPos", GetSettingInt( 'MCNCenterPos', 1 ) );
		configObject.SetMemberFlashNumber( "ctrSize", GetSettingFloat( 'MCNCenterSize', 150 ) / 100 );
		configObject.SetMemberFlashBool( "showObj", GetSettingBool( 'MCNObjName', true ) );
		configObject.SetMemberFlashInt( "objPos", GetSettingInt( 'MCNObjPos', 0 ) );
		configObject.SetMemberFlashNumber( "objSize", GetSettingFloat( 'MCNObjSize', 150 ) / 100 );
		configObject.SetMemberFlashBool( "qtOn", m_quickTrackOn );
		configObject.SetMemberFlashInt( "qtKey", QuickTrackKeyCode() );
		configObject.SetMemberFlashBool( "pinOn", GetSettingBool( 'MCNPinEnabled', true ) );
		configObject.SetMemberFlashInt( "pinMode", GetSettingInt( 'MCNPinMode', 0 ) );
		configObject.SetMemberFlashNumber( "pinRange", GetSettingFloat( 'MCNPinRange', 5 ) );
		configObject.SetMemberFlashInt( "qcMode", GetSettingInt( 'MCNQuestColor', 1 ) );
		configObject.SetMemberFlashInt( "wtMode", GetSettingInt( 'MCNWeatherTime', 0 ) );
		m_storage.SetFlashObject( "hud.compass.config", configObject );
	}
}

function ModernCompassApplyDefaultSettings() : void
{
	var config : CInGameConfigWrapper;
	var wrote : bool;

	config = theGame.GetInGameConfigWrapper();
	wrote = false;

	wrote = ModernCompassEnsureDefault( config, 'MCNGeneral', 'MCNEnabled', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNGeneral', 'MCNMarkerMode', "0" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNGeneral', 'MCNPinEnabled', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNGeneral', 'MCNPinMode', "0" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNGeneral', 'MCNPinRange', "5" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNGeneral', 'MCNShowMode', "0" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNGeneral', 'MCNShowLinger', "10" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNGeneral', 'MCNHideInCombat', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNGeneral', 'MCNWeatherTime', "0" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNGeneral', 'MCNClock', "0" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNGeneral', 'MCNBuffedMonster', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNLayout', 'MCNPosition', "0" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNLayout', 'MCNScale', "70" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNLayout', 'MCNHeight', "70" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNLayout', 'MCNOpacity', "75" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNLayout', 'MCNWidth', "30" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNLayout', 'MCNOffsetX', "0", true ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNLayout', 'MCNOffsetY', "40", true ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNTexts', 'MCNShowDistance', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNTexts', 'MCNDistSize', "100" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNTexts', 'MCNDistPos', "0" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNTexts', 'MCNCenterName', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNTexts', 'MCNCenterPos', "1" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNTexts', 'MCNCenterSize', "150" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNTexts', 'MCNObjName', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNTexts', 'MCNObjPos', "0" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNTexts', 'MCNObjSize', "150" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNQuests', 'MCNQuestColor', "1" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNQuests', 'MCNQuickTrack', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNQuests', 'MCNActiveQuest', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNQuests', 'MCNOtherQuests', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNQuests', 'MCNRangeQuests', "150" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNQuests', 'MCNQuestGivers', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNQuests', 'MCNRangeGivers', "150" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNMarkers', 'MCNHerbs', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNMarkers', 'MCNRangeHerbs', "50" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNMarkers', 'MCNEnemies', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNMarkers', 'MCNRangeEnemies', "50" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNMarkers', 'MCNPOI', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNMarkers', 'MCNRangePOI', "120" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNMarkers', 'MCNNPCs', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNMarkers', 'MCNRangeNPCs', "75" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNMarkers', 'MCNSignposts', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNMarkers', 'MCNRangeSignposts', "100" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNMarkers', 'MCNBoats', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNMarkers', 'MCNRangeBoats', "50" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNMarkers', 'MCNUserPins', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNMarkers', 'MCNRoach', "true" ) || wrote;
	wrote = ModernCompassEnsureDefault( config, 'MCNMarkers', 'MCNRangeRoach', "100" ) || wrote;

	if( wrote )
	{
		theGame.SaveUserSettings();
	}
}

function ModernCompassReadVar( config : CInGameConfigWrapper, varName : name ) : string
{
	var stringValue : string;

	stringValue = config.GetVarValue( 'MCNGeneral', varName );
	if( stringValue != "" )
	{
		return stringValue;
	}
	stringValue = config.GetVarValue( 'MCNLayout', varName );
	if( stringValue != "" )
	{
		return stringValue;
	}
	stringValue = config.GetVarValue( 'MCNTexts', varName );
	if( stringValue != "" )
	{
		return stringValue;
	}
	stringValue = config.GetVarValue( 'MCNQuests', varName );
	if( stringValue != "" )
	{
		return stringValue;
	}
	return config.GetVarValue( 'MCNMarkers', varName );
}

function ModernCompassEnsureDefault( config : CInGameConfigWrapper, groupName : name, varName : name, defaultValue : string, optional allowNegative : bool ) : bool
{
	var current : string;

	current = ModernCompassReadVar( config, varName );
	if( current == "" || ( !allowNegative && current == "-1" ) )
	{
		config.SetVarValue( groupName, varName, defaultValue );
		return true;
	}
	return false;
}

function ModernCompassIsScanning() : bool
{
	var witcher : W3PlayerWitcher;

	witcher = GetWitcherPlayer();
	if( witcher )
	{
		return witcher.modernCompassScanning;
	}
	return false;
}

function ModernCompassBoolText( value : bool ) : string
{
	if( value )
	{
		return "1";
	}
	return "0";
}

exec function compasspins( optional range : float )
{
	var manager		: CCommonMapManager;
	var pins		: array< SCommonMapPinInstance >;
	var playerPos	: Vector;
	var distance	: float;
	var i, shown	: int;
	var lineText	: string;
	var hud			: CR4ScriptedHud;

	if( range <= 0 )
	{
		range = 300;
	}

	manager = theGame.GetCommonMapManager();
	pins = manager.GetMapPinInstances( manager.GetWorldPathFromAreaType( manager.GetCurrentArea() ) );
	playerPos = thePlayer.GetWorldPosition();
	hud = (CR4ScriptedHud)theGame.GetHud();
	shown = 0;

	for( i = 0; i < pins.Size(); i += 1 )
	{
		distance = VecDistance2D( playerPos, pins[ i ].position );
		if( distance > range )
		{
			continue;
		}
		lineText = "pin type=" + NameToString( pins[ i ].type )
			+ " vis=" + NameToString( pins[ i ].visibleType )
			+ " d=" + RoundF( distance )
			+ " disabled=" + ModernCompassBoolText( pins[ i ].isDisabled )
			+ " disc=" + ModernCompassBoolText( pins[ i ].isDiscovered )
			+ " known=" + ModernCompassBoolText( pins[ i ].isKnown );
		LogChannel( 'ModernCompass', lineText );
		shown += 1;
	}
	if( hud )
	{
		hud.HudConsoleMsg( "compasspins: " + shown + " pins within " + RoundF( range ) + "m (see scriptslog ModernCompass)" );
	}
}

