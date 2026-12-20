/**
 * Court proceedings (plan module B11): a court case kept apart from the
 * matter, since one matter may have several and one may serve several
 * matters. With its parties, hearings, orders and what they require, the
 * documents filed and the documents served.
 *
 * - A proceeding is visible to whoever can see one of its matters (see
 *   CourtAccess), and always keeps at least one matter.
 * - **An adjournment keeps the listing history.** The hearing is marked
 *   adjourned with its reason and a new hearing is listed, linked back to it.
 *   A listed date is never edited in place, and **no deadline moves**:
 *   deadlines change only through their own reschedule, with a reason.
 * - An order's obligations are recorded with the page they come from,
 *   verified by someone other than the person who recorded them, and only
 *   then turned into a deadline.
 * - Filing (lodging with the court) and service (giving to a party) are kept
 *   apart.
 */
component singleton {

	property name="proceedings" inject="ProceedingRepository@calendar";
	property name="links"       inject="CourtLinkRepository@calendar";
	property name="hearings"    inject="HearingRepository@calendar";
	property name="orders"      inject="CourtOrderRepository@calendar";
	property name="obligations" inject="ObligationRepository@calendar";
	property name="filings"     inject="FilingRepository@calendar";
	property name="services"    inject="ServiceRepository@calendar";
	property name="deadlines"   inject="DeadlineService@calendar";
	property name="access"      inject="CourtAccess@calendar";
	property name="dates"       inject="LegalDates@calendar";
	property name="walls"       inject="MatterAccessService@matters";
	property name="holds"       inject="LegalHoldService@matters";
	property name="timeline"    inject="MatterEventRepository@matters";
	property name="reader"      inject="ValueReader@clients";

	variables.ERROR = "Proceedings.InvalidProceeding";
	variables.STATE = "Proceedings.InvalidState";

	variables.STATUSES       = [ "active", "stayed", "concluded", "discontinued" ];
	variables.ROLES          = [ "plaintiff", "defendant", "applicant", "respondent", "appellant", "cross_claimant", "cross_defendant", "third_party", "intervener", "interested_party", "other" ];
	variables.HEARING_KINDS  = [ "directions", "mention", "callover", "interlocutory", "conference", "mediation", "pre_trial", "final_hearing", "judgment", "appeal", "other" ];
	variables.ORDER_KINDS    = [ "interlocutory", "consent", "final", "other" ];
	variables.PARTIES        = [ "us", "other_side", "all_parties", "court", "other" ];
	variables.FILED_BY       = [ "us", "other_side", "other" ];
	variables.FILING_METHODS = [ "online", "registry", "post", "other" ];
	variables.FILING_STATES  = [ "prepared", "lodged", "accepted", "rejected" ];
	variables.SERVICE_METHODS = [ "personal", "post", "email", "online", "solicitor", "substituted", "other" ];

	/* ======================================================= proceedings */

	/** The proceedings of a matter that the user can see, each with its next listed hearing. */
	array function listForMatter( required numeric firmId, required struct user, required numeric matterId ){
		variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		var found = [];
		var today = variables.dates.today();

		// Only those whose every matter this user can see (see CourtAccess).
		for ( var candidate in variables.proceedings.forMatter( arguments.firmId, arguments.matterId ) ) {
			if ( variables.access.canSeeProceeding( arguments.firmId, arguments.user, candidate.id ) ) {
				found.append( candidate );
			}
		}

		for ( var shown in found ) {
			shown[ "nextHearing" ] = {};

			for ( var hearing in variables.hearings.forProceeding( arguments.firmId, shown.id ) ) {
				if ( hearing.status == "listed" && compare( hearing.listedOn, today ) >= 0 && shown.nextHearing.isEmpty() ) {
					shown[ "nextHearing" ] = hearing;
				}
			}
		}

		return found;
	}

	/** Everything about one proceeding, or {} when it is not there or not visible. */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		if ( arguments.id <= 0 || !variables.access.canSeeProceeding( arguments.firmId, arguments.user, arguments.id ) ) {
			return {};
		}

		var shown = variables.access.requireProceeding( arguments.firmId, arguments.user, arguments.id );

		var orderList = variables.orders.forProceeding( arguments.firmId, shown.id );

		for ( var order in orderList ) {
			order[ "obligations" ] = variables.obligations.forOrder( arguments.firmId, order.id );
		}

		shown[ "participants" ] = variables.links.participantsOf( arguments.firmId, shown.id );
		shown[ "hearings" ]     = decorateHearings( arguments.firmId, variables.hearings.forProceeding( arguments.firmId, shown.id ) );
		shown[ "orders" ]       = orderList;
		shown[ "filings" ]      = variables.filings.forProceeding( arguments.firmId, shown.id );
		shown[ "services" ]     = variables.services.forProceeding( arguments.firmId, shown.id );
		// Deadlines are the calendar's: shown here only to those who may see them.
		// The handler sets `calendarView` on the user; without it, none (fail closed).
		shown[ "deadlines" ] = structKeyExists( arguments.user, "calendarView" ) && isBoolean( arguments.user.calendarView ) && arguments.user.calendarView
			? variables.deadlines.list( arguments.firmId, arguments.user, { proceedingId : shown.id, status : "all" }, 200, 0 )
			: [];

		return shown;
	}

	/**
	 * Open a proceeding on a matter.
	 *
	 * @input matterId, title, courtName, and optionally registry, division,
	 *        fileNumber, jurisdictionId, status, commencedOn, notes
	 */
	struct function create( required numeric firmId, required struct user, required struct input ){
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );

		if ( matterId == 0 ) {
			throw( type = variables.ERROR, message = "This field is required.", extendedInfo = "matterId" );
		}

		variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		var data = cleanProceeding( arguments.input, true );

		data[ "status" ] = structKeyExists( data, "status" ) ? data.status : "active";

		var made = {};

		transaction {
			variables.walls.requireOpen( arguments.firmId, matterId, variables.ERROR, "add a proceeding" );
			made = variables.proceedings.insert( arguments.firmId, data );
			variables.links.linkMatter( arguments.firmId, made.id, matterId );
			note( arguments.firmId, arguments.user, made.id, "Proceeding added: #made.title#", trim( made.courtName & " " & made.fileNumber ) );
		}

		return get( arguments.firmId, arguments.user, made.id );
	}

	struct function update( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var found = variables.access.requireProceeding( arguments.firmId, arguments.user, arguments.id );

		variables.proceedings.updateInFirm( arguments.firmId, found.id, arguments.version, cleanProceeding( arguments.input, false ) );

		return get( arguments.firmId, arguments.user, found.id );
	}

	/* ------------------------------------------------------ its matters */

	/** @input proceedingId, matterId, note? */
	struct function linkMatter( required numeric firmId, required struct user, required struct input ){
		var found    = variables.access.requireProceeding( arguments.firmId, arguments.user, readRequiredId( arguments.input, "proceedingId" ) );
		var matterId = readRequiredId( arguments.input, "matterId" );
		var text     = reader.readText( reader.valueOf( arguments.input, "note" ), "note", 255, variables.ERROR );

		variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		transaction {
			variables.walls.requireOpen( arguments.firmId, matterId, variables.ERROR, "add a proceeding" );
			variables.links.linkMatter( arguments.firmId, found.id, matterId, text );
		}

		return get( arguments.firmId, arguments.user, found.id );
	}

	/** The proceeding the link belongs to, if the user can see it; else 0. */
	numeric function linkProceeding( required string table, required numeric firmId, required struct user, required numeric id ){
		var row = variables.links.findLink( arguments.table, arguments.firmId, arguments.id );

		if ( row.isEmpty() || !variables.access.canSeeProceeding( arguments.firmId, arguments.user, val( row.proceeding_id ) ) ) {
			return 0;
		}

		return val( row.proceeding_id );
	}

	/** A proceeding always keeps at least one matter. */
	function unlinkMatter( required numeric firmId, required struct user, required numeric id ){
		var proceedingId = linkProceeding( "matter_proceedings", arguments.firmId, arguments.user, arguments.id );

		if ( proceedingId == 0 ) {
			return this;
		}

		var row      = variables.links.findLink( "matter_proceedings", arguments.firmId, arguments.id );
		var matterId = val( row.matter_id );

		transaction {
			variables.holds.requireNotHeld( arguments.firmId, [ matterId ] );

			if ( variables.links.lockMatterLinks( arguments.firmId, proceedingId ) < 2 ) {
				throw( type = "Proceedings.MatterInUse", message = "A proceeding needs at least one matter.", extendedInfo = "matterId" );
			}

			// Its deadlines would otherwise keep naming a proceeding it has left.
			if ( variables.links.deadlinesNaming( arguments.firmId, matterId, proceedingId ) > 0 ) {
				throw(
					type         = "Proceedings.MatterInUse",
					message      = "This matter has deadlines in this proceeding. Move or vacate them first.",
					extendedInfo = "matterId"
				);
			}

			variables.links.deleteLink( "matter_proceedings", arguments.firmId, arguments.id );
		}

		return this;
	}

	/* ------------------------------------------------------ participants */

	/** @input proceedingId, contactId, role, representedById?, isOurClient?, sortOrder? */
	struct function addParticipant( required numeric firmId, required struct user, required struct input ){
		var found     = variables.access.requireProceeding( arguments.firmId, arguments.user, readRequiredId( arguments.input, "proceedingId" ) );
		var contactId = readRequiredId( arguments.input, "contactId" );
		var role      = reader.readChoice( reader.valueOf( arguments.input, "role" ), variables.ROLES, "role", variables.ERROR );
		var repId     = reader.readId( reader.valueOf( arguments.input, "representedById" ), "representedById", variables.ERROR );
		var ours      = reader.valueOf( arguments.input, "isOurClient", false );

		if ( !variables.links.contactInFirm( arguments.firmId, contactId ) ) {
			throw( type = variables.ERROR, message = "Choose a contact of this firm.", extendedInfo = "contactId" );
		}

		if ( repId > 0 && !variables.links.contactInFirm( arguments.firmId, repId ) ) {
			throw( type = variables.ERROR, message = "Choose a contact of this firm.", extendedInfo = "representedById" );
		}

		variables.links.addParticipant(
			arguments.firmId,
			found.id,
			contactId,
			role,
			repId,
			isBoolean( ours ) && ours,
			variables.links.participantsOf( arguments.firmId, found.id ).len() + 1
		);

		return get( arguments.firmId, arguments.user, found.id );
	}

	function removeParticipant( required numeric firmId, required struct user, required numeric id ){
		var proceedingId = linkProceeding( "proceeding_participants", arguments.firmId, arguments.user, arguments.id );

		if ( proceedingId > 0 ) {
			transaction {
				requireNotHeld( arguments.firmId, proceedingId );
				variables.links.deleteLink( "proceeding_participants", arguments.firmId, arguments.id );
			}
		}

		return this;
	}

	/* ========================================================== hearings */

	/** The hearing, if its proceeding is visible, else {}. */
	struct function getHearing( required numeric firmId, required struct user, required numeric id ){
		return childOf( variables.hearings, arguments.firmId, arguments.user, arguments.id );
	}

	/**
	 * @input proceedingId, listedOn, and optionally kind, listedTime,
	 *        timezone, location, judicialOfficer, appearingStaffId
	 */
	struct function createHearing( required numeric firmId, required struct user, required struct input ){
		var found = variables.access.requireProceeding( arguments.firmId, arguments.user, readRequiredId( arguments.input, "proceedingId" ) );
		var data  = cleanHearing( arguments.firmId, found.id, arguments.input, true );

		data.append( cleanListing( arguments.input ) );
		data[ "proceedingId" ] = found.id;
		data[ "status" ]       = "listed";

		var made = {};

		transaction {
			made = variables.hearings.insert( arguments.firmId, data );
			note( arguments.firmId, arguments.user, found.id, "Hearing listed: #labelOf( made.kind )#, #describeListing( made )#", found.title );
		}

		return made;
	}

	/**
	 * Change the details of a listing, or record what happened (`status`
	 * heard, `outcome`). The date is never edited: adjourn instead.
	 */
	struct function updateHearing( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var found = requireChild( variables.hearings, arguments.firmId, arguments.user, arguments.id, "No such hearing." );

		// The same listing sent back (perhaps as "9:30") is fine; a different one is not.
		var sent = {
			listedOn   : structKeyExists( arguments.input, "listedOn" ) ? reader.readDate( arguments.input.listedOn, "listedOn", variables.ERROR ) : found.listedOn,
			listedTime : structKeyExists( arguments.input, "listedTime" ) ? variables.dates.readTime( arguments.input.listedTime, "listedTime", variables.ERROR ) : found.listedTime,
			timezone   : structKeyExists( arguments.input, "timezone" ) ? variables.dates.readZone( arguments.input.timezone, "timezone", variables.ERROR ) : found.timezone
		};

		for ( var key in [ "listedOn", "listedTime", "timezone" ] ) {
			if ( sent[ key ] != found[ key ] ) {
				throw( type = variables.ERROR, message = "Adjourn the hearing to a new date instead, so the listing history is kept.", extendedInfo = key );
			}
		}

		var data = cleanHearing( arguments.firmId, found.proceedingId, arguments.input, false );

		// An adjourned or vacated listing is history: only its outcome note may change.
		if ( found.status != "listed" && found.status != "heard" && !data.isEmpty() ) {
			throw( type = variables.STATE, message = "An adjourned or vacated hearing stays as it is.", extendedInfo = "status" );
		}

		if ( structKeyExists( arguments.input, "status" ) ) {
			var status = reader.readChoice( arguments.input.status, [ "listed", "heard" ], "status", variables.ERROR );

			if ( status != found.status && found.status != "listed" && found.status != "heard" ) {
				throw( type = variables.STATE, message = "An adjourned or vacated hearing stays as it is.", extendedInfo = "status" );
			}

			data[ "status" ] = status;
		}

		if ( structKeyExists( arguments.input, "outcome" ) ) {
			data[ "outcome" ] = reader.readText( arguments.input.outcome, "outcome", 20000, variables.ERROR );
		}

		return variables.hearings.updateInFirm( arguments.firmId, found.id, arguments.version, data );
	}

	/**
	 * Adjourn a listed hearing to a new date. The hearing is kept, marked
	 * adjourned with the reason, and a new one is listed and linked to it.
	 * Deadlines are not touched.
	 *
	 * @input listedOn, reason, and optionally listedTime, timezone, kind,
	 *        location, judicialOfficer
	 * @return the new hearing
	 */
	struct function adjourn( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var found  = requireChild( variables.hearings, arguments.firmId, arguments.user, arguments.id, "No such hearing." );
		var reason = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 1000, variables.ERROR, true );

		if ( found.status != "listed" ) {
			throw( type = variables.STATE, message = "Only a listed hearing can be adjourned.", extendedInfo = "status" );
		}

		var listing = cleanListing( arguments.input );

		if ( !structKeyExists( arguments.input, "timezone" ) ) {
			listing[ "timezone" ] = found.timezone;
		}

		// Whoever was to appear is carried over only if they still may.
		var appearing = len( found.appearingStaffId ) && variables.access.staffMayWorkOnProceeding( arguments.firmId, found.appearingStaffId, found.proceedingId )
			? found.appearingStaffId
			: 0;

		var data = {
			proceedingId           : found.proceedingId,
			kind                   : found.kind,
			location               : found.location,
			judicialOfficer        : found.judicialOfficer,
			appearingStaffId       : appearing,
			status                 : "listed",
			adjournedFromHearingId : found.id
		};

		data.append( cleanHearing( arguments.firmId, found.proceedingId, arguments.input, false ) );
		data.append( listing );

		var proceeding = variables.proceedings.findInFirm( arguments.firmId, found.proceedingId );
		var made       = {};

		transaction {
			variables.hearings.updateInFirm( arguments.firmId, found.id, arguments.version, { status : "adjourned", adjournmentReason : reason } );
			made = variables.hearings.insert( arguments.firmId, data );
			note(
				arguments.firmId,
				arguments.user,
				found.proceedingId,
				"Hearing adjourned: #labelOf( found.kind )#, #describeListing( found )# to #describeListing( made )#",
				"#proceeding.title#. Reason: #reason#"
			);
		}

		return made;
	}

	/** Taken out of the list with no new date. @input reason */
	struct function vacateHearing( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var found  = requireChild( variables.hearings, arguments.firmId, arguments.user, arguments.id, "No such hearing." );
		var reason = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 1000, variables.ERROR, true );

		if ( found.status != "listed" ) {
			throw( type = variables.STATE, message = "Only a listed hearing can be vacated.", extendedInfo = "status" );
		}

		var updated = {};

		transaction {
			updated = variables.hearings.updateInFirm( arguments.firmId, found.id, arguments.version, { status : "vacated", adjournmentReason : reason } );
			note( arguments.firmId, arguments.user, found.proceedingId, "Hearing vacated: #labelOf( found.kind )#, #describeListing( found )#", reason );
		}

		return updated;
	}

	/* ============================================================ orders */

	struct function getOrder( required numeric firmId, required struct user, required numeric id ){
		var found = childOf( variables.orders, arguments.firmId, arguments.user, arguments.id );

		if ( !found.isEmpty() ) {
			found[ "obligations" ] = variables.obligations.forOrder( arguments.firmId, found.id );
		}

		return found;
	}

	/**
	 * @input proceedingId, madeOn, summary, and optionally hearingId, kind,
	 *        judicialOfficer, orderText, sourceReference
	 */
	struct function createOrder( required numeric firmId, required struct user, required struct input ){
		var found = variables.access.requireProceeding( arguments.firmId, arguments.user, readRequiredId( arguments.input, "proceedingId" ) );
		var data  = cleanOrder( arguments.firmId, found.id, arguments.input, true );
		var made  = {};

		data[ "proceedingId" ] = found.id;

		transaction {
			made = variables.orders.insert( arguments.firmId, data );
			note( arguments.firmId, arguments.user, found.id, "Orders made: #made.summary#", "#found.title#, #made.madeOn#" );
		}

		return getOrder( arguments.firmId, arguments.user, made.id );
	}

	/**
	 * What its obligations were checked against (date, text, reference,
	 * listing) is frozen once one became a deadline; before that, changing it
	 * clears their verification.
	 */
	struct function updateOrder( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var found   = requireChild( variables.orders, arguments.firmId, arguments.user, arguments.id, "No such order." );
		var data    = cleanOrder( arguments.firmId, found.proceedingId, arguments.input, false );
		var changed = false;

		for ( var key in [ "madeOn", "orderText", "sourceReference", "hearingId" ] ) {
			if ( structKeyExists( data, key ) && toString( data[ key ] ) != toString( found[ key ] ) && !( key == "hearingId" && val( data[ key ] ) == val( found[ key ] ) ) ) {
				changed = true;
			}
		}

		var duties = variables.obligations.forOrder( arguments.firmId, found.id );

		if ( changed ) {
			for ( var duty in duties ) {
				if ( len( duty.deadlineId ) ) {
					throw( type = "Proceedings.OrderInUse", message = "A deadline was made from this order, so what it says can no longer change.", extendedInfo = "id" );
				}
			}
		}

		transaction {
			variables.orders.updateInFirm( arguments.firmId, found.id, arguments.version, data );

			if ( changed ) {
				for ( var checked in duties ) {
					if ( len( checked.verifiedAt ) ) {
						variables.obligations.updateInFirm( arguments.firmId, checked.id, checked.version, { verifiedByUserId : 0, verifiedBy : "", verifiedAt : "" } );
					}
				}
			}
		}

		return getOrder( arguments.firmId, arguments.user, found.id );
	}

	/** Refused once any of its obligations has become a deadline. */
	function removeOrder( required numeric firmId, required struct user, required numeric id ){
		var found = getOrder( arguments.firmId, arguments.user, arguments.id );

		if ( found.isEmpty() ) {
			return this;
		}

		for ( var obligation in found.obligations ) {
			if ( len( obligation.deadlineId ) ) {
				throw( type = "Proceedings.OrderInUse", message = "A deadline was made from this order. Vacate the deadline instead.", extendedInfo = "id" );
			}
		}

		transaction {
			requireNotHeld( arguments.firmId, found.proceedingId );
			variables.orders.deleteInFirm( arguments.firmId, found.id );
		}

		return this;
	}

	/* ======================================================= obligations */

	struct function getObligation( required numeric firmId, required struct user, required numeric id ){
		var found = arguments.id > 0 ? variables.obligations.findInFirm( arguments.firmId, arguments.id ) : {};

		if ( found.isEmpty() || getOrder( arguments.firmId, arguments.user, found.courtOrderId ).isEmpty() ) {
			return {};
		}

		return found;
	}

	/** @input courtOrderId, description, pageReference, and optionally obligedParty, dueOn, dueTime, timezone */
	struct function createObligation( required numeric firmId, required struct user, required struct input ){
		var order = getOrder( arguments.firmId, arguments.user, readRequiredId( arguments.input, "courtOrderId" ) );

		if ( order.isEmpty() ) {
			throw( type = "Proceedings.NotFound", message = "No such order." );
		}

		var data = cleanObligation( arguments.input, true );

		data[ "courtOrderId" ]     = order.id;
		data[ "recordedByUserId" ] = val( arguments.user.id );
		data[ "sortOrder" ]        = order.obligations.len() + 1;

		return variables.obligations.insert( arguments.firmId, data );
	}

	/** Any change to what was checked clears the verification. Refused once it is a deadline. */
	struct function updateObligation( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var found = requireObligation( arguments.firmId, arguments.user, arguments.id );

		requireUnscheduled( found );

		var data = cleanObligation( arguments.input, false );

		data[ "recordedByUserId" ] = val( arguments.user.id );
		data[ "verifiedByUserId" ] = 0;
		data[ "verifiedBy" ]       = "";
		data[ "verifiedAt" ]       = "";

		return variables.obligations.updateInFirm( arguments.firmId, found.id, arguments.version, data );
	}

	function removeObligation( required numeric firmId, required struct user, required numeric id ){
		var found = getObligation( arguments.firmId, arguments.user, arguments.id );

		if ( !found.isEmpty() ) {
			requireUnscheduled( found );

			var order = getOrder( arguments.firmId, arguments.user, found.courtOrderId );

			transaction {
				requireNotHeld( arguments.firmId, order.proceedingId );
				variables.obligations.deleteInFirm( arguments.firmId, found.id );
			}
		}

		return this;
	}

	/** Checked against the order's page by someone other than who recorded it. */
	struct function verifyObligation( required numeric firmId, required struct user, required numeric id, required numeric version ){
		var found = requireObligation( arguments.firmId, arguments.user, arguments.id );

		if ( len( found.verifiedAt ) ) {
			throw( type = variables.STATE, message = "This obligation is already verified.", extendedInfo = "status" );
		}

		if ( len( found.recordedByUserId ) && found.recordedByUserId == val( arguments.user.id ) ) {
			throw( type = variables.STATE, message = "Someone other than the person who recorded it must verify it against the order.", extendedInfo = "status" );
		}

		return variables.obligations.updateInFirm(
			arguments.firmId,
			found.id,
			arguments.version,
			{ verifiedByUserId : val( arguments.user.id ), verifiedBy : left( arguments.user.name, 150 ), verifiedAt : now() }
		);
	}

	/**
	 * Make a deadline on a matter from a verified obligation with a date.
	 *
	 * @input matterId (needed when the proceeding has more than one matter)
	 * @return the obligation, with `deadlineId` set
	 */
	struct function scheduleObligation( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var found = requireObligation( arguments.firmId, arguments.user, arguments.id );

		requireUnscheduled( found );

		if ( !len( found.verifiedAt ) ) {
			throw( type = variables.STATE, message = "Verify the obligation against the order first.", extendedInfo = "status" );
		}

		if ( !len( found.dueOn ) ) {
			throw( type = variables.ERROR, message = "This obligation has no date to make a deadline from.", extendedInfo = "dueOn" );
		}

		var order      = variables.orders.findInFirm( arguments.firmId, found.courtOrderId );
		var proceeding = variables.access.requireProceeding( arguments.firmId, arguments.user, order.proceedingId );
		var matterId   = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );
		var linked     = false;

		if ( matterId == 0 && proceeding.matters.len() == 1 ) {
			matterId = proceeding.matters[ 1 ].matterId;
		}

		for ( var link in proceeding.matters ) {
			if ( link.matterId == matterId ) {
				linked = true;
			}
		}

		if ( !linked ) {
			throw( type = variables.ERROR, message = "Choose one of the proceeding's matters.", extendedInfo = "matterId" );
		}

		variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		var updated = {};

		transaction {
			var made = variables.deadlines.createFromObligation( arguments.firmId, arguments.user, matterId, proceeding.id, found, order );

			updated = variables.obligations.updateInFirm( arguments.firmId, found.id, arguments.version, { deadlineId : made.id } );
		}

		return updated;
	}

	/* =========================================================== filings */

	struct function getFiling( required numeric firmId, required struct user, required numeric id ){
		return childOf( variables.filings, arguments.firmId, arguments.user, arguments.id );
	}

	/** @input proceedingId, documentTitle, and optionally filedBy, filingMethod, status, lodgedOn, acceptedOn, courtReference, notes */
	struct function createFiling( required numeric firmId, required struct user, required struct input ){
		var found = variables.access.requireProceeding( arguments.firmId, arguments.user, readRequiredId( arguments.input, "proceedingId" ) );
		var data  = cleanFiling( arguments.input, true );

		data[ "proceedingId" ] = found.id;

		return variables.filings.insert( arguments.firmId, data );
	}

	struct function updateFiling( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var found = requireChild( variables.filings, arguments.firmId, arguments.user, arguments.id, "No such filing." );

		return variables.filings.updateInFirm( arguments.firmId, found.id, arguments.version, cleanFiling( arguments.input, false ) );
	}

	function removeFiling( required numeric firmId, required struct user, required numeric id ){
		var found = getFiling( arguments.firmId, arguments.user, arguments.id );

		if ( !found.isEmpty() ) {
			transaction {
				requireNotHeld( arguments.firmId, found.proceedingId );
				variables.filings.deleteInFirm( arguments.firmId, found.id );
			}
		}

		return this;
	}

	/* ========================================================== services */

	struct function getService( required numeric firmId, required struct user, required numeric id ){
		return childOf( variables.services, arguments.firmId, arguments.user, arguments.id );
	}

	/**
	 * @input proceedingId, documentTitle, serviceMethod, servedOn, and
	 *        servedOnId (a contact) or servedOnName; optionally filingId,
	 *        servedTime, servedBy, proofOfService, notes
	 */
	struct function createService( required numeric firmId, required struct user, required struct input ){
		var found = variables.access.requireProceeding( arguments.firmId, arguments.user, readRequiredId( arguments.input, "proceedingId" ) );
		var data  = cleanService( arguments.firmId, found.id, arguments.input, true );

		data[ "proceedingId" ] = found.id;

		return variables.services.insert( arguments.firmId, data );
	}

	struct function updateService( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var found = requireChild( variables.services, arguments.firmId, arguments.user, arguments.id, "No such service record." );

		return variables.services.updateInFirm( arguments.firmId, found.id, arguments.version, cleanService( arguments.firmId, found.proceedingId, arguments.input, false ) );
	}

	function removeService( required numeric firmId, required struct user, required numeric id ){
		var found = getService( arguments.firmId, arguments.user, arguments.id );

		if ( !found.isEmpty() ) {
			transaction {
				requireNotHeld( arguments.firmId, found.proceedingId );
				variables.services.deleteInFirm( arguments.firmId, found.id );
			}
		}

		return this;
	}

	/* ========================================================= internals */

	/** Refuse while any matter of the proceeding is on a legal hold. Call first inside a `transaction`. */
	private function requireNotHeld( required numeric firmId, required numeric proceedingId ){
		variables.holds.requireNotHeld(
			arguments.firmId,
			variables.links.mattersOf( arguments.firmId, arguments.proceedingId ).map( ( link ) => link.matterId )
		);
	}

	/** A row of a child table whose proceeding the user can see, else {}. */
	private struct function childOf( required any repository, required numeric firmId, required struct user, required numeric id ){
		var found = arguments.id > 0 ? arguments.repository.findInFirm( arguments.firmId, arguments.id ) : {};

		if ( found.isEmpty() || !variables.access.canSeeProceeding( arguments.firmId, arguments.user, found.proceedingId ) ) {
			return {};
		}

		return found;
	}

	private struct function requireChild( required any repository, required numeric firmId, required struct user, required numeric id, required string message ){
		var found = childOf( arguments.repository, arguments.firmId, arguments.user, arguments.id );

		if ( found.isEmpty() ) {
			throw( type = "Proceedings.NotFound", message = arguments.message );
		}

		return found;
	}

	private struct function requireObligation( required numeric firmId, required struct user, required numeric id ){
		var found = getObligation( arguments.firmId, arguments.user, arguments.id );

		if ( found.isEmpty() ) {
			throw( type = "Proceedings.NotFound", message = "No such obligation." );
		}

		return found;
	}

	private function requireUnscheduled( required struct obligation ){
		if ( len( arguments.obligation.deadlineId ) ) {
			throw(
				type         = variables.STATE,
				message      = "A deadline was made from this obligation. Change the deadline instead, with a reason.",
				extendedInfo = "status"
			);
		}
	}

	private numeric function readRequiredId( required struct input, required string field ){
		var id = reader.readId( reader.valueOf( arguments.input, arguments.field ), arguments.field, variables.ERROR );

		if ( id == 0 ) {
			throw( type = variables.ERROR, message = "This field is required.", extendedInfo = arguments.field );
		}

		return id;
	}

	private struct function cleanListing( required struct input ){
		return {
			listedOn   : reader.readDate( reader.valueOf( arguments.input, "listedOn" ), "listedOn", variables.ERROR, true ),
			listedTime : variables.dates.readTime( reader.valueOf( arguments.input, "listedTime" ), "listedTime", variables.ERROR ),
			timezone   : variables.dates.readZone( reader.valueOf( arguments.input, "timezone" ), "timezone", variables.ERROR )
		};
	}

	private struct function cleanProceeding( required struct input, required boolean isCreate ){
		var given = arguments.input;
		var data  = {};

		if ( arguments.isCreate || structKeyExists( given, "title" ) ) {
			data[ "title" ] = reader.readText( reader.valueOf( given, "title" ), "title", 255, variables.ERROR, true );
		}

		if ( arguments.isCreate || structKeyExists( given, "courtName" ) ) {
			data[ "courtName" ] = reader.readText( reader.valueOf( given, "courtName" ), "courtName", 150, variables.ERROR, true );
		}

		for ( var field in [ { key : "registry", max : 100 }, { key : "division", max : 100 }, { key : "fileNumber", max : 60 } ] ) {
			if ( structKeyExists( given, field.key ) ) {
				data[ field.key ] = reader.readText( given[ field.key ], field.key, field.max, variables.ERROR );
			}
		}

		if ( structKeyExists( given, "notes" ) ) {
			data[ "notes" ] = reader.readText( given.notes, "notes", 20000, variables.ERROR );
		}

		if ( structKeyExists( given, "status" ) ) {
			data[ "status" ] = reader.readChoice( given.status, variables.STATUSES, "status", variables.ERROR );
		}

		for ( var key in [ "commencedOn", "concludedOn" ] ) {
			if ( structKeyExists( given, key ) ) {
				data[ key ] = reader.readDate( given[ key ], key, variables.ERROR );
			}
		}

		if ( structKeyExists( given, "jurisdictionId" ) ) {
			var jurisdictionId = reader.readId( given.jurisdictionId, "jurisdictionId", variables.ERROR );

			if ( jurisdictionId > 0 && !variables.proceedings.jurisdictionExists( jurisdictionId ) ) {
				throw( type = variables.ERROR, message = "Choose a jurisdiction.", extendedInfo = "jurisdictionId" );
			}

			data[ "jurisdictionId" ] = jurisdictionId;
		}

		return data;
	}

	private struct function cleanHearing( required numeric firmId, required numeric proceedingId, required struct input, required boolean isCreate ){
		var given = arguments.input;
		var data  = {};

		if ( arguments.isCreate || structKeyExists( given, "kind" ) ) {
			data[ "kind" ] = reader.readChoice( reader.valueOf( given, "kind", "directions" ), variables.HEARING_KINDS, "kind", variables.ERROR );
		}

		for ( var field in [ { key : "location", max : 255 }, { key : "judicialOfficer", max : 150 } ] ) {
			if ( structKeyExists( given, field.key ) ) {
				data[ field.key ] = reader.readText( given[ field.key ], field.key, field.max, variables.ERROR );
			}
		}

		if ( structKeyExists( given, "appearingStaffId" ) ) {
			var staffId = reader.readId( given.appearingStaffId, "appearingStaffId", variables.ERROR );

			if ( staffId > 0 && !variables.access.staffMayWorkOnProceeding( arguments.firmId, staffId, arguments.proceedingId ) ) {
				throw( type = variables.ERROR, message = "Choose an active staff member who can see this proceeding's matter.", extendedInfo = "appearingStaffId" );
			}

			data[ "appearingStaffId" ] = staffId;
		}

		return data;
	}

	private struct function cleanOrder( required numeric firmId, required numeric proceedingId, required struct input, required boolean isCreate ){
		var given = arguments.input;
		var data  = {};

		if ( arguments.isCreate || structKeyExists( given, "madeOn" ) ) {
			data[ "madeOn" ] = reader.readDate( reader.valueOf( given, "madeOn" ), "madeOn", variables.ERROR, true );
		}

		if ( arguments.isCreate || structKeyExists( given, "summary" ) ) {
			data[ "summary" ] = reader.readText( reader.valueOf( given, "summary" ), "summary", 255, variables.ERROR, true );
		}

		if ( arguments.isCreate || structKeyExists( given, "kind" ) ) {
			data[ "kind" ] = reader.readChoice( reader.valueOf( given, "kind", "interlocutory" ), variables.ORDER_KINDS, "kind", variables.ERROR );
		}

		for ( var field in [ { key : "judicialOfficer", max : 150 }, { key : "sourceReference", max : 255 }, { key : "orderText", max : 200000 } ] ) {
			if ( structKeyExists( given, field.key ) ) {
				data[ field.key ] = reader.readText( given[ field.key ], field.key, field.max, variables.ERROR );
			}
		}

		if ( structKeyExists( given, "hearingId" ) ) {
			var hearingId = reader.readId( given.hearingId, "hearingId", variables.ERROR );

			if ( hearingId > 0 ) {
				var hearing = variables.hearings.findInFirm( arguments.firmId, hearingId );

				if ( hearing.isEmpty() || hearing.proceedingId != arguments.proceedingId ) {
					throw( type = variables.ERROR, message = "Choose a hearing of this proceeding.", extendedInfo = "hearingId" );
				}
			}

			data[ "hearingId" ] = hearingId;
		}

		return data;
	}

	private struct function cleanObligation( required struct input, required boolean isCreate ){
		var given = arguments.input;
		var data  = {};

		if ( arguments.isCreate || structKeyExists( given, "description" ) ) {
			data[ "description" ] = reader.readText( reader.valueOf( given, "description" ), "description", 1000, variables.ERROR, true );
		}

		// The page or paragraph of the order it comes from, so it can be checked.
		if ( arguments.isCreate || structKeyExists( given, "pageReference" ) ) {
			data[ "pageReference" ] = reader.readText( reader.valueOf( given, "pageReference" ), "pageReference", 60, variables.ERROR, true );
		}

		if ( arguments.isCreate || structKeyExists( given, "obligedParty" ) ) {
			data[ "obligedParty" ] = reader.readChoice( reader.valueOf( given, "obligedParty", "us" ), variables.PARTIES, "obligedParty", variables.ERROR );
		}

		if ( structKeyExists( given, "dueOn" ) ) {
			data[ "dueOn" ] = reader.readDate( given.dueOn, "dueOn", variables.ERROR );
		}

		if ( structKeyExists( given, "dueTime" ) ) {
			data[ "dueTime" ] = variables.dates.readTime( given.dueTime, "dueTime", variables.ERROR );
		}

		if ( arguments.isCreate || structKeyExists( given, "timezone" ) ) {
			data[ "timezone" ] = variables.dates.readZone( reader.valueOf( given, "timezone" ), "timezone", variables.ERROR );
		}

		return data;
	}

	private struct function cleanFiling( required struct input, required boolean isCreate ){
		var given = arguments.input;
		var data  = {};

		if ( arguments.isCreate || structKeyExists( given, "documentTitle" ) ) {
			data[ "documentTitle" ] = reader.readText( reader.valueOf( given, "documentTitle" ), "documentTitle", 255, variables.ERROR, true );
		}

		if ( arguments.isCreate || structKeyExists( given, "filedBy" ) ) {
			data[ "filedBy" ] = reader.readChoice( reader.valueOf( given, "filedBy", "us" ), variables.FILED_BY, "filedBy", variables.ERROR );
		}

		if ( arguments.isCreate || structKeyExists( given, "filingMethod" ) ) {
			data[ "filingMethod" ] = reader.readChoice( reader.valueOf( given, "filingMethod", "online" ), variables.FILING_METHODS, "filingMethod", variables.ERROR );
		}

		if ( arguments.isCreate || structKeyExists( given, "status" ) ) {
			data[ "status" ] = reader.readChoice( reader.valueOf( given, "status", "prepared" ), variables.FILING_STATES, "status", variables.ERROR );
		}

		for ( var key in [ "lodgedOn", "acceptedOn" ] ) {
			if ( structKeyExists( given, key ) ) {
				data[ key ] = reader.readDate( given[ key ], key, variables.ERROR );
			}
		}

		for ( var field in [ { key : "courtReference", max : 100 }, { key : "notes", max : 1000 } ] ) {
			if ( structKeyExists( given, field.key ) ) {
				data[ field.key ] = reader.readText( given[ field.key ], field.key, field.max, variables.ERROR );
			}
		}

		return data;
	}

	private struct function cleanService( required numeric firmId, required numeric proceedingId, required struct input, required boolean isCreate ){
		var given = arguments.input;
		var data  = {};

		if ( arguments.isCreate || structKeyExists( given, "documentTitle" ) ) {
			data[ "documentTitle" ] = reader.readText( reader.valueOf( given, "documentTitle" ), "documentTitle", 255, variables.ERROR, true );
		}

		if ( arguments.isCreate || structKeyExists( given, "serviceMethod" ) ) {
			data[ "serviceMethod" ] = reader.readChoice( reader.valueOf( given, "serviceMethod" ), variables.SERVICE_METHODS, "serviceMethod", variables.ERROR );
		}

		if ( arguments.isCreate || structKeyExists( given, "servedOn" ) ) {
			data[ "servedOn" ] = reader.readDate( reader.valueOf( given, "servedOn" ), "servedOn", variables.ERROR, true );
		}

		if ( structKeyExists( given, "servedTime" ) ) {
			data[ "servedTime" ] = variables.dates.readTime( given.servedTime, "servedTime", variables.ERROR );
		}

		for ( var field in [ { key : "servedBy", max : 150 }, { key : "proofOfService", max : 255 }, { key : "notes", max : 1000 } ] ) {
			if ( structKeyExists( given, field.key ) ) {
				data[ field.key ] = reader.readText( given[ field.key ], field.key, field.max, variables.ERROR );
			}
		}

		if ( structKeyExists( given, "filingId" ) ) {
			var filingId = reader.readId( given.filingId, "filingId", variables.ERROR );

			if ( filingId > 0 ) {
				var filing = variables.filings.findInFirm( arguments.firmId, filingId );

				if ( filing.isEmpty() || filing.proceedingId != arguments.proceedingId ) {
					throw( type = variables.ERROR, message = "Choose a filing of this proceeding.", extendedInfo = "filingId" );
				}
			}

			data[ "filingId" ] = filingId;
		}

		// Served on a contact (whose name is kept as it was then), or on someone named.
		if ( structKeyExists( given, "servedOnId" ) ) {
			var contactId = reader.readId( given.servedOnId, "servedOnId", variables.ERROR );

			if ( contactId > 0 ) {
				var name = variables.links.contactName( arguments.firmId, contactId );

				if ( !len( name ) ) {
					throw( type = variables.ERROR, message = "Choose a contact of this firm.", extendedInfo = "servedOnId" );
				}

				data[ "servedOnName" ] = left( name, 255 );
			}

			data[ "servedOnId" ] = contactId;
		}

		// A typed name replaces the contact, so the two never disagree.
		if ( structKeyExists( given, "servedOnName" ) && !( structKeyExists( data, "servedOnId" ) && data.servedOnId > 0 ) ) {
			data[ "servedOnName" ] = reader.readText( given.servedOnName, "servedOnName", 255, variables.ERROR, true );
			data[ "servedOnId" ]   = 0;
		}

		if ( !arguments.isCreate && structKeyExists( data, "servedOnId" ) && data.servedOnId == 0 && !structKeyExists( data, "servedOnName" ) ) {
			throw( type = variables.ERROR, message = "Say who it was served on.", extendedInfo = "servedOnName" );
		}

		if ( arguments.isCreate && !structKeyExists( data, "servedOnName" ) ) {
			throw( type = variables.ERROR, message = "Say who it was served on.", extendedInfo = "servedOnName" );
		}

		return data;
	}

	/** Each hearing with the date it was adjourned from or to, and the appearing person's name. */
	private array function decorateHearings( required numeric firmId, required array found ){
		var staffIds = [];

		for ( var hearing in arguments.found ) {
			if ( len( hearing.appearingStaffId ) && !staffIds.find( hearing.appearingStaffId ) ) {
				staffIds.append( hearing.appearingStaffId );
			}
		}

		var names = variables.links.staffNames( arguments.firmId, staffIds );

		for ( var shown in arguments.found ) {
			shown[ "appearingName" ]   = len( shown.appearingStaffId ) && structKeyExists( names, toString( shown.appearingStaffId ) ) ? names[ toString( shown.appearingStaffId ) ] : "";
			shown[ "adjournedToId" ]   = "";

			for ( var other in arguments.found ) {
				if ( len( other.adjournedFromHearingId ) && other.adjournedFromHearingId == shown.id ) {
					shown[ "adjournedToId" ] = other.id;
				}
			}
		}

		return arguments.found;
	}

	/** "2027-02-03 10:00 Australia/Sydney" */
	private string function describeListing( required struct hearing ){
		return trim( arguments.hearing.listedOn & " " & arguments.hearing.listedTime ) & " " & arguments.hearing.timezone;
	}

	private string function labelOf( required string value ){
		return uCase( left( arguments.value, 1 ) ) & replace( mid( arguments.value, 2, 100 ), "_", " ", "all" );
	}

	/** On the timeline of every matter of the proceeding. */
	private function note(
		required numeric firmId,
		required struct user,
		required numeric proceedingId,
		required string summary,
		string body = ""
	){
		for ( var link in variables.links.mattersOf( arguments.firmId, arguments.proceedingId ) ) {
			variables.timeline.add(
				arguments.firmId,
				link.matterId,
				"court",
				left( arguments.summary, 255 ),
				arguments.body,
				val( arguments.user.id ),
				arguments.user.name
			);
		}
	}

}
