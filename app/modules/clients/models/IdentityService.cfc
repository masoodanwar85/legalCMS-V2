/**
 * Verification of identity (VOI) and authority to instruct, for contacts.
 *
 * This records what the firm did: when, how, against what standard (in the
 * firm's own words), with what documents and what outcome. It does not say
 * what a firm must do. Which standard applies, and when, depends on the
 * matter (for example the ARNECC VOI Standard for conveyancing, or a firm's
 * AML/CTF program) and is for the firm to decide; see
 * docs/architecture/clients.md.
 *
 * Document numbers are never stored in full: only the last four
 * characters, enough to tell two documents apart. A full number sent by
 * mistake is refused rather than cut down, so nobody believes it was kept.
 */
component singleton {

	property name="verifications"  inject="VerificationRepository@clients";
	property name="authorities"    inject="AuthorityRepository@clients";
	property name="contactRecords" inject="ContactRepository@clients";
	property name="staffRecords"   inject="StaffRepository@core";
	property name="reader"         inject="ValueReader@clients";

	variables.VOI_ERROR       = "Identity.InvalidVerification";
	variables.AUTHORITY_ERROR = "Identity.InvalidAuthority";
	variables.METHOD_LIST     = [ "in_person", "video", "digital_id", "identity_agent", "other" ];
	variables.OUTCOME_LIST    = [ "verified", "not_verified", "referred" ];
	variables.DOCUMENT_TYPES  = [
		"passport",
		"drivers_licence",
		"birth_certificate",
		"citizenship_certificate",
		"medicare_card",
		"proof_of_age_card",
		"immicard",
		"company_search",
		"trust_deed",
		"other"
	];
	variables.AUTHORITY_TYPES = [ "director", "secretary", "authorised_officer", "attorney", "trustee", "partner", "other" ];
	variables.MAX_DOCUMENTS   = 10;

	/* -------------------------------------------------------- verifications */

	array function listVerifications( required numeric firmId, required numeric contactId ){
		return variables.verifications.listForContact( arguments.firmId, arguments.contactId );
	}

	struct function getVerification( required numeric firmId, required numeric id ){
		return variables.verifications.findInFirm( arguments.firmId, arguments.id );
	}

	/**
	 * @input contactId, verifiedOn, verificationMethod, outcome, and optionally standard,
	 *        provider, staffId, reviewOn, notes, documents
	 *        [ { documentType, issuer?, numberLast4?, expiresOn? } ]
	 * @user  `{ id, name }`: who recorded it
	 */
	struct function createVerification( required numeric firmId, required struct input, required struct user ){
		var error     = variables.VOI_ERROR;
		var contactId = reader.readId( reader.valueOf( arguments.input, "contactId" ), "contactId", error );

		if ( contactId == 0 || variables.contactRecords.findInFirm( arguments.firmId, contactId ).isEmpty() ) {
			fail( error, "contactId", "Choose a contact of this firm." );
		}

		var data = {
			"contactId"  : contactId,
			"verifiedOn" : reader.readDate( reader.valueOf( arguments.input, "verifiedOn" ), "verifiedOn", error, true ),
			"method"     : reader.readChoice( reader.valueOf( arguments.input, "verificationMethod" ), variables.METHOD_LIST, "verificationMethod", error ),
			"outcome"    : reader.readChoice( reader.valueOf( arguments.input, "outcome" ), variables.OUTCOME_LIST, "outcome", error ),
			"standard"   : reader.readText( reader.valueOf( arguments.input, "standard" ), "standard", 150, error ),
			"provider"   : reader.readText( reader.valueOf( arguments.input, "provider" ), "provider", 150, error ),
			"reviewOn"   : reader.readDate( reader.valueOf( arguments.input, "reviewOn" ), "reviewOn", error ),
			"notes"      : reader.readText( reader.valueOf( arguments.input, "notes" ), "notes", 5000, error ),
			"verifiedBy" : left( reader.valueOf( arguments.user, "name", "" ), 150 ),
			"recordedBy" : val( reader.valueOf( arguments.user, "id", 0 ) ),
			"staffId"    : reader.readId( reader.valueOf( arguments.input, "staffId", 0 ), "staffId", error )
		};

		if ( compare( data.verifiedOn, dateFormat( now(), "yyyy-mm-dd" ) ) > 0 ) {
			fail( error, "verifiedOn", "A verification cannot be dated in the future." );
		}

		if ( len( data.reviewOn ) && compare( data.reviewOn, data.verifiedOn ) < 0 ) {
			fail( error, "reviewOn", "The review date cannot be before the verification." );
		}

		if ( data.staffId > 0 && variables.staffRecords.findInFirm( arguments.firmId, data.staffId ).isEmpty() ) {
			fail( error, "staffId", "Choose a staff member of this firm." );
		}

		var documents = cleanDocuments( reader.valueOf( arguments.input, "documents", [] ) );
		var newId     = 0;

		transaction {
			newId = variables.verifications.insert( arguments.firmId, data, documents );
		}

		return getVerification( arguments.firmId, newId );
	}

	/* ---------------------------------------------------------- authorities */

	array function listAuthorities( required numeric firmId, required numeric contactId ){
		return variables.authorities.listForContact( arguments.firmId, arguments.contactId );
	}

	struct function getAuthority( required numeric firmId, required numeric id ){
		return variables.authorities.findInFirm( arguments.firmId, arguments.id );
	}

	/**
	 * @input organisationContactId, personContactId, authorityType, and
	 *        optionally evidence, validFrom, validTo
	 * @throws Identity.InvalidAuthority, Identity.AuthorityExists
	 */
	struct function createAuthority( required numeric firmId, required struct input ){
		var error = variables.AUTHORITY_ERROR;
		var data  = {
			"organisationContactId" : contactOfKind( arguments.firmId, arguments.input, "organisationContactId", "organisation" ),
			"personContactId"       : contactOfKind( arguments.firmId, arguments.input, "personContactId", "individual" ),
			"authorityType"         : reader.readChoice(
				reader.valueOf( arguments.input, "authorityType" ),
				variables.AUTHORITY_TYPES,
				"authorityType",
				error
			),
			"evidence"  : reader.readText( reader.valueOf( arguments.input, "evidence" ), "evidence", 500, error ),
			"validFrom" : reader.readDate( reader.valueOf( arguments.input, "validFrom" ), "validFrom", error ),
			"validTo"   : reader.readDate( reader.valueOf( arguments.input, "validTo" ), "validTo", error )
		};

		if ( len( data.validFrom ) && len( data.validTo ) && compare( data.validTo, data.validFrom ) < 0 ) {
			fail( error, "validTo", "Must be on or after the start date." );
		}

		return getAuthority( arguments.firmId, variables.authorities.insert( arguments.firmId, data ) );
	}

	function deleteAuthority( required numeric firmId, required numeric id ){
		if ( getAuthority( arguments.firmId, arguments.id ).isEmpty() ) {
			throw( type = "Identity.NotFound", message = "No such authority." );
		}

		variables.authorities.deleteInFirm( arguments.firmId, arguments.id );

		return this;
	}

	/* ----------------------------------------------------------- internals */

	private array function cleanDocuments( required any given ){
		var error = variables.VOI_ERROR;

		if ( !isArray( arguments.given ) ) {
			fail( error, "documents", "Must be a list of documents." );
		}

		if ( arguments.given.len() > variables.MAX_DOCUMENTS ) {
			fail( error, "documents", "At most #variables.MAX_DOCUMENTS# documents." );
		}

		var cleanedList = [];

		for ( var n = 1; n <= arguments.given.len(); n++ ) {
			var entry  = arguments.given[ n ];
			var prefix = "Document #n#: ";

			if ( !isStruct( entry ) ) {
				fail( error, "documents", prefix & "must be an object." );
			}

			var typeGiven = reader.valueOf( entry, "documentType" );

			if ( !isSimpleValue( typeGiven ) || !variables.DOCUMENT_TYPES.find( lCase( trim( typeGiven ) ) ) ) {
				fail( error, "documents", prefix & "choose one of #variables.DOCUMENT_TYPES.toList( ', ' )#." );
			}

			var lastFour = reader.valueOf( entry, "numberLast4" );

			if ( !isSimpleValue( lastFour ) || len( trim( lastFour ) ) > 4 ) {
				fail( error, "documents", prefix & "record only the last four characters of the document number." );
			}

			var issuer = reader.valueOf( entry, "issuer" );

			if ( !isSimpleValue( issuer ) || len( trim( issuer ) ) > 100 ) {
				fail( error, "documents", prefix & "the issuer must be text of 100 characters or fewer." );
			}

			cleanedList.append( {
				"documentType" : lCase( trim( typeGiven ) ),
				"issuer"       : trim( issuer ),
				"numberLast4"  : trim( lastFour ),
				"expiresOn"    : reader.readDate( reader.valueOf( entry, "expiresOn" ), "documents", error )
			} );
		}

		return cleanedList;
	}

	private numeric function contactOfKind(
		required numeric firmId,
		required struct input,
		required string field,
		required string kind
	){
		var error     = variables.AUTHORITY_ERROR;
		var contactId = reader.readId( reader.valueOf( arguments.input, arguments.field ), arguments.field, error );
		var found     = contactId > 0 ? variables.contactRecords.findInFirm( arguments.firmId, contactId ) : {};

		if ( found.isEmpty() ) {
			fail( error, arguments.field, "Choose a contact of this firm." );
		}

		if ( found.kind != arguments.kind ) {
			fail(
				error,
				arguments.field,
				arguments.kind == "organisation" ? "Must be an organisation." : "Must be a person."
			);
		}

		return contactId;
	}

	private function fail( required string type, required string field, required string message ){
		throw( type = arguments.type, message = arguments.message, extendedInfo = arguments.field );
	}

}
