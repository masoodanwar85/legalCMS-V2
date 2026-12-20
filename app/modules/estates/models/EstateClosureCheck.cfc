/** Unsigned wills, originals still held and unfinished estates, for closing a matter. See ClosureCheckRegistry@matters. */
component singleton {

	property name="wills"        inject="WillRepository@estates";
	property name="custody"      inject="CustodyRepository@estates";
	property name="estates"      inject="EstateRepository@estates";
	property name="applications" inject="ProbateApplicationRepository@estates";
	property name="requisitions" inject="ProbateRequisitionRepository@estates";
	property name="journals"     inject="EstateJournalRepository@estates";
	property name="ledger"       inject="EstateLedger@estates";
	property name="money"        inject="Money@billing";
	property name="matters"      inject="MatterRepository@matters";
	property name="registry"     inject="ClosureCheckRegistry@matters";

	array function check( required numeric firmId, required numeric matterId ){
		var unsigned = variables.wills
			.forMatter( arguments.firmId, arguments.matterId )
			.filter( ( w ) => [ "draft", "approved" ].find( w.status ) > 0 )
			.map( ( w ) => w.id );
		var originals = variables.custody
			.forMatter( arguments.firmId, arguments.matterId )
			.filter( ( c ) => c.status == "held" )
			.map( ( c ) => c.id );

		return [
			{
				"key"    : "wills",
				"label"  : "Wills",
				"result" : unsigned.isEmpty() ? "clear" : "attention",
				"detail" : unsigned.isEmpty() ? "No unsigned wills." : "Wills not signed: #unsigned.len()#.",
				"state"  : hash( unsigned.sort( "numeric" ).toList() )
			},
			{
				"key"    : "safe_custody",
				"label"  : "Safe custody",
				"result" : originals.isEmpty() ? "clear" : "attention",
				"detail" : originals.isEmpty() ? "No originals on the register." : "Originals still held: #originals.len()#.",
				"state"  : hash( originals.sort( "numeric" ).toList() )
			},
			estateCheck( arguments.firmId, arguments.matterId )
		];
	}

	private struct function estateCheck( required numeric firmId, required numeric matterId ){
		var found    = { "key" : "estate", "label" : "Estate", "result" : "clear", "detail" : variables.registry.nothingFound(), "state" : "", "matterIds" : [] };
		var estateId = variables.estates.idForMatter( arguments.firmId, arguments.matterId );

		if ( estateId == 0 ) {
			return found;
		}

		var thisMatter = arguments.matterId;
		var others     = variables.estates.matterIdsOf( arguments.firmId, estateId ).filter( ( id ) => id != thisMatter );

		// Shared with a walled matter, the estate is hidden from the people kept out of that one.
		if ( variables.matters.unwalledIds( arguments.firmId, others ).len() != others.len() ) {
			return found;
		}

		var undecided  = [];
		var unanswered = [];

		for ( var application in variables.applications.listForFirm( arguments.firmId, 0, 0, { "estate_id" : estateId } ) ) {
			if ( [ "preparing", "lodged" ].find( application.status ) ) {
				undecided.append( application.id );
			}

			for ( var requisition in variables.requisitions.listForFirm( arguments.firmId, 0, 0, { "application_id" : application.id } ) ) {
				if ( !len( requisition.answeredOn ) ) {
					unanswered.append( requisition.id );
				}
			}
		}

		var held  = variables.ledger.assetsOf( arguments.firmId, estateId ).filter( ( a ) => a.inEstate && a.status == "held" ).map( ( a ) => a.id );
		var owed  = variables.ledger.debtsOf( arguments.firmId, estateId ).filter( ( d ) => !variables.money.isZero( d.outstanding ) );
		var debts = owed.map( ( d ) => "#d.id#:#d.outstanding#" );
		var cash  = variables.journals.balances( arguments.firmId, estateId ).cash;
		var inHand = !variables.money.isZero( cash );

		if ( undecided.len() + unanswered.len() + held.len() + debts.len() > 0 || inHand ) {
			found.result = "attention";
			found.detail = "Applications not decided: #undecided.len()#. Requisitions not answered: #unanswered.len()#. "
				& "Assets still held: #held.len()#. Debts outstanding: #debts.len()#. "
				& ( inHand ? "The estate account is not at nil." : "The estate account is at nil." );
			found.matterIds = others;
		}

		found.state = hash( "#undecided.toList()#|#unanswered.toList()#|#held.toList()#|#debts.toList()#|#cash#" );

		return found;
	}

}
