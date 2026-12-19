/** The matters module's own closing checks. See ClosureCheckRegistry. */
component singleton {

	property name="matters"  inject="MatterRepository@matters";
	property name="registry" inject="ClosureCheckRegistry@matters";

	array function check( required numeric firmId, required numeric matterId ){
		// A sub-matter with a wall is left out: counting it would tell people kept out that it exists.
		var childIds = variables.matters.unwalledIds( arguments.firmId, variables.matters.childIdsOf( arguments.firmId, arguments.matterId ) );
		var children = variables.matters.headlines( arguments.firmId, childIds );
		var openIds  = [];

		for ( var id in children ) {
			if ( children[ id ].status != "closed" ) {
				openIds.append( id );
			}
		}

		return [
			{
				"key"       : "sub_matters",
				"label"     : "Sub-matters",
				"result"    : openIds.isEmpty() ? "clear" : "attention",
				"detail"    : openIds.isEmpty() ? variables.registry.nothingFound() : "Sub-matters still open: #openIds.len()#.",
				"state"     : hash( openIds.sort( "numeric" ).toList() ),
				"matterIds" : openIds
			},
			{
				"key"    : "custody",
				"label"  : "Original documents and property",
				"result" : "confirm",
				"detail" : "Say what happened to any original documents or property held for the client, or that there were none."
			}
		];
	}

}
