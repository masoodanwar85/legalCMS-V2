/**
 * Who is entitled to what, and the plans to pay them (plan E03).
 *
 *     draft ──approve──> approved ──(a later plan is approved)──> superseded
 *       └──discard──> discarded
 *
 * - **An entitlement is checked by someone who may approve** before a plan
 *   that pays it can be approved. Changing it takes the check away.
 * - **A plan cannot promise more than there is**: its total is at most the
 *   cash in hand, less every debt not paid or rejected, less the reserve it
 *   keeps back. Worked out at the moment of approval, with the estate locked.
 * - **One approved plan at a time.** A new one replaces it: what the old one
 *   had not yet paid lapses, and what it paid stays paid.
 * - Approving needs its own permission, not a second person, so that a sole
 *   practitioner can finish an estate.
 *
 * When an estate may be distributed, and how long to wait for claims, is the
 * lawyer's decision.
 */
component singleton {

	property name="entitlements" inject="EstateEntitlementRepository@estates";
	property name="plans"        inject="DistributionPlanRepository@estates";
	property name="lines"        inject="DistributionLineRepository@estates";
	property name="journals"     inject="EstateJournalRepository@estates";
	property name="ledger"       inject="EstateLedger@estates";
	property name="estates"      inject="EstateService@estates";
	property name="input"        inject="EstateInput@estates";
	property name="clock"        inject="MatterClock@matters";
	property name="reader"       inject="ValueReader@clients";
	property name="money"        inject="Money@billing";

	variables.ERROR              = "Estates.InvalidDistribution";
	variables.MAX_ROWS           = 200;
	variables.ENTITLEMENT_FIELDS = [
		{ name : "entitlement", max : 1000, mandatory : true },
		{ name : "basis", choices : [ "will", "intestacy", "court_order", "agreement", "other" ] },
		{ name : "sourceNote", max : 500, mandatory : true }
	];

	/* -------------------------------------------------------- entitlements */

	struct function getEntitlement( required numeric firmId, required struct user, required numeric id ){
		return variables.estates.partOf( arguments.firmId, arguments.user, variables.entitlements, arguments.id );
	}

	/** @input estateId, contactId or beneficiaryName, entitlement, basis, sourceNote */
	struct function createEntitlement( required numeric firmId, required struct user, required struct input ){
		var estate = variables.estates.requireFrom( arguments.firmId, arguments.user, arguments.input );
		var data   = variables.input.fields( arguments.input, variables.ENTITLEMENT_FIELDS, variables.ERROR );
		var made   = {};

		structAppend( data, variables.input.person( arguments.firmId, arguments.input, "beneficiaryName", variables.ERROR ) );
		data[ "estateId" ] = estate.id;

		transaction {
			variables.estates.lockOpen( arguments.firmId, estate.id, "add a beneficiary" );
			made = variables.entitlements.insert( arguments.firmId, data );
		}

		return made;
	}

	/** Any change takes the check away. */
	struct function updateEntitlement(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireEntitlement( arguments.firmId, arguments.user, arguments.id );
		var data    = variables.input.fields( arguments.input, variables.ENTITLEMENT_FIELDS, variables.ERROR, false );

		if ( structKeyExists( arguments.input, "beneficiaryName" ) || structKeyExists( arguments.input, "contactId" ) ) {
			structAppend( data, variables.input.person( arguments.firmId, arguments.input, "beneficiaryName", variables.ERROR, current ) );
		}

		structAppend( data, { "verifiedAt" : "", "verifiedByUserId" : 0, "verifiedByName" : "" } );

		return saveEntitlement( arguments.firmId, arguments.user, arguments.id, arguments.version, data );
	}

	/** Someone who may approve has checked the entitlement against its source. */
	struct function verifyEntitlement( required numeric firmId, required struct user, required numeric id, required numeric version ){
		return saveEntitlement(
			arguments.firmId,
			arguments.user,
			arguments.id,
			arguments.version,
			{ "verifiedAt" : now(), "verifiedByUserId" : val( arguments.user.id ), "verifiedByName" : left( arguments.user.name, 150 ) }
		);
	}

	/** Until a plan or an entry of the account names it. */
	function removeEntitlement( required numeric firmId, required struct user, required numeric id ){
		var current = requireEntitlement( arguments.firmId, arguments.user, arguments.id );

		transaction {
			variables.estates.lockToRemove( arguments.firmId, current.estateId );

			if (
				!variables.lines.listForFirm( arguments.firmId, 1, 0, { "entitlement_id" : current.id } ).isEmpty()
				|| variables.journals.names( arguments.firmId, "entitlement_id", current.id )
			) {
				throw( type = "Estates.RecordInUse", message = "A distribution plan or the estate account names this beneficiary, so they stay on the record." );
			}

			variables.entitlements.deleteInFirm( arguments.firmId, current.id );
		}
	}

	/* --------------------------------------------------------------- plans */

	/** The plan with its lines; {} when missing or hidden. */
	struct function getPlan( required numeric firmId, required struct user, required numeric id ){
		var record = variables.estates.partOf( arguments.firmId, arguments.user, variables.plans, arguments.id );

		if ( !record.isEmpty() ) {
			for ( var plan in variables.ledger.plansOf( arguments.firmId, record.estateId ) ) {
				if ( plan.id == record.id ) {
					return plan;
				}
			}
		}

		return {};
	}

	/** @input estateId, title, lines: [ { entitlementId, amount } ], reserveAmount?, reserveReason? */
	struct function createPlan( required numeric firmId, required struct user, required struct input ){
		var estate = variables.estates.requireFrom( arguments.firmId, arguments.user, arguments.input );
		var data   = readPlan( arguments.input, true );
		var rows   = readLines( arguments.firmId, estate.id, arguments.input );
		var made   = {};

		data[ "estateId" ]      = estate.id;
		data[ "status" ]        = "draft";
		data[ "createdByName" ] = left( arguments.user.name, 150 );
		requireReserveReason( data );

		transaction {
			variables.estates.lockOpen( arguments.firmId, estate.id, "plan a distribution" );
			data[ "planNumber" ] = variables.plans.nextNumber( arguments.firmId, estate.id );
			made = variables.plans.insert( arguments.firmId, data );
			variables.lines.replaceAll( arguments.firmId, made.id, rows );
		}

		return getPlan( arguments.firmId, arguments.user, made.id );
	}

	/** Change a draft. Lines that are sent replace them all. */
	struct function updatePlan(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requirePlan( arguments.firmId, arguments.user, arguments.id );
		var data    = readPlan( arguments.input, false );
		var rows    = structKeyExists( arguments.input, "lines" ) ? readLines( arguments.firmId, current.estateId, arguments.input ) : [];

		transaction {
			variables.estates.lockOpen( arguments.firmId, current.estateId, "change the plan" );
			requireDraft( arguments.firmId, current.id );
			requireReserveReason( variables.plans.updateInFirm( arguments.firmId, current.id, arguments.version, data ) );

			if ( !rows.isEmpty() ) {
				variables.lines.replaceAll( arguments.firmId, current.id, rows );
			}
		}

		return getPlan( arguments.firmId, arguments.user, current.id );
	}

	/**
	 * @input  note?
	 * @return { plan, superseded: {} or { before, after } }
	 */
	struct function approve(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requirePlan( arguments.firmId, arguments.user, arguments.id );
		var remark  = reader.readText( reader.valueOf( arguments.input, "note" ), "note", 1000, variables.ERROR );
		var outcome = { "plan" : {}, "superseded" : {} };

		transaction {
			variables.estates.lockOpen( arguments.firmId, current.estateId, "approve the plan" );
			requireDraft( arguments.firmId, current.id );

			var plan  = getPlan( arguments.firmId, arguments.user, current.id );
			var ready = variables.ledger.available( arguments.firmId, current.estateId, plan.reserveAmount );

			for ( var line in plan.lines ) {
				if ( !len( variables.entitlements.findInFirm( arguments.firmId, line.entitlementId ).verifiedAt ) ) {
					invalid( "lines", "Nobody has checked what #line.beneficiaryName# is entitled to." );
				}
			}

			if ( variables.money.compareAmounts( plan.total, ready ) > 0 ) {
				invalid( "lines", "This plan pays $#plan.total#, but only $#ready# is available after debts and the reserve." );
			}

			for ( var other in variables.plans.listForFirm( arguments.firmId, 0, 0, { "estate_id" : current.estateId, "status" : "approved" } ) ) {
				outcome.superseded = {
					"before" : other,
					"after"  : variables.plans.updateInFirm( arguments.firmId, other.id, other.version, { "status" : "superseded" } )
				};
			}

			variables.plans.updateInFirm( arguments.firmId, current.id, arguments.version, {
				"status"              : "approved",
				"availableAtApproval" : ready,
				"approvedOn"          : variables.clock.today(),
				"approvedByUserId"    : val( arguments.user.id ),
				"approvedByName"      : left( arguments.user.name, 150 ),
				"approvalNote"        : remark
			} );
			variables.estates.note( arguments.firmId, arguments.user, current.estateId, "Distribution plan #current.planNumber# approved" );
		}

		outcome.plan = getPlan( arguments.firmId, arguments.user, current.id );

		return outcome;
	}

	struct function discard( required numeric firmId, required struct user, required numeric id, required numeric version ){
		var current = requirePlan( arguments.firmId, arguments.user, arguments.id );

		transaction {
			variables.estates.lockOpen( arguments.firmId, current.estateId, "discard the plan" );
			requireDraft( arguments.firmId, current.id );
			variables.plans.updateInFirm( arguments.firmId, current.id, arguments.version, { "status" : "discarded" } );
		}

		return getPlan( arguments.firmId, arguments.user, current.id );
	}

	/* ----------------------------------------------------------- internals */

	private struct function saveEntitlement(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct data
	){
		var current = requireEntitlement( arguments.firmId, arguments.user, arguments.id );
		var after   = {};

		transaction {
			variables.estates.lockOpen( arguments.firmId, current.estateId, "change a beneficiary" );
			after = variables.entitlements.updateInFirm( arguments.firmId, current.id, arguments.version, arguments.data );
		}

		return after;
	}

	private struct function requireEntitlement( required numeric firmId, required struct user, required numeric id ){
		var found = getEntitlement( arguments.firmId, arguments.user, arguments.id );

		if ( found.isEmpty() ) {
			throw( type = "Estates.NotFound", message = "No such beneficiary." );
		}

		return found;
	}

	private struct function requirePlan( required numeric firmId, required struct user, required numeric id ){
		var found = getPlan( arguments.firmId, arguments.user, arguments.id );

		if ( found.isEmpty() ) {
			throw( type = "Estates.NotFound", message = "No such distribution plan." );
		}

		return found;
	}

	private function requireDraft( required numeric firmId, required numeric id ){
		var status = variables.plans.findInFirm( arguments.firmId, arguments.id ).status;

		if ( status != "draft" ) {
			invalid( "status", "This plan is #status#. Make a new one." );
		}
	}

	private struct function readPlan( required struct input, required boolean isNew ){
		var data = variables.input.fields(
			arguments.input,
			[ { name : "title", max : 255, mandatory : true }, { name : "reserveReason", max : 1000 } ],
			variables.ERROR,
			arguments.isNew
		);

		if ( arguments.isNew || structKeyExists( arguments.input, "reserveAmount" ) ) {
			var given = reader.valueOf( arguments.input, "reserveAmount", "0" );

			data[ "reserveAmount" ] = variables.money.read( isSimpleValue( given ) && !len( given ) ? "0" : given, "reserveAmount", variables.ERROR, true );
		}

		return data;
	}

	private function requireReserveReason( required struct plan ){
		if ( !variables.money.isZero( arguments.plan.reserveAmount ) && !len( arguments.plan.reserveReason ) ) {
			invalid( "reserveReason", "Say what the reserve is for." );
		}
	}

	private array function readLines( required numeric firmId, required numeric estateId, required struct input ){
		var given = reader.valueOf( arguments.input, "lines", [] );
		var rows  = [];
		var seen  = {};

		if ( !isArray( given ) || given.isEmpty() || given.len() > variables.MAX_ROWS ) {
			invalid( "lines", "Add at least one beneficiary." );
		}

		for ( var line in given ) {
			if ( isNull( line ) || !isStruct( line ) ) {
				invalid( "lines", "Add at least one beneficiary." );
			}

			var entitlementId = reader.readId( reader.valueOf( line, "entitlementId" ), "lines", variables.ERROR );
			var entitlement   = entitlementId > 0 ? variables.entitlements.findInFirm( arguments.firmId, entitlementId ) : {};

			if ( entitlement.isEmpty() || entitlement.estateId != arguments.estateId ) {
				invalid( "lines", "Choose a beneficiary of this estate." );
			}

			if ( structKeyExists( seen, toString( entitlementId ) ) ) {
				invalid( "lines", "#entitlement.beneficiaryName# is listed twice for the same entitlement." );
			}

			seen[ toString( entitlementId ) ] = true;
			rows.append( { "entitlementId" : entitlementId, "amount" : variables.money.read( reader.valueOf( line, "amount" ), "lines", variables.ERROR ) } );
		}

		return rows;
	}

	private function invalid( required string field, required string message ){
		throw( type = variables.ERROR, message = arguments.message, extendedInfo = arguments.field );
	}

}
