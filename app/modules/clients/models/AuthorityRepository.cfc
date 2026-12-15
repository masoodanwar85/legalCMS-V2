/**
 * Who may instruct the firm for an organisation (contact_authorities):
 * a person contact's authority over an organisation contact. Recorded or
 * removed, never edited.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	/**
	 * @return the new authority's id
	 * @throws Identity.AuthorityExists when the same person already has the same authority
	 */
	numeric function insert( required numeric firmId, required struct data ){
		try {
			var result = variables.query
				.from( "contact_authorities" )
				.insert( {
					"firm_id"                 : arguments.firmId,
					"organisation_contact_id" : arguments.data.organisationContactId,
					"person_contact_id"       : arguments.data.personContactId,
					"authority_type"          : arguments.data.authorityType,
					"evidence"                : {
						value     : arguments.data.evidence,
						cfsqltype : "cf_sql_varchar",
						null      : !len( arguments.data.evidence )
					},
					"valid_from" : dateParam( arguments.data.validFrom ),
					"valid_to"   : dateParam( arguments.data.validTo ),
					"created_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
				} );
		} catch ( database e ) {
			if ( isUniqueViolation( e ) ) {
				throw(
					type         = "Identity.AuthorityExists",
					message      = "That person already has this authority for the organisation.",
					extendedInfo = "authorityType"
				);
			}
			rethrow;
		}

		return generatedKey( result, "contact_authorities" );
	}

	struct function findInFirm( required numeric firmId, required numeric id ){
		var found = load( arguments.firmId, { "a.id" : arguments.id } );

		return found.isEmpty() ? {} : found[ 1 ];
	}

	/** Authorities where the contact is either the organisation or the person. */
	array function listForContact( required numeric firmId, required numeric contactId ){
		return load( arguments.firmId, {}, arguments.contactId );
	}

	function deleteInFirm( required numeric firmId, required numeric id ){
		variables.query
			.from( "contact_authorities" )
			.where( "firm_id", arguments.firmId )
			.where( "id", arguments.id )
			.delete();

		return this;
	}

	/* ----------------------------------------------------------- internals */

	private array function load( required numeric firmId, required struct exact, numeric eitherContactId = 0 ){
		var sql = "
			SELECT a.id, a.organisation_contact_id, a.person_contact_id, a.authority_type, a.evidence,
			       a.valid_from, a.valid_to, a.created_at,
			       o.display_name AS organisation_name, p.display_name AS person_name
			FROM contact_authorities a
			JOIN contacts o ON o.id = a.organisation_contact_id AND o.firm_id = a.firm_id
			JOIN contacts p ON p.id = a.person_contact_id AND p.firm_id = a.firm_id
			WHERE a.firm_id = :firmId";
		var params = { firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" } };

		if ( structKeyExists( arguments.exact, "a.id" ) ) {
			sql &= " AND a.id = :authorityId";
			params[ "authorityId" ] = { value : arguments.exact[ "a.id" ], cfsqltype : "cf_sql_bigint" };
		}

		if ( arguments.eitherContactId > 0 ) {
			sql &= " AND ( a.organisation_contact_id = :orgContactId OR a.person_contact_id = :personContactId )";
			params[ "orgContactId" ]    = { value : arguments.eitherContactId, cfsqltype : "cf_sql_bigint" };
			params[ "personContactId" ] = { value : arguments.eitherContactId, cfsqltype : "cf_sql_bigint" };
		}

		var records = [];

		for ( var row in queryExecute( sql & " ORDER BY o.display_name, p.display_name, a.id", params, { returntype : "array" } ) ) {
			records.append( {
				"id"                    : javacast( "long", row.id ),
				"organisationContactId" : javacast( "long", row.organisation_contact_id ),
				"organisationName"      : row.organisation_name,
				"personContactId"       : javacast( "long", row.person_contact_id ),
				"personName"            : row.person_name,
				"authorityType"         : row.authority_type,
				"evidence"              : textOf( row, "evidence" ),
				"validFrom"             : len( textOf( row, "valid_from" ) ) ? dateFormat( row.valid_from, "yyyy-mm-dd" ) : "",
				"validTo"               : len( textOf( row, "valid_to" ) ) ? dateFormat( row.valid_to, "yyyy-mm-dd" ) : "",
				"recordedAt"            : dateTimeFormat( row.created_at, "iso" )
			} );
		}

		return records;
	}

	private struct function dateParam( required string day ){
		return { value : arguments.day, cfsqltype : "cf_sql_date", null : !len( arguments.day ) };
	}

	private string function textOf( required struct row, required string column ){
		var raw = structKeyExists( arguments.row, arguments.column ) ? arguments.row[ arguments.column ] : "";

		if ( isNull( raw ) ) {
			return "";
		}

		return raw;
	}

}
