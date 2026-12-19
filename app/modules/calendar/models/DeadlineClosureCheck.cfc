/** Open deadlines and court proceedings, for closing a matter. See ClosureCheckRegistry@matters. */
component singleton {

	property name="deadlines"   inject="DeadlineRepository@calendar";
	property name="proceedings" inject="ProceedingRepository@calendar";
	property name="links"       inject="CourtLinkRepository@calendar";
	property name="matters"     inject="MatterRepository@matters";
	property name="registry"    inject="ClosureCheckRegistry@matters";

	array function check( required numeric firmId, required numeric matterId ){
		var openDeadlines = variables.deadlines
			.forMatter( arguments.firmId, arguments.matterId )
			.filter( ( d ) => d.status == "open" )
			.map( ( d ) => d.id );
		var running = [];
		var sharing = [];

		for ( var proceeding in variables.proceedings.forMatter( arguments.firmId, arguments.matterId ) ) {
			if ( ![ "active", "stayed" ].find( proceeding.status ) ) {
				continue;
			}

			var others = otherMattersOf( arguments.firmId, arguments.matterId, proceeding.id );

			// Shared with a walled matter, it is hidden from the people kept out of that one.
			if ( variables.matters.unwalledIds( arguments.firmId, others ).len() == others.len() ) {
				running.append( proceeding.id );
				sharing.append( others, true );
			}
		}

		return [
			{
				"key"    : "deadlines",
				"label"  : "Legal deadlines",
				"result" : openDeadlines.isEmpty() ? "clear" : "attention",
				"detail" : openDeadlines.isEmpty() ? "No open deadlines." : "Deadlines still open: #openDeadlines.len()#.",
				"state"  : hash( openDeadlines.sort( "numeric" ).toList() )
			},
			{
				"key"       : "proceedings",
				"label"     : "Court proceedings",
				"result"    : running.isEmpty() ? "clear" : "attention",
				"detail"    : running.isEmpty() ? variables.registry.nothingFound() : "Proceedings not finished: #running.len()#.",
				"state"     : hash( running.sort( "numeric" ).toList() ),
				"matterIds" : sharing
			}
		];
	}

	private array function otherMattersOf( required numeric firmId, required numeric matterId, required numeric proceedingId ){
		var others = [];

		for ( var link in variables.links.mattersOf( arguments.firmId, arguments.proceedingId ) ) {
			if ( link.matterId != arguments.matterId ) {
				others.append( link.matterId );
			}
		}

		return others;
	}

}
