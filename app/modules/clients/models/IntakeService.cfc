/**
 * Enquiries (plan B01): prospective work, from first contact to the clients
 * it becomes.
 *
 *     open ──accept──> accepted ──convert──> converted
 *       │                  │
 *       └──decline / withdraw──> declined / withdrawn
 *
 * Only minimal details are taken before the conflict check: the parties are
 * names, emails and phones as typed, not contacts. An enquiry can be
 * accepted only once a lawyer has decided its current conflict check allows
 * the firm to act (ConflictService.clearanceFor). Changing the parties
 * supersedes the checks and, if the enquiry was accepted, reopens it.
 *
 * Converting creates (or reuses) a contact and a client for each prospective
 * client, once: the enquiry row is locked for the conversion, and a party
 * that already has a client is skipped, so converting twice, or twice at
 * once, returns the same clients. Matters come from conversion in group 8.
 */
component singleton {

	property name="enquiries"     inject="EnquiryRepository@clients";
	property name="parties"       inject="EnquiryPartyRepository@clients";
	property name="consultations" inject="ConsultationRepository@clients";
	property name="conflicts"     inject="ConflictService@clients";
	property name="contactService" inject="ContactService@clients";
	property name="clientService" inject="ClientService@clients";
	property name="clientRecords" inject="ClientRepository@clients";
	property name="contactRecords" inject="ContactRepository@clients";
	property name="areas"         inject="PracticeAreaRepository@setup";
	property name="matterTypes"   inject="MatterTypeRepository@setup";
	property name="staffRecords"  inject="StaffRepository@core";
	property name="reader"        inject="ValueReader@clients";

	variables.ERROR       = "Intake.InvalidEnquiry";
	variables.SOURCE_LIST = [ "phone", "email", "web", "walk_in", "referral", "other" ];
	variables.STATUS_LIST = [ "open", "accepted", "declined", "withdrawn", "converted" ];
	variables.ROLE_LIST   = [ "prospective_client", "other_party", "related_party" ];
	variables.MAX_PARTIES = 30;

	/* ---------------------------------------------------------------- reads */

	numeric function count( required numeric firmId, struct filters = {} ){
		return variables.enquiries.countSearch( arguments.firmId, cleanFilters( arguments.filters ) );
	}

	/** A page of enquiries, newest first, each with its parties. */
	array function list(
		required numeric firmId,
		struct filters = {},
		numeric limit  = 25,
		numeric offset = 0
	){
		var page  = variables.enquiries.search( arguments.firmId, cleanFilters( arguments.filters ), arguments.limit, arguments.offset );
		var found = variables.parties.listFor( arguments.firmId, page.map( ( e ) => e.id ) );

		for ( var i = 1; i <= page.len(); i++ ) {
			var record = page[ i ];

			record[ "parties" ] = reader.valueOf( found, toString( record.id ), [] );
			page[ i ]           = record;
		}

		return page;
	}

	/**
	 * One enquiry with its parties, consultations, conflict checks and where
	 * its clearance stands, or an empty struct.
	 */
	struct function get( required numeric firmId, required numeric id ){
		var record = variables.enquiries.findInFirm( arguments.firmId, arguments.id );

		if ( record.isEmpty() ) {
			return {};
		}

		record[ "parties" ] = reader.valueOf(
			variables.parties.listFor( arguments.firmId, [ record.id ] ),
			toString( record.id ),
			[]
		);
		record[ "consultations" ]  = variables.consultations.listForFirm( firmId = arguments.firmId, filters = { "enquiry_id" : record.id } );
		record[ "conflictChecks" ] = variables.conflicts.listForEnquiry( arguments.firmId, record.id );
		record[ "clearance" ]      = variables.conflicts.clearanceFor( arguments.firmId, record.id );

		return record;
	}

	/* --------------------------------------------------------------- writes */

	/**
	 * @input parties (at least one), and optionally receivedAt, source,
	 *        summary, practiceAreaId, matterTypeId, assignedStaffId,
	 *        urgentDate, urgentNote.
	 *
	 * @throws Intake.InvalidEnquiry (field in extendedInfo)
	 */
	struct function create( required numeric firmId, required struct input ){
		var data       = cleanFields( arguments.firmId, arguments.input, true );
		var partyList  = cleanParties( arguments.firmId, reader.valueOf( arguments.input, "parties", "" ), true );
		var created    = {};

		data[ "status" ] = "open";

		if ( !len( reader.valueOf( data, "receivedAt" ) ) ) {
			data[ "receivedAt" ] = dateTimeFormat( now(), "yyyy-mm-dd HH:nn:ss" );
		}

		transaction {
			created = variables.enquiries.insert( arguments.firmId, data );
			variables.parties.replaceFor( arguments.firmId, created.id, partyList );
		}

		return get( arguments.firmId, created.id );
	}

	/**
	 * Only what is sent changes. `parties`, when sent, replaces the list,
	 * supersedes the conflict checks, and reopens an accepted enquiry.
	 *
	 * @throws Intake.NotFound, Intake.InvalidEnquiry, Intake.InvalidState, Persistence.Stale
	 */
	struct function update(
		required numeric firmId,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireEnquiry( arguments.firmId, arguments.id );

		requireStatus( current, [ "open", "accepted" ], "changed" );

		var data       = cleanFields( arguments.firmId, arguments.input, false );
		var partiesSent = structKeyExists( arguments.input, "parties" );
		var partyList  = partiesSent ? cleanParties( arguments.firmId, arguments.input.parties, true ) : [];

		if ( partiesSent && current.status == "accepted" ) {
			data[ "status" ] = "open";
		}

		transaction {
			variables.enquiries.updateInFirm( arguments.firmId, arguments.id, arguments.version, data );

			if ( partiesSent ) {
				variables.parties.replaceFor( arguments.firmId, arguments.id, partyList );
				variables.conflicts.supersedeFor( arguments.firmId, arguments.id );
			}
		}

		return get( arguments.firmId, arguments.id );
	}

	/**
	 * Say that a prospective client is a contact the conflict check found, so
	 * converting uses that contact and its client instead of making a second
	 * one. The check and its decision stand: the names searched for have not
	 * changed, and the contact is one the lawyer already saw.
	 *
	 * @input partyId, contactId (0 undoes the link)
	 *
	 * @throws Intake.NotFound, Intake.InvalidEnquiry, Intake.InvalidState, Persistence.Stale
	 */
	struct function linkParty(
		required numeric firmId,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = get( arguments.firmId, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Intake.NotFound", message = "No such enquiry." );
		}

		requireStatus( current, [ "open", "accepted" ], "changed" );

		var partyId   = reader.readId( reader.valueOf( arguments.input, "partyId", 0 ), "partyId", variables.ERROR );
		var contactId = reader.readId( reader.valueOf( arguments.input, "contactId", 0 ), "contactId", variables.ERROR );
		var party     = {};

		for ( var candidate in current.parties ) {
			if ( candidate.id == partyId ) {
				party = candidate;
			} else if ( contactId > 0 && candidate.contactId == contactId ) {
				invalid( "contactId", "#candidate.label# is already linked to that contact." );
			}
		}

		if ( party.isEmpty() || party.role != "prospective_client" ) {
			invalid( "partyId", "Choose a prospective client of this enquiry." );
		}

		if ( contactId > 0 ) {
			var linked = variables.contactRecords.findInFirm( arguments.firmId, contactId );

			if ( linked.isEmpty() || !variables.conflicts.foundFor( current.conflictChecks, party, contactId ) ) {
				invalid( "contactId", "Choose a contact the current conflict check found for #party.label#." );
			}

			if ( linked.kind != party.kind ) {
				invalid( "contactId", "That contact is a different kind (#linked.kind#)." );
			}
		}

		transaction {
			// Fails if anything about the enquiry moved since it was read above.
			variables.enquiries.updateInFirm( arguments.firmId, arguments.id, arguments.version, {} );
			variables.parties.setContact( arguments.firmId, party.id, contactId );
		}

		return get( arguments.firmId, arguments.id );
	}

	/**
	 * The firm will act. Needs a current conflict check that a lawyer has
	 * cleared (with consent recorded where the decision needs it).
	 *
	 * @throws Intake.InvalidState
	 */
	struct function accept( required numeric firmId, required numeric id, required numeric version ){
		var current = requireEnquiry( arguments.firmId, arguments.id );

		requireStatus( current, [ "open" ], "accepted" );
		requireVersion( current, arguments.version );

		transaction {
			// Locked so the parties cannot change between the clearance and
			// the acceptance. A throw here rolls the transaction back.
			var lockedStatus = variables.enquiries.lockStatus( arguments.firmId, arguments.id );

			if ( lockedStatus != "open" ) {
				throw(
					type         = "Intake.InvalidState",
					message      = "This enquiry is #lockedStatus#, so it cannot be accepted.",
					extendedInfo = "status"
				);
			}

			var clearance = variables.conflicts.clearanceFor( arguments.firmId, arguments.id );

			if ( !clearance.cleared ) {
				throw( type = "Intake.InvalidState", message = clearance.reason, extendedInfo = "status" );
			}

			variables.enquiries.setStatus( arguments.firmId, arguments.id, "accepted" );
		}

		return get( arguments.firmId, arguments.id );
	}

	/**
	 * The firm will not act (`declined`, a reason is required) or the
	 * enquirer has gone elsewhere (`withdrawn`).
	 */
	struct function close(
		required numeric firmId,
		required numeric id,
		required numeric version,
		required string outcome,
		required any reason
	){
		var current = requireEnquiry( arguments.firmId, arguments.id );

		requireStatus( current, [ "open", "accepted" ], arguments.outcome );
		requireVersion( current, arguments.version );

		var why = reader.readText(
			arguments.reason,
			"outcomeReason",
			500,
			variables.ERROR,
			arguments.outcome == "declined"
		);

		variables.enquiries.setStatus( arguments.firmId, arguments.id, arguments.outcome, why );

		return get( arguments.firmId, arguments.id );
	}

	/**
	 * Make each prospective client a contact (or use the one it is linked
	 * to) and a client (or use the one that contact already is). Once: a
	 * second call returns the same result.
	 *
	 * @throws Intake.InvalidState unless the enquiry is accepted (or already converted)
	 */
	struct function convert( required numeric firmId, required numeric id ){
		requireEnquiry( arguments.firmId, arguments.id );

		transaction {
			// The lock is what makes two conversions at once safe: the second
			// waits here, then sees `converted`.
			var lockedStatus = variables.enquiries.lockStatus( arguments.firmId, arguments.id );

			if ( lockedStatus == "accepted" ) {
				convertParties( arguments.firmId, arguments.id );
				variables.enquiries.setStatus( firmId = arguments.firmId, id = arguments.id, status = "converted", converted = true );
			} else if ( lockedStatus != "converted" ) {
				transaction action="rollback";
				throw(
					type         = "Intake.InvalidState",
					message      = "Only an accepted enquiry can be converted. This one is #lockedStatus#.",
					extendedInfo = "status"
				);
			}
		}

		return get( arguments.firmId, arguments.id );
	}

	/* -------------------------------------------------------- consultations */

	/**
	 * @input enquiryId, heldAt, and optionally durationMinutes, staffId, notes.
	 */
	struct function addConsultation( required numeric firmId, required struct input ){
		var enquiryId = reader.readId( reader.valueOf( arguments.input, "enquiryId" ), "enquiryId", variables.ERROR );

		if ( enquiryId == 0 || variables.enquiries.findInFirm( arguments.firmId, enquiryId ).isEmpty() ) {
			invalid( "enquiryId", "Choose an enquiry of this firm." );
		}

		var data = cleanConsultation( arguments.firmId, arguments.input, true );

		data[ "enquiryId" ] = enquiryId;

		return variables.consultations.insert( arguments.firmId, data );
	}

	struct function getConsultation( required numeric firmId, required numeric id ){
		return variables.consultations.findInFirm( arguments.firmId, arguments.id );
	}

	struct function updateConsultation(
		required numeric firmId,
		required numeric id,
		required numeric version,
		required struct input
	){
		if ( variables.consultations.findInFirm( arguments.firmId, arguments.id ).isEmpty() ) {
			throw( type = "Intake.NotFound", message = "No such consultation." );
		}

		return variables.consultations.updateInFirm(
			arguments.firmId,
			arguments.id,
			arguments.version,
			cleanConsultation( arguments.firmId, arguments.input, false )
		);
	}

	function deleteConsultation( required numeric firmId, required numeric id ){
		if ( variables.consultations.findInFirm( arguments.firmId, arguments.id ).isEmpty() ) {
			throw( type = "Intake.NotFound", message = "No such consultation." );
		}

		variables.consultations.deleteInFirm( arguments.firmId, arguments.id );

		return this;
	}

	/* ----------------------------------------------------------- internals */

	private function convertParties( required numeric firmId, required numeric enquiryId ){
		var partyList = reader.valueOf( variables.parties.listFor( arguments.firmId, [ arguments.enquiryId ] ), toString( arguments.enquiryId ), [] );

		for ( var party in partyList ) {
			if ( party.role != "prospective_client" || len( party.clientId ) ) {
				continue;
			}

			var contactId = len( party.contactId ) ? party.contactId : 0;

			if ( contactId == 0 ) {
				contactId = variables.contactService.create( arguments.firmId, contactInputFrom( party ) ).id;
			}

			var standing = variables.clientRecords.forContacts( arguments.firmId, [ contactId ] );
			var clientId = structKeyExists( standing, toString( contactId ) )
				? standing[ toString( contactId ) ].id
				: variables.clientService.create( arguments.firmId, { contactId : contactId } ).id;

			variables.parties.setConverted( arguments.firmId, party.id, contactId, clientId );
		}
	}

	private struct function contactInputFrom( required struct party ){
		var contactInput = { "kind" : arguments.party.kind };

		if ( arguments.party.kind == "organisation" ) {
			contactInput[ "organisation" ] = { "legalName" : arguments.party.organisationName, "abn" : arguments.party.abn };
		} else {
			contactInput[ "individual" ] = {
				"givenNames"  : arguments.party.givenNames,
				"familyName"  : arguments.party.familyName,
				"dateOfBirth" : arguments.party.dateOfBirth
			};
		}

		if ( len( arguments.party.email ) ) {
			contactInput[ "emails" ] = [ { "email" : arguments.party.email } ];
		}

		if ( len( arguments.party.phone ) ) {
			contactInput[ "phones" ] = [ { "number" : arguments.party.phone } ];
		}

		return contactInput;
	}

	private struct function requireEnquiry( required numeric firmId, required numeric id ){
		var current = variables.enquiries.findInFirm( arguments.firmId, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Intake.NotFound", message = "No such enquiry." );
		}

		return current;
	}

	private function requireStatus( required struct current, required array allowed, required string verb ){
		if ( !arguments.allowed.find( arguments.current.status ) ) {
			throw(
				type         = "Intake.InvalidState",
				message      = "This enquiry is #arguments.current.status#, so it cannot be #arguments.verb#.",
				extendedInfo = "status"
			);
		}
	}

	/** A version of 0 means the caller did not send one. */
	private function requireVersion( required struct current, required numeric version ){
		if ( arguments.version > 0 && arguments.version != arguments.current.version ) {
			throw(
				type    = "Persistence.Stale",
				message = "Someone else changed this since you opened it. Reload it and try again."
			);
		}
	}

	private struct function cleanFilters( required struct filters ){
		var cleaned = { "q" : "", "status" : "" };

		for ( var name in cleaned ) {
			var given = reader.valueOf( arguments.filters, name );

			if ( isSimpleValue( given ) ) {
				cleaned[ name ] = left( trim( given ), 100 );
			}
		}

		if ( len( cleaned.status ) && !variables.STATUS_LIST.find( cleaned.status ) ) {
			cleaned.status = "none";
		}

		return cleaned;
	}

	private struct function cleanFields( required numeric firmId, required struct input, required boolean isCreate ){
		var data = {};

		if ( structKeyExists( arguments.input, "receivedAt" ) ) {
			data[ "receivedAt" ] = reader.readDateTime( arguments.input.receivedAt, "receivedAt", variables.ERROR );
		}

		if ( structKeyExists( arguments.input, "source" ) ) {
			data[ "source" ] = reader.readChoice( arguments.input.source, variables.SOURCE_LIST, "source", variables.ERROR );
		}

		if ( structKeyExists( arguments.input, "summary" ) ) {
			data[ "summary" ] = reader.readText( arguments.input.summary, "summary", 5000, variables.ERROR );
		}

		if ( structKeyExists( arguments.input, "urgentDate" ) ) {
			data[ "urgentDate" ] = reader.readDate( arguments.input.urgentDate, "urgentDate", variables.ERROR );
		}

		if ( structKeyExists( arguments.input, "urgentNote" ) ) {
			data[ "urgentNote" ] = reader.readText( arguments.input.urgentNote, "urgentNote", 255, variables.ERROR );
		}

		// Optional links: each must be this firm's. Another firm's id reads
		// as "no such", the same as one that never existed.
		if ( structKeyExists( arguments.input, "practiceAreaId" ) ) {
			var areaId = reader.readId( arguments.input.practiceAreaId, "practiceAreaId", variables.ERROR );
			if ( areaId > 0 && variables.areas.findInFirm( arguments.firmId, areaId ).isEmpty() ) {
				invalid( "practiceAreaId", "Choose a practice area of this firm." );
			}
			data[ "practiceAreaId" ] = areaId;
		}

		if ( structKeyExists( arguments.input, "matterTypeId" ) ) {
			var typeId = reader.readId( arguments.input.matterTypeId, "matterTypeId", variables.ERROR );
			if ( typeId > 0 && variables.matterTypes.findInFirm( arguments.firmId, typeId ).isEmpty() ) {
				invalid( "matterTypeId", "Choose a matter type of this firm." );
			}
			data[ "matterTypeId" ] = typeId;
		}

		if ( structKeyExists( arguments.input, "assignedStaffId" ) ) {
			var staffId = reader.readId( arguments.input.assignedStaffId, "assignedStaffId", variables.ERROR );
			if ( staffId > 0 && variables.staffRecords.findInFirm( arguments.firmId, staffId ).isEmpty() ) {
				invalid( "assignedStaffId", "Choose a staff member of this firm." );
			}
			data[ "assignedStaffId" ] = staffId;
		}

		return data;
	}

	/**
	 * The parties, checked. Each is a person (given and/or family name) or an
	 * organisation (a name), in a role, with optional email, phone, date of
	 * birth, ABN and a link to an existing contact of this firm.
	 */
	private array function cleanParties( required numeric firmId, required any given, required boolean mandatory ){
		if ( !isArray( arguments.given ) ) {
			invalid( "parties", "Must be a list of parties." );
		}

		if ( arguments.mandatory && arguments.given.isEmpty() ) {
			invalid( "parties", "Name at least one party." );
		}

		if ( arguments.given.len() > variables.MAX_PARTIES ) {
			invalid( "parties", "At most #variables.MAX_PARTIES# parties." );
		}

		var cleanedList = [];

		for ( var n = 1; n <= arguments.given.len(); n++ ) {
			var entry  = arguments.given[ n ];
			var prefix = "Party #n#: ";

			if ( !isStruct( entry ) ) {
				invalid( "parties", prefix & "must be an object." );
			}

			var party = {
				"role"             : partyChoice( entry, "role", variables.ROLE_LIST, "prospective_client", prefix ),
				"kind"             : partyChoice( entry, "kind", [ "individual", "organisation" ], "individual", prefix ),
				"givenNames"       : partyText( entry, "givenNames", 150, prefix ),
				"familyName"       : partyText( entry, "familyName", 150, prefix ),
				"organisationName" : partyText( entry, "organisationName", 300, prefix ),
				"email"            : partyText( entry, "email", 191, prefix ),
				"phone"            : partyText( entry, "phone", 50, prefix ),
				"abn"              : reReplace( partyText( entry, "abn", 20, prefix ), "\s", "", "all" ),
				"dateOfBirth"      : "",
				"contactId"        : 0
			};

			var birth = reader.valueOf( entry, "dateOfBirth" );

			if ( isSimpleValue( birth ) && len( trim( birth ) ) ) {
				if ( !reFind( "^\d{4}-\d{2}-\d{2}$", trim( birth ) ) ) {
					invalid( "parties", prefix & "date of birth must be yyyy-mm-dd." );
				}
				party[ "dateOfBirth" ] = reader.readDate( birth, "parties", variables.ERROR );
			}

			if ( party.kind == "organisation" ) {
				if ( !len( party.organisationName ) ) {
					invalid( "parties", prefix & "an organisation needs a name." );
				}
				party[ "givenNames" ] = "";
				party[ "familyName" ] = "";
			} else {
				if ( !len( party.givenNames ) && !len( party.familyName ) ) {
					invalid( "parties", prefix & "a person needs a given or family name." );
				}
				party[ "organisationName" ] = "";
				party[ "abn" ]              = "";
			}

			if ( len( party.email ) && !isValid( "email", party.email ) ) {
				invalid( "parties", prefix & "[#party.email#] is not a usable email address." );
			}

			if ( len( party.abn ) && !variables.contactService.isValidAbn( party.abn ) ) {
				invalid( "parties", prefix & "that is not a valid ABN." );
			}

			var linkTo = reader.readId( reader.valueOf( entry, "contactId", 0 ), "parties", variables.ERROR );

			if ( linkTo > 0 ) {
				var linked = variables.contactRecords.findInFirm( arguments.firmId, linkTo );

				if ( linked.isEmpty() ) {
					invalid( "parties", prefix & "the linked contact is not one of this firm's." );
				}

				if ( linked.kind != party.kind ) {
					invalid( "parties", prefix & "the linked contact is a different kind (#linked.kind#)." );
				}

				party[ "contactId" ] = linkTo;
			}

			cleanedList.append( party );
		}

		return cleanedList;
	}

	private string function partyText( required struct entry, required string field, required numeric max, required string prefix ){
		var given = reader.valueOf( arguments.entry, arguments.field );

		if ( !isSimpleValue( given ) || len( trim( given ) ) > arguments.max ) {
			invalid( "parties", arguments.prefix & "#arguments.field# must be text of #arguments.max# characters or fewer." );
		}

		return trim( given );
	}

	private string function partyChoice(
		required struct entry,
		required string field,
		required array allowed,
		required string fallback,
		required string prefix
	){
		var given = reader.valueOf( arguments.entry, arguments.field );

		if ( !isSimpleValue( given ) || !len( trim( given ) ) ) {
			return arguments.fallback;
		}

		if ( !arguments.allowed.find( lCase( trim( given ) ) ) ) {
			invalid( "parties", arguments.prefix & "#arguments.field# must be one of #arguments.allowed.toList( ', ' )#." );
		}

		return lCase( trim( given ) );
	}

	private struct function cleanConsultation( required numeric firmId, required struct input, required boolean isCreate ){
		var data = {};

		if ( arguments.isCreate || structKeyExists( arguments.input, "heldAt" ) ) {
			data[ "heldAt" ] = reader.readDateTime( reader.valueOf( arguments.input, "heldAt" ), "heldAt", variables.ERROR, true );
		}

		if ( structKeyExists( arguments.input, "durationMinutes" ) ) {
			var minutes = arguments.input.durationMinutes;

			if ( !isSimpleValue( minutes ) || ( len( trim( minutes ) ) && !reFind( "^[0-9]{1,4}$", trim( minutes ) ) ) ) {
				invalid( "durationMinutes", "Must be a whole number of minutes." );
			}

			data[ "durationMinutes" ] = trim( minutes );
		}

		if ( structKeyExists( arguments.input, "staffId" ) ) {
			var staffId = reader.readId( arguments.input.staffId, "staffId", variables.ERROR );
			if ( staffId > 0 && variables.staffRecords.findInFirm( arguments.firmId, staffId ).isEmpty() ) {
				invalid( "staffId", "Choose a staff member of this firm." );
			}
			data[ "staffId" ] = staffId;
		}

		if ( structKeyExists( arguments.input, "notes" ) ) {
			data[ "notes" ] = reader.readText( arguments.input.notes, "notes", 20000, variables.ERROR );
		}

		return data;
	}

	private function invalid( required string field, required string message ){
		throw( type = variables.ERROR, message = arguments.message, extendedInfo = arguments.field );
	}

}
