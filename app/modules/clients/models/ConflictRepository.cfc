/**
 * Conflict checks and what hangs off them: matches (a snapshot of what the
 * search found), decisions (insert-only history) and consents.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	/**
	 * @searched what was searched for, kept as JSON
	 * @return the new check's id
	 */
	numeric function insertCheck(
		required numeric firmId,
		required numeric enquiryId,
		required array searched,
		required array matches,
		required numeric userId,
		required string userName
	){
		var stamp  = now();
		var result = variables.query
			.from( "conflict_checks" )
			.insert( {
				"firm_id"        : arguments.firmId,
				"enquiry_id"     : arguments.enquiryId,
				"status"         : "awaiting_decision",
				"searched"       : serializeJSON( arguments.searched ),
				"match_count"    : { value : arguments.matches.len(), cfsqltype : "cf_sql_integer" },
				"run_by_user_id" : {
					value     : arguments.userId,
					cfsqltype : "cf_sql_bigint",
					null      : arguments.userId <= 0
				},
				"run_by_name" : arguments.userName,
				"run_at"      : { value : stamp, cfsqltype : "cf_sql_timestamp" },
				"created_at"  : { value : stamp, cfsqltype : "cf_sql_timestamp" },
				"updated_at"  : { value : stamp, cfsqltype : "cf_sql_timestamp" }
			} );
		var checkId = generatedKey( result, "conflict_checks" );

		for ( var match in arguments.matches ) {
			variables.query
				.from( "conflict_matches" )
				.insert( {
					"firm_id"           : arguments.firmId,
					"conflict_check_id" : checkId,
					"party_label"       : left( match.partyLabel, 300 ),
					"party_role"        : match.partyRole,
					"reason"            : match.reason,
					"matched_name"      : left( match.matchedName, 300 ),
					"detail"            : { value : left( match.detail, 500 ), cfsqltype : "cf_sql_varchar", null : !len( match.detail ) },
					"contact_id"        : {
						value     : val( match.contactId ),
						cfsqltype : "cf_sql_bigint",
						null      : val( match.contactId ) <= 0
					},
					"client_number" : { value : match.clientNumber, cfsqltype : "cf_sql_varchar", null : !len( match.clientNumber ) },
					"client_status" : { value : match.clientStatus, cfsqltype : "cf_sql_varchar", null : !len( match.clientStatus ) },
					"enquiry_id"    : {
						value     : val( match.enquiryId ),
						cfsqltype : "cf_sql_bigint",
						null      : val( match.enquiryId ) <= 0
					},
					"created_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" }
				} );
		}

		return checkId;
	}

	/** Mark every live check of the enquiry superseded: its parties changed. */
	function supersedeFor( required numeric firmId, required numeric enquiryId ){
		queryExecute(
			"
			UPDATE `conflict_checks`
			SET `status` = 'superseded', `version` = `version` + 1, `updated_at` = :stamp
			WHERE `firm_id` = :firmId AND `enquiry_id` = :enquiryId AND `status` <> 'superseded'
			",
			{
				stamp     : { value : now(), cfsqltype : "cf_sql_timestamp" },
				firmId    : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				enquiryId : { value : arguments.enquiryId, cfsqltype : "cf_sql_bigint" }
			}
		);

		return this;
	}

	function markDecided( required numeric firmId, required numeric checkId ){
		queryExecute(
			"
			UPDATE `conflict_checks`
			SET `status` = 'decided', `version` = `version` + 1, `updated_at` = :stamp
			WHERE `firm_id` = :firmId AND `id` = :id
			",
			{
				stamp  : { value : now(), cfsqltype : "cf_sql_timestamp" },
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				id     : { value : arguments.checkId, cfsqltype : "cf_sql_bigint" }
			}
		);

		return this;
	}

	function insertDecision(
		required numeric firmId,
		required numeric checkId,
		required string outcome,
		required string reasons,
		required numeric userId,
		required string userName
	){
		variables.query
			.from( "conflict_decisions" )
			.insert( {
				"firm_id"            : arguments.firmId,
				"conflict_check_id"  : arguments.checkId,
				"outcome"            : arguments.outcome,
				"reasons"            : arguments.reasons,
				"decided_by_user_id" : {
					value     : arguments.userId,
					cfsqltype : "cf_sql_bigint",
					null      : arguments.userId <= 0
				},
				"decided_by_name" : arguments.userName,
				"decided_at"      : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return this;
	}

	function insertConsent( required numeric firmId, required numeric checkId, required struct data ){
		variables.query
			.from( "conflict_consents" )
			.insert( {
				"firm_id"           : arguments.firmId,
				"conflict_check_id" : arguments.checkId,
				"given_by"          : arguments.data.givenBy,
				"given_on"          : { value : arguments.data.givenOn, cfsqltype : "cf_sql_date" },
				"method"            : arguments.data.method,
				"reference"         : { value : arguments.data.reference, cfsqltype : "cf_sql_varchar", null : !len( arguments.data.reference ) },
				"notes"             : { value : arguments.data.notes, cfsqltype : "cf_sql_varchar", null : !len( arguments.data.notes ) },
				"recorded_by_name"  : arguments.data.recordedBy,
				"created_at"        : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return this;
	}

	/**
	 * One check with its matches, decisions (newest first) and consents, or
	 * an empty struct when the firm has no such check.
	 */
	struct function findInFirm( required numeric firmId, required numeric id ){
		var checks = loadChecks( arguments.firmId, "id", arguments.id );

		return checks.isEmpty() ? {} : checks[ 1 ];
	}

	/** Every check of an enquiry, newest first, each in full. */
	array function listForEnquiry( required numeric firmId, required numeric enquiryId ){
		return loadChecks( arguments.firmId, "enquiry_id", arguments.enquiryId );
	}

	/* ----------------------------------------------------------- internals */

	private array function loadChecks( required numeric firmId, required string byColumn, required numeric byValue ){
		var checks = [];

		for ( var row in variables.query
			.from( "conflict_checks" )
			.select( [ "id", "enquiry_id", "status", "searched", "match_count", "run_by_name", "run_at", "version" ] )
			.where( "firm_id", arguments.firmId )
			.where( arguments.byColumn, arguments.byValue )
			.orderBy( "id", "desc" )
			.get() ) {
			checks.append( {
				"id"         : javacast( "long", row.id ),
				"enquiryId"  : javacast( "long", row.enquiry_id ),
				"status"     : row.status,
				"searched"   : isJSON( row.searched ) ? deserializeJSON( row.searched ) : [],
				"matchCount" : javacast( "int", row.match_count ),
				"runBy"      : textOf( row, "run_by_name" ),
				"runAt"      : dateTimeFormat( row.run_at, "iso" ),
				"version"    : javacast( "int", row.version ),
				"matches"    : [],
				"decisions"  : [],
				"consents"   : []
			} );
		}

		if ( checks.isEmpty() ) {
			return checks;
		}

		var ids   = checks.map( ( c ) => c.id );
		var index = {};

		for ( var i = 1; i <= checks.len(); i++ ) {
			index[ toString( checks[ i ].id ) ] = i;
		}

		for ( var matchRow in variables.query
			.from( "conflict_matches" )
			.where( "firm_id", arguments.firmId )
			.whereIn( "conflict_check_id", ids )
			.orderBy( "id" )
			.get() ) {
			var matchTarget = checks[ index[ toString( matchRow.conflict_check_id ) ] ];
			var matchList   = matchTarget.matches;

			matchList.append( {
				"id"           : javacast( "long", matchRow.id ),
				"partyLabel"   : matchRow.party_label,
				"partyRole"    : matchRow.party_role,
				"reason"       : matchRow.reason,
				"matchedName"  : matchRow.matched_name,
				"detail"       : textOf( matchRow, "detail" ),
				"contactId"    : len( textOf( matchRow, "contact_id" ) ) ? javacast( "long", matchRow.contact_id ) : "",
				"clientNumber" : textOf( matchRow, "client_number" ),
				"clientStatus" : textOf( matchRow, "client_status" ),
				"enquiryId"    : len( textOf( matchRow, "enquiry_id" ) ) ? javacast( "long", matchRow.enquiry_id ) : ""
			} );
			matchTarget[ "matches" ] = matchList;
			checks[ index[ toString( matchRow.conflict_check_id ) ] ] = matchTarget;
		}

		for ( var decisionRow in variables.query
			.from( "conflict_decisions" )
			.where( "firm_id", arguments.firmId )
			.whereIn( "conflict_check_id", ids )
			.orderBy( "id", "desc" )
			.get() ) {
			var decisionTarget = checks[ index[ toString( decisionRow.conflict_check_id ) ] ];
			var decisionList   = decisionTarget.decisions;

			decisionList.append( {
				"id"        : javacast( "long", decisionRow.id ),
				"outcome"   : decisionRow.outcome,
				"reasons"   : decisionRow.reasons,
				"decidedBy" : decisionRow.decided_by_name,
				"decidedAt" : dateTimeFormat( decisionRow.decided_at, "iso" )
			} );
			decisionTarget[ "decisions" ] = decisionList;
			checks[ index[ toString( decisionRow.conflict_check_id ) ] ] = decisionTarget;
		}

		for ( var consentRow in variables.query
			.from( "conflict_consents" )
			.where( "firm_id", arguments.firmId )
			.whereIn( "conflict_check_id", ids )
			.orderBy( "id" )
			.get() ) {
			var consentTarget = checks[ index[ toString( consentRow.conflict_check_id ) ] ];
			var consentList   = consentTarget.consents;

			consentList.append( {
				"id"         : javacast( "long", consentRow.id ),
				"givenBy"    : consentRow.given_by,
				"givenOn"    : dateFormat( consentRow.given_on, "yyyy-mm-dd" ),
				"method"     : consentRow.method,
				"reference"  : textOf( consentRow, "reference" ),
				"notes"      : textOf( consentRow, "notes" ),
				"recordedBy" : consentRow.recorded_by_name
			} );
			consentTarget[ "consents" ] = consentList;
			checks[ index[ toString( consentRow.conflict_check_id ) ] ] = consentTarget;
		}

		return checks;
	}

	private string function textOf( required struct row, required string column ){
		var raw = structKeyExists( arguments.row, arguments.column ) ? arguments.row[ arguments.column ] : "";

		if ( isNull( raw ) ) {
			return "";
		}

		return raw;
	}

}
