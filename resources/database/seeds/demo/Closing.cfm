<cfscript>
// Two closed matters and a closure that was called off. Included by DemoData.cfm.

/** Ask to close a matter, explain what is not clear, and close it. */
function closeMatter( required string name, required string outcome, required string why ){
	var key = "closure." & arguments.name;
	if ( has( key & ".closed" ) ) {
		return;
	}
	make( key, "principal", "matter-closures", { "matterId" : idOf( "matter." & arguments.name ), "outcome" : arguments.outcome } );
	for ( var check in api( "principal", "POST", "matter-closures/#idOf( key )#/recheck" ).checks ) {
		if ( check.result != "clear" && !len( check.note ) ) {
			act( key & "." & check.checkKey, "principal", "matter-closures", idOf( key ), "explain", { "checkKey" : check.checkKey, "note" : arguments.why } );
		}
	}
	act( key & ".closed", "principal", "matter-closures", idOf( key ), "close" );
}
closeMatter( "chandra", "Settled. Keys handed over.", "Looked at and finished. Sample note." );
closeMatter( "loan", "Deed signed by both.", "Looked at and finished. Sample note." );

make( "closure.ibrahim", "principal", "matter-closures", { "matterId" : idOf( "matter.ibrahim" ), "outcome" : "Will signed." } );
act( "closure.ibrahim.off", "principal", "matter-closures", idOf( "closure.ibrahim" ), "cancel", { "reason" : "The client wants a codicil." } );
</cfscript>
