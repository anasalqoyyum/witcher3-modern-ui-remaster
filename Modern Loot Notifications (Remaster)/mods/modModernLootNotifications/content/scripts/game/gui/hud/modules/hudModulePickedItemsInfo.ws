

function ModernLootVarUnset( currentValue : string ) : bool
{
	return currentValue == "" || currentValue == "-1";
}

struct SModernLootPending
{
	var baseName	: string;
	var iconPath	: string;
	var quantity	: int;
};

class CR4HudModulePickedItemsInfo extends CR4HudModuleBase
{
	private var m_flashValueStorage	: CScriptedFlashValueStorage;
	private var m_pending			: array< SModernLootPending >;
	private var m_nextUid			: int;
	private var m_configRefresh		: int;

	event  OnConfigUI()
	{
		m_anchorName = "";
		super.OnConfigUI();

		m_flashValueStorage = GetModuleFlashValueStorage();
		m_nextUid = 0;
		m_configRefresh = 0;

		SetTickInterval( 0.1 );
		ShowElement( true, true );

		SendLayoutConfig();
		EnsureSettingsDefaults();
		SendLayoutConfig();
	}

	private function GetSettingFloat( varName : name, defaultValue : float, minValue : float, maxValue : float ) : float
	{
		var config		: CInGameConfigWrapper;
		var stringValue	: string;
		var floatValue	: float;

		config = theGame.GetInGameConfigWrapper();
		if( !config )
		{
			return defaultValue;
		}
		stringValue = config.GetVarValue( 'ModernLootNotifications', varName );
		if( ModernLootVarUnset( stringValue ) )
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

	private function GetSettingInt( varName : name, defaultValue : int, minValue : int, maxValue : int ) : int
	{
		var config		: CInGameConfigWrapper;
		var stringValue	: string;
		var intValue	: int;

		config = theGame.GetInGameConfigWrapper();
		if( !config )
		{
			return defaultValue;
		}
		stringValue = config.GetVarValue( 'ModernLootNotifications', varName );
		if( ModernLootVarUnset( stringValue ) )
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

	private function EnsureSettingDefault( varName : name, defaultValue : string ) : bool
	{
		var config		: CInGameConfigWrapper;
		var stringValue	: string;

		config = theGame.GetInGameConfigWrapper();
		if( !config )
		{
			return false;
		}
		stringValue = config.GetVarValue( 'ModernLootNotifications', varName );

		if( ModernLootVarUnset( stringValue ) )
		{
			config.SetVarValue( 'ModernLootNotifications', varName, defaultValue );
			return true;
		}
		return false;
	}

	private function EnsureSettingsDefaults() : void
	{
		var config	: CInGameConfigWrapper;
		var wrote	: bool;

		config = theGame.GetInGameConfigWrapper();
		if( !config )
		{
			return;
		}

		if( ModernLootVarUnset( config.GetVarValue( 'ModernLootNotifications', 'MLNAlign' ) ) )
		{
			config.ApplyGroupPreset( 'ModernLootNotifications', 0 );
			wrote = true;
		}

		wrote = EnsureSettingDefault( 'MLNAlign', "0" ) || wrote;
		wrote = EnsureSettingDefault( 'MLNPosX', "95" ) || wrote;
		wrote = EnsureSettingDefault( 'MLNPosY', "50" ) || wrote;
		wrote = EnsureSettingDefault( 'MLNScale', "55" ) || wrote;
		wrote = EnsureSettingDefault( 'MLNMaxVisible', "5" ) || wrote;
		wrote = EnsureSettingDefault( 'MLNHold', "2" ) || wrote;

		if( wrote )
		{
			theGame.SaveUserSettings();
		}
	}

	private function SendLayoutConfig() : void
	{
		var configObject : CScriptedFlashObject;

		if( !m_flashValueStorage )
		{
			return;
		}

		configObject = m_flashValueStorage.CreateTempFlashObject();

		configObject.SetMemberFlashNumber( "xPct", GetSettingFloat( 'MLNPosX', 95, 1, 99 ) / 100 );
		configObject.SetMemberFlashNumber( "yPct", GetSettingFloat( 'MLNPosY', 50, 1, 99 ) / 100 );
		configObject.SetMemberFlashNumber( "scale", GetSettingFloat( 'MLNScale', 55, 40, 120 ) / 100 );
		configObject.SetMemberFlashInt( "maxVisible", RoundF( GetSettingFloat( 'MLNMaxVisible', 5, 1, 8 ) ) );
		configObject.SetMemberFlashNumber( "holdMs", GetSettingFloat( 'MLNHold', 2, 1, 6 ) * 1000 );
		configObject.SetMemberFlashInt( "align", GetSettingInt( 'MLNAlign', 0, 0, 1 ) );
		m_flashValueStorage.SetFlashObject( "hud.pickeditemsinfo.config", configObject );
	}

	event OnTick( timeDelta : float )
	{
		if( !CanTick( timeDelta ) )
		{
			return true;
		}

		if( !m_flashValueStorage )
		{
			m_flashValueStorage = GetModuleFlashValueStorage();
		}

		FlushPending();

		m_configRefresh += 1;
		if( m_configRefresh >= 30 )
		{
			m_configRefresh = 0;
			SendLayoutConfig();
		}
	}

	event OnRemovePickedItemsInfoFirstItem()
	{
	}

	public function AddNotificationForItem( itemId : SItemUniqueId, quantity : int ) : void
	{
		var playerInv	: CInventoryComponent;
		var baseName	: string;
		var iconPath	: string;
		var newEntry	: SModernLootPending;
		var i			: int;

		playerInv = thePlayer.GetInventory();

		if( !playerInv || !playerInv.IsIdValid( itemId ) )
		{
			return;
		}
		if( playerInv.ItemHasTag( itemId, 'NoNotification' ) || playerInv.ItemHasTag( itemId, theGame.params.TAG_DONT_SHOW ) )
		{
			return;
		}

		baseName = GetLocStringByKeyExt( playerInv.GetItemLocalizedNameByUniqueID( itemId ) );
		if( baseName == "" )
		{
			return;
		}
		iconPath = playerInv.GetItemIconPathByUniqueID( itemId );

		if( quantity < 1 )
		{
			quantity = 1;
		}

		for( i = 0; i < m_pending.Size(); i += 1 )
		{
			if( m_pending[ i ].baseName == baseName )
			{
				m_pending[ i ].quantity += quantity;
				return;
			}
		}

		newEntry.baseName = baseName;
		newEntry.iconPath = iconPath;
		newEntry.quantity = quantity;
		m_pending.PushBack( newEntry );

		if( m_pending.Size() > 24 )
		{
			m_pending.Erase( 0 );
		}
	}

	private function FlushPending() : void
	{
		var notificationsArray	: CScriptedFlashArray;
		var notificationObject	: CScriptedFlashObject;
		var displayName			: string;
		var i					: int;

		if( m_pending.Size() == 0 || !m_flashValueStorage )
		{
			return;
		}

		if( theInput.GetContext() == 'Scene' )
		{
			return;
		}

		notificationsArray = m_flashValueStorage.CreateTempFlashArray();

		for( i = 0; i < m_pending.Size(); i += 1 )
		{
			displayName = m_pending[ i ].baseName;
			if( m_pending[ i ].quantity > 1 )
			{
				displayName += "  x" + m_pending[ i ].quantity;
			}

			notificationObject = m_flashValueStorage.CreateTempFlashObject();
			notificationObject.SetMemberFlashInt( "uid", m_nextUid );
			notificationObject.SetMemberFlashString( "itemName", displayName );
			notificationObject.SetMemberFlashString( "iconPath", "img://" + m_pending[ i ].iconPath );
			notificationsArray.PushBackFlashObject( notificationObject );

			m_nextUid += 1;
		}

		m_pending.Clear();

		m_flashValueStorage.SetFlashArray( "hud.pickeditemsinfo.loot", notificationsArray );
	}
}

function ModernLootNotify( hud : CR4ScriptedHud, data : SItemChangedData ) : bool
{
	var lootFeedModule : CR4HudModulePickedItemsInfo;

	if( !hud )
	{
		return false;
	}

	lootFeedModule = (CR4HudModulePickedItemsInfo)hud.GetHudModule( "PickedItemsInfoModule" );

	if( !lootFeedModule )
	{
		if( hud.hudModulesNames.FindFirst( 'PickedItemsInfoModule' ) == -1 )
		{
			hud.hudModulesNames.PushBack( 'PickedItemsInfoModule' );
			hud.CreateHudModule( "PickedItemsInfoModule" );
		}
		lootFeedModule = (CR4HudModulePickedItemsInfo)hud.GetHudModule( "PickedItemsInfoModule" );
	}

	if( !lootFeedModule )
	{
		return false;
	}

	lootFeedModule.AddNotificationForItem( data.ids[ 0 ], data.quantity );
	return true;
}
