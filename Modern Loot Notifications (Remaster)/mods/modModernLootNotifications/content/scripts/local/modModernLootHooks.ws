@wrapMethod( CR4HudModuleLootFeed )
function AddItemToQueue( item : SItemChangedData )
{
	var hud : CR4ScriptedHud;

	hud = (CR4ScriptedHud)theGame.GetHud();
	if( !ModernLootNotify( hud, item ) )
	{
		wrappedMethod( item );
	}
}
