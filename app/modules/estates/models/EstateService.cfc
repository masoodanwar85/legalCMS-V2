/**
 * Estates: a person who has died, and everything recorded about their estate.
 *
 * - **An estate can exist without any will here.** The will may have been
 *   made elsewhere, or there may be none.
 * - **One estate, several matters.** Probate, the administration and a
 *   property sale can each be a matter working on the same estate. A matter
 *   works on one estate at most.
 * - **Seen only by those who can see all its matters**, as an engagement is.
 *
 * The other services of this module ask this one for the estate: whether the
 * user may see it, and, inside their transaction, whether it takes new work.
 */
component singleton {

	property name="estates"      inject="EstateRepository@estates";
	property name="wills"        inject="WillRepository@estates";
	property name="applications" inject="ProbateApplicationRepository@estates";
	property name="requisitions" inject="ProbateRequisitionRepository@estates";
	property name="grants"       inject="ProbateGrantRepository@estates";
	property name="entitlements" inject="EstateEntitlementRepository@estates";
	property name="journals"     inject="EstateJournalRepository@estates";
	property name="ledger"       inject="EstateLedger@estates";
	property name="input"        inject="EstateInput@estates";
	property name="matters"      inject="MatterRepository@matters";
	property name="walls"        inject="MatterAccessService@matters";
	property name="holds"        inject="LegalHoldService@matters";
	property name="timeline"     inject="MatterEventRepository@matters";
	property name="reader"       inject="ValueReader@clients";

	variables.ERROR  = "Estates.InvalidEstate";
	variables.FIELDS = [
		{ name : "dateOfDeath", day : "past", mandatory : true },
		{ name : "lastAddress", max : 500 },
		{ name : "willBasis", choices : [ "will", "no_will", "unknown" ] },
		{ name : "willDated", day : "past" },
		{ name : "note", max : 20000 }
	];

	/* ---------------------------------------------------------------- reads */

	numeric function count( required numeric firmId, required struct user, required struct input ){
		return variables.estates.countSearch( arguments.firmId, val( arguments.user.id ), variables.input.filters( arguments.input, [], variables.ERROR ) );
	}

	/** @input q, matterId */
	array function list( required numeric firmId, required struct user, required struct input, numeric limit = 25, numeric offset = 0 ){
		var found = variables.estates.search(
			arguments.firmId,
			val( arguments.user.id ),
			variables.input.filters( arguments.input, [], variables.ERROR ),
			arguments.limit,
			arguments.offset
		);

		for ( var estate in found ) {
			estate[ "matters" ] = mattersOf( arguments.firmId, estate.id );
			hideWill( arguments.firmId, arguments.user, estate );
		}

		return found;
	}

	/** The estate and its matters, or {} when there is none or a matter of it is hidden from the user. */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var record = arguments.id > 0 ? variables.estates.findInFirm( arguments.firmId, arguments.id ) : {};

		if ( record.isEmpty() || !seesAll( arguments.firmId, arguments.user, record.id ) ) {
			return {};
		}

		record[ "matters" ] = mattersOf( arguments.firmId, record.id );

		return hideWill( arguments.firmId, arguments.user, record );
	}

	/** The estate with everything on it, for its page. */
	struct function getFull( required numeric firmId, required struct user, required numeric id ){
		var record = get( arguments.firmId, arguments.user, arguments.id );

		if ( record.isEmpty() ) {
			return {};
		}

		var only   = { "estate_id" : record.id };
		var posted = variables.ledger.standing( arguments.firmId, record.id );

		record[ "applications" ] = variables.applications.listForFirm( arguments.firmId, 0, 0, only );

		for ( var application in record.applications ) {
			application[ "requisitions" ] = variables.requisitions.listForFirm( arguments.firmId, 0, 0, { "application_id" : application.id } );
		}

		record[ "grants" ]       = variables.grants.listForFirm( arguments.firmId, 0, 0, only );
		record[ "assets" ]       = variables.ledger.assetsOf( arguments.firmId, record.id, posted );
		record[ "liabilities" ]  = variables.ledger.debtsOf( arguments.firmId, record.id, posted );
		record[ "entitlements" ] = variables.entitlements.listForFirm( arguments.firmId, 0, 0, only );
		record[ "plans" ]        = variables.ledger.plansOf( arguments.firmId, record.id, posted );
		record[ "summary" ]      = variables.ledger.summaryOf( arguments.firmId, record.id, record.liabilities, record.plans );
		record[ "journals" ]     = [];

		for ( var journal in variables.journals.listForFirm( arguments.firmId, 0, 0, only ) ) {
			journal.delete( "idempotencyKey" );
			record.journals.prepend( journal );
		}

		return record;
	}

	/* --------------------------------------------------------------- writes */

	/** @input matterId, contactId or deceasedName, dateOfDeath, willBasis?, willDated?, willId?, lastAddress?, note? */
	struct function create( required numeric firmId, required struct user, required struct input ){
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );
		var given    = duplicate( arguments.input );

		variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		if ( !structKeyExists( given, "willBasis" ) ) {
			given[ "willBasis" ] = "unknown";
		}

		var data = variables.input.fields( given, variables.FIELDS, variables.ERROR );
		var made = {};

		structAppend( data, variables.input.person( arguments.firmId, given, "deceasedName", variables.ERROR ) );
		data[ "willId" ]          = readWill( arguments.firmId, arguments.user, given );
		data[ "createdByUserId" ] = val( arguments.user.id );
		data[ "createdByName" ]   = left( arguments.user.name, 150 );

		transaction {
			variables.walls.requireOpen( arguments.firmId, matterId, variables.ERROR, "record an estate" );
			made = variables.estates.insert( arguments.firmId, data );
			variables.estates.addMatter( arguments.firmId, made.id, matterId );
			note( arguments.firmId, arguments.user, made.id, "Estate of #made.deceasedName# recorded" );
		}

		return get( arguments.firmId, arguments.user, made.id );
	}

	/** @input any field of create() except matterId */
	struct function update(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireEstate( arguments.firmId, arguments.user, arguments.id );
		var data    = variables.input.fields( arguments.input, variables.FIELDS, variables.ERROR, false );

		if ( structKeyExists( arguments.input, "deceasedName" ) || structKeyExists( arguments.input, "contactId" ) ) {
			structAppend( data, variables.input.person( arguments.firmId, arguments.input, "deceasedName", variables.ERROR, current ) );
		}

		if ( structKeyExists( arguments.input, "willId" ) ) {
			var willId = readWill( arguments.firmId, arguments.user, arguments.input );

			// A will hidden from this user was shown to them as none, so sending none back must not unlink it.
			if ( willId > 0 || val( current.willId ) > 0 ) {
				data[ "willId" ] = willId;
			}
		}

		transaction {
			lockOpen( arguments.firmId, current.id, "change the estate" );

			if ( structKeyExists( data, "dateOfDeath" ) ) {
				for ( var journal in variables.ledger.standing( arguments.firmId, current.id ) ) {
					if ( compare( journal.journalDate, data.dateOfDeath ) < 0 ) {
						invalid( "dateOfDeath", "The estate account has an entry dated #journal.journalDate#, before that day." );
					}
				}
			}

			variables.estates.updateInFirm( arguments.firmId, current.id, arguments.version, data );
		}

		return get( arguments.firmId, arguments.user, current.id );
	}

	/** Another matter works on this estate too. @input matterId */
	struct function link( required numeric firmId, required struct user, required numeric id, required struct input ){
		var current  = requireEstate( arguments.firmId, arguments.user, arguments.id );
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );

		if ( matterId == 0 || !variables.walls.canSee( arguments.firmId, arguments.user, matterId ) ) {
			invalid( "matterId", "Choose a matter of this firm." );
		}

		transaction {
			variables.estates.lockWithMatters( arguments.firmId, current.id );
			variables.walls.requireOpen( arguments.firmId, matterId, variables.ERROR, "link it to an estate" );
			variables.estates.addMatter( arguments.firmId, current.id, matterId );
			variables.timeline.add( arguments.firmId, matterId, "estate", "Linked to an estate", "", val( arguments.user.id ), arguments.user.name );
		}

		return get( arguments.firmId, arguments.user, current.id );
	}

	/** A matter no longer works on this estate. The last one stays, or nobody could open the estate. @input matterId */
	struct function unlink( required numeric firmId, required struct user, required numeric id, required struct input ){
		var current  = requireEstate( arguments.firmId, arguments.user, arguments.id );
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );

		transaction {
			var linked = variables.estates.lockWithMatters( arguments.firmId, current.id );

			variables.holds.requireNotHeld( arguments.firmId, linked );

			if ( !linked.find( matterId ) ) {
				invalid( "matterId", "That matter does not work on this estate." );
			}

			if ( linked.len() == 1 ) {
				invalid( "matterId", "An estate needs at least one matter. Link another one first." );
			}

			variables.estates.removeMatter( arguments.firmId, current.id, matterId );
			variables.timeline.add( arguments.firmId, matterId, "estate", "No longer linked to an estate", "", val( arguments.user.id ), arguments.user.name );
		}

		return get( arguments.firmId, arguments.user, current.id );
	}

	/* ------------------------------------------------ for this module's other services */

	/** The estate, if this user may see it. @throws Estates.NotFound otherwise */
	struct function requireEstate( required numeric firmId, required struct user, required numeric id ){
		var found = get( arguments.firmId, arguments.user, arguments.id );

		if ( found.isEmpty() ) {
			throw( type = "Estates.NotFound", message = "No such estate." );
		}

		return found;
	}

	/** The estate named by `estateId` in what was sent. */
	struct function requireFrom( required numeric firmId, required struct user, required struct input ){
		return requireEstate(
			arguments.firmId,
			arguments.user,
			reader.readId( reader.valueOf( arguments.input, "estateId" ), "estateId", variables.ERROR )
		);
	}

	/**
	 * A row of one of the estate's tables, or {} when it is missing or its
	 * estate is hidden from the user.
	 */
	struct function partOf( required numeric firmId, required struct user, required any repository, required numeric id ){
		var record = arguments.id > 0 ? arguments.repository.findInFirm( arguments.firmId, arguments.id ) : {};

		return record.isEmpty() || !seesAll( arguments.firmId, arguments.user, record.estateId ) ? {} : record;
	}

	/**
	 * Refuse new work unless a matter of the estate is open, and lock the
	 * estate and its matters until the transaction ends, so that changes to one
	 * estate happen one at a time. Call first inside a `transaction`.
	 */
	function lockOpen( required numeric firmId, required numeric estateId, required string toDo ){
		var isOpen = false;

		for ( var matterId in variables.estates.lockWithMatters( arguments.firmId, arguments.estateId ) ) {
			if ( variables.matters.lockRow( arguments.firmId, matterId ) != "closed" ) {
				isOpen = true;
			}
		}

		if ( !isOpen ) {
			invalid( "estateId", "Every matter of this estate is closed. Reopen one to #arguments.toDo#." );
		}
	}

	/** As lockOpen(), to remove a record: refused too while a matter of the estate is on a legal hold. */
	function lockToRemove( required numeric firmId, required numeric estateId ){
		lockOpen( arguments.firmId, arguments.estateId, "remove this" );
		variables.holds.requireNotHeld( arguments.firmId, variables.estates.matterIdsOf( arguments.firmId, arguments.estateId ) );
	}

	/**
	 * A line on the timeline of every matter of the estate. Never an amount:
	 * people without estates.view read it. With several matters it says only
	 * that something changed: people kept out of one of them, and so of the
	 * estate, read the timeline of another.
	 */
	function note( required numeric firmId, required struct user, required numeric estateId, required string summary ){
		var matterIds = variables.estates.matterIdsOf( arguments.firmId, arguments.estateId );
		var line      = matterIds.len() == 1 ? arguments.summary : "Estate record changed";

		for ( var matterId in matterIds ) {
			variables.timeline.add( arguments.firmId, matterId, "estate", line, "", val( arguments.user.id ), arguments.user.name );
		}
	}

	/* ----------------------------------------------------------- internals */

	private boolean function seesAll( required numeric firmId, required struct user, required numeric estateId ){
		var ids = variables.estates.matterIdsOf( arguments.firmId, arguments.estateId );

		return !ids.isEmpty() && variables.matters.visibleIds( arguments.firmId, val( arguments.user.id ), ids ).len() == ids.len();
	}

	private array function mattersOf( required numeric firmId, required numeric estateId ){
		var ids       = variables.estates.matterIdsOf( arguments.firmId, arguments.estateId );
		var headlines = variables.matters.headlines( arguments.firmId, ids );

		return ids.map( ( id ) => headlines[ toString( id ) ] );
	}

	/** The will may be on a matter this user is kept out of, and its id alone would say that it exists. */
	private struct function hideWill( required numeric firmId, required struct user, required struct record ){
		if ( val( arguments.record.willId ) > 0 ) {
			var will = variables.wills.findInFirm( arguments.firmId, arguments.record.willId );

			if ( will.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, will.matterId ) ) {
				arguments.record.willId = "";
			}
		}

		return arguments.record;
	}

	private numeric function readWill( required numeric firmId, required struct user, required struct input ){
		var willId = reader.readId( reader.valueOf( arguments.input, "willId" ), "willId", variables.ERROR );
		var will   = willId > 0 ? variables.wills.findInFirm( arguments.firmId, willId ) : {};

		if ( willId > 0 && ( will.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, will.matterId ) ) ) {
			invalid( "willId", "Choose a will of this firm." );
		}

		return willId;
	}

	private function invalid( required string field, required string message ){
		throw( type = variables.ERROR, message = arguments.message, extendedInfo = arguments.field );
	}

}
