/**
 * Conflict checks (plan B02): before the firm acts, search its own records
 * for every party to an enquiry, and have a lawyer decide what was found.
 *
 * A check is a snapshot: the searches run once, and what they found is
 * stored with it, so the decision can always be read against the matches
 * the lawyer actually saw. Changing the enquiry's parties supersedes its
 * checks (IntakeService), and a new one must be run.
 *
 * Clearance (what lets an enquiry be accepted) needs a decision on the
 * current check, always: a check that found nothing still needs a lawyer to
 * say so, because the search is only as good as the firm's records. Where
 * the decision is "act with consent", the consent must be recorded too.
 *
 * Nothing here decides whether a conflict exists or what the professional
 * conduct rules require; that is the lawyer's call, and the record says who
 * made it and why.
 */
component singleton {

	property name="checks"    inject="ConflictRepository@clients";
	property name="searches"  inject="ConflictSearchRepository@clients";
	property name="enquiries" inject="EnquiryRepository@clients";
	property name="parties"   inject="EnquiryPartyRepository@clients";
	property name="reader"    inject="ValueReader@clients";

	variables.OUTCOME_LIST = [ "no_conflict", "act_with_consent", "cannot_act" ];
	variables.CONSENT_METHODS = [ "written", "email", "signed_form", "other" ];
	variables.MIN_PHONE_DIGITS = 6;

	/* ---------------------------------------------------------------- reads */

	array function listForEnquiry( required numeric firmId, required numeric enquiryId ){
		return variables.checks.listForEnquiry( arguments.firmId, arguments.enquiryId );
	}

	struct function get( required numeric firmId, required numeric id ){
		return variables.checks.findInFirm( arguments.firmId, arguments.id );
	}

	/**
	 * Whether the enquiry may be accepted, and if not, why not:
	 * `{ cleared, reason, checkId, outcome }`.
	 */
	struct function clearanceFor( required numeric firmId, required numeric enquiryId ){
		var current = currentCheck( variables.checks.listForEnquiry( arguments.firmId, arguments.enquiryId ) );
		var result  = { "cleared" : false, "reason" : "", "checkId" : "", "outcome" : "" };

		if ( current.isEmpty() ) {
			result.reason = "Run a conflict check on the current parties first.";
			return result;
		}

		result.checkId = current.id;

		if ( current.decisions.isEmpty() ) {
			result.reason = "A lawyer has not yet decided the conflict check.";
			return result;
		}

		result.outcome = current.decisions[ 1 ].outcome;

		if ( result.outcome == "cannot_act" ) {
			result.reason = "The conflict check decided the firm cannot act.";
		} else if ( result.outcome == "act_with_consent" && current.consents.isEmpty() ) {
			result.reason = "The firm may act only with consent, and none has been recorded.";
		} else {
			result.cleared = true;
		}

		return result;
	}

	/**
	 * Whether the current check found this contact as a likeness of the
	 * party itself. A contact that is only related to a match is somebody
	 * else.
	 *
	 * @checkList the enquiry's checks, from listForEnquiry
	 */
	boolean function foundFor( required array checkList, required struct party, required numeric contactId ){
		var current = currentCheck( arguments.checkList );

		if ( current.isEmpty() ) {
			return false;
		}

		for ( var match in current.matches ) {
			if (
				match.contactId == arguments.contactId
				&& match.reason != "related"
				&& match.partyRole == arguments.party.role
				&& match.partyLabel == arguments.party.label
			) {
				return true;
			}
		}

		return false;
	}

	/* --------------------------------------------------------------- writes */

	/** Called when the parties change: the old checks no longer describe them. */
	function supersedeFor( required numeric firmId, required numeric enquiryId ){
		variables.checks.supersedeFor( arguments.firmId, arguments.enquiryId );

		return this;
	}

	/**
	 * Search for every party of an open enquiry, and record what was found
	 * as a new check awaiting a decision. Earlier checks are superseded.
	 *
	 * @user `{ id, name }` of whoever ran it
	 * @throws Conflicts.NotFound, Conflicts.InvalidState
	 */
	struct function run( required numeric firmId, required numeric enquiryId, required struct user ){
		var checkId = 0;

		transaction {
			// Locked so two runs at once leave one live check, not two.
			requireOpen( variables.enquiries.lockStatus( arguments.firmId, arguments.enquiryId ) );

			var partyList = reader.valueOf(
				variables.parties.listFor( arguments.firmId, [ arguments.enquiryId ] ),
				toString( arguments.enquiryId ),
				[]
			);

			if ( partyList.isEmpty() ) {
				transaction action="rollback";
				throw( type = "Conflicts.InvalidState", message = "The enquiry has no parties to check.", extendedInfo = "parties" );
			}

			var searched = [];
			var matches  = [];

			for ( var party in partyList ) {
				searched.append( describeSearch( party ) );
				matches.append( matchesFor( arguments.firmId, arguments.enquiryId, party ), true );
			}

			variables.checks.supersedeFor( arguments.firmId, arguments.enquiryId );
			checkId = variables.checks.insertCheck(
				arguments.firmId,
				arguments.enquiryId,
				searched,
				withStanding( arguments.firmId, matches ),
				val( reader.valueOf( arguments.user, "id", 0 ) ),
				reader.valueOf( arguments.user, "name", "" )
			);
		}

		return get( arguments.firmId, checkId );
	}

	/**
	 * A lawyer's decision on a check. Decisions are kept, not replaced: a
	 * later one is added on top, and the newest is the one that counts.
	 *
	 * @input outcome (no_conflict | act_with_consent | cannot_act), reasons
	 * @throws Conflicts.NotFound, Conflicts.InvalidDecision, Conflicts.InvalidState
	 */
	struct function decide(
		required numeric firmId,
		required numeric checkId,
		required struct input,
		required struct user
	){
		var check   = requireCheck( arguments.firmId, arguments.checkId );
		var outcome = reader.readChoice(
			reader.valueOf( arguments.input, "outcome" ),
			variables.OUTCOME_LIST,
			"outcome",
			"Conflicts.InvalidDecision"
		);

		// Reasons are what make the decision reviewable. Only a clear check
		// that found nothing may go without.
		var reasons = reader.readText(
			reader.valueOf( arguments.input, "reasons" ),
			"reasons",
			5000,
			"Conflicts.InvalidDecision",
			outcome != "no_conflict" || check.matchCount > 0
		);

		if ( !len( reasons ) ) {
			reasons = "No matches found.";
		}

		transaction {
			requireOpen( variables.enquiries.lockStatus( arguments.firmId, check.enquiryId ) );
			requireLive( arguments.firmId, check.id );

			variables.checks.insertDecision(
				arguments.firmId,
				check.id,
				outcome,
				reasons,
				val( reader.valueOf( arguments.user, "id", 0 ) ),
				reader.valueOf( arguments.user, "name", "" )
			);
			variables.checks.markDecided( arguments.firmId, check.id );
		}

		return get( arguments.firmId, check.id );
	}

	/**
	 * Record a consent, where the current decision is "act with consent".
	 *
	 * @input givenBy, givenOn (yyyy-mm-dd), consentMethod, and optionally reference, notes
	 * @throws Conflicts.NotFound, Conflicts.InvalidConsent, Conflicts.InvalidState
	 */
	struct function consent(
		required numeric firmId,
		required numeric checkId,
		required struct input,
		required struct user
	){
		var check = requireCheck( arguments.firmId, arguments.checkId );
		var error = "Conflicts.InvalidConsent";
		var data  = {
			"givenBy"    : reader.readText( reader.valueOf( arguments.input, "givenBy" ), "givenBy", 300, error, true ),
			"givenOn"    : reader.readDate( reader.valueOf( arguments.input, "givenOn" ), "givenOn", error, true ),
			"method"     : reader.readChoice( reader.valueOf( arguments.input, "consentMethod" ), variables.CONSENT_METHODS, "consentMethod", error ),
			"reference"  : reader.readText( reader.valueOf( arguments.input, "reference" ), "reference", 255, error ),
			"notes"      : reader.readText( reader.valueOf( arguments.input, "notes" ), "notes", 5000, error ),
			"recordedBy" : left( reader.valueOf( arguments.user, "name", "" ), 150 )
		};

		if ( compare( data.givenOn, dateFormat( now(), "yyyy-mm-dd" ) ) > 0 ) {
			throw( type = error, message = "Consent cannot be given in the future.", extendedInfo = "givenOn" );
		}

		transaction {
			requireOpen( variables.enquiries.lockStatus( arguments.firmId, check.enquiryId ) );
			requireLive( arguments.firmId, check.id );

			var latest = get( arguments.firmId, check.id );

			if ( latest.decisions.isEmpty() || latest.decisions[ 1 ].outcome != "act_with_consent" ) {
				transaction action="rollback";
				throw(
					type         = "Conflicts.InvalidState",
					message      = "Consent is recorded only where the decision is to act with consent.",
					extendedInfo = "outcome"
				);
			}

			variables.checks.insertConsent( arguments.firmId, check.id, data );
		}

		return get( arguments.firmId, check.id );
	}

	/* ----------------------------------------------------------- internals */

	/** The newest check that has not been superseded, or {}. */
	private struct function currentCheck( required array checkList ){
		for ( var check in arguments.checkList ) {
			if ( check.status != "superseded" ) {
				return check;
			}
		}

		return {};
	}

	private struct function requireCheck( required numeric firmId, required numeric checkId ){
		var check = get( arguments.firmId, arguments.checkId );

		if ( check.isEmpty() ) {
			throw( type = "Conflicts.NotFound", message = "No such conflict check." );
		}

		return check;
	}

	/**
	 * Re-read under the enquiry lock: the parties may have changed since.
	 * Called inside a transaction; the throw rolls it back.
	 */
	private function requireLive( required numeric firmId, required numeric checkId ){
		if ( get( arguments.firmId, arguments.checkId ).status == "superseded" ) {
			throw(
				type         = "Conflicts.InvalidState",
				message      = "The parties changed after this check was run. Run a new check.",
				extendedInfo = "status"
			);
		}
	}

	private function requireOpen( required string status ){
		if ( !len( arguments.status ) ) {
			throw( type = "Conflicts.NotFound", message = "No such enquiry." );
		}

		if ( arguments.status != "open" ) {
			throw(
				type         = "Conflicts.InvalidState",
				message      = "This enquiry is #arguments.status#. Conflict checks are run and decided while it is open.",
				extendedInfo = "status"
			);
		}
	}

	/** What was searched for one party, kept with the check. */
	private struct function describeSearch( required struct party ){
		return {
			"party"   : arguments.party.label,
			"role"    : arguments.party.role,
			"kind"    : arguments.party.kind,
			"email"   : arguments.party.email,
			"phone"   : arguments.party.phone,
			"abn"     : arguments.party.abn
		};
	}

	/**
	 * Everything that looks like this party, strongest likeness first; each
	 * record appears once, under the first reason that found it.
	 */
	private array function matchesFor( required numeric firmId, required numeric enquiryId, required struct party ){
		var found = { "list" : [], "seen" : {} };
		var label = arguments.party.label;

		if ( arguments.party.kind == "organisation" ) {
			collect( found, variables.searches.byName( arguments.firmId, label ), "name" );
			collect( found, variables.searches.byOrganisationName( arguments.firmId, label ), "name" );

			if ( len( arguments.party.abn ) ) {
				collect( found, variables.searches.byAbn( arguments.firmId, arguments.party.abn ), "abn" );
			}
		} else {
			if ( len( label ) ) {
				collect( found, variables.searches.byName( arguments.firmId, label ), "name" );
				collect( found, variables.searches.byOtherName( arguments.firmId, label, "previous" ), "former_name" );
				collect( found, variables.searches.byOtherName( arguments.firmId, label, "alias" ), "alias" );
			}

			if ( len( arguments.party.familyName ) ) {
				collect(
					found,
					variables.searches.bySimilarName( arguments.firmId, arguments.party.familyName, arguments.party.givenNames ),
					"similar_name"
				);
			}
		}

		if ( len( arguments.party.email ) ) {
			collect( found, variables.searches.byEmail( arguments.firmId, arguments.party.email ), "email" );
		}

		for ( var digits in phoneForms( arguments.party.phone ) ) {
			collect( found, variables.searches.byPhoneDigits( arguments.firmId, digits ), "phone" );
		}

		var contactIds = [];

		for ( var contactHit in found.list ) {
			if ( contactHit.contactId > 0 ) {
				contactIds.append( contactHit.contactId );
			}
		}

		collect( found, variables.searches.relatedTo( arguments.firmId, contactIds ), "related" );
		collect(
			found,
			variables.searches.inOtherEnquiries( arguments.firmId, arguments.enquiryId, label, arguments.party.email ),
			"enquiry_party"
		);

		var matches = [];

		for ( var hit in found.list ) {
			matches.append( {
				"partyLabel"   : label,
				"partyRole"    : arguments.party.role,
				"reason"       : hit.reason,
				"matchedName"  : hit.matchedName,
				"detail"       : hit.detail,
				"contactId"    : hit.contactId,
				"enquiryId"    : hit.enquiryId,
				"clientNumber" : "",
				"clientStatus" : ""
			} );
		}

		return matches;
	}

	/** Add rows to `found` (a struct, so the caller sees the change). */
	private function collect( required struct found, required array rows, required string reason ){
		var list = arguments.found.list;
		var seen = arguments.found.seen;

		for ( var row in arguments.rows ) {
			var contactId = val( reader.valueOf( row, "contactId", 0 ) );
			var enquiryId = val( reader.valueOf( row, "enquiryId", 0 ) );
			var key       = contactId > 0 ? "c#contactId#" : "e#enquiryId#";

			if ( structKeyExists( seen, key ) ) {
				continue;
			}

			seen[ key ] = true;
			list.append( {
				"contactId"   : contactId,
				"enquiryId"   : enquiryId,
				"matchedName" : row.matchedName,
				"detail"      : row.detail,
				"reason"      : arguments.reason
			} );
		}

		arguments.found[ "list" ] = list;
		arguments.found[ "seen" ] = seen;
	}

	/**
	 * The digits to search for: as typed, and the same Australian number in
	 * its other common form (02 9999 9999 and +61 2 9999 9999).
	 */
	private array function phoneForms( required string phone ){
		var digits = reReplace( arguments.phone, "[^0-9]", "", "all" );
		var forms  = [];

		if ( len( digits ) < variables.MIN_PHONE_DIGITS ) {
			return forms;
		}

		forms.append( digits );

		if ( len( digits ) == 10 && left( digits, 1 ) == "0" ) {
			forms.append( "61" & mid( digits, 2, 9 ) );
		} else if ( len( digits ) == 11 && left( digits, 2 ) == "61" ) {
			forms.append( "0" & mid( digits, 3, 9 ) );
		}

		return forms;
	}

	/** Each matched contact's client number and status, as they are now. */
	private array function withStanding( required numeric firmId, required array matches ){
		var contactIds = [];

		for ( var candidate in arguments.matches ) {
			if ( candidate.contactId > 0 && !contactIds.find( candidate.contactId ) ) {
				contactIds.append( candidate.contactId );
			}
		}

		var standing = variables.searches.clientStanding( arguments.firmId, contactIds );
		var result   = [];

		for ( var match in arguments.matches ) {
			var key = toString( match.contactId );

			if ( structKeyExists( standing, key ) ) {
				match[ "clientNumber" ] = standing[ key ].clientNumber;
				match[ "clientStatus" ] = standing[ key ].status;
			}

			result.append( match );
		}

		return result;
	}

}
