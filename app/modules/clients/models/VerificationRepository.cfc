/**
 * Verification of identity records and the documents seen for each. Both
 * are insert-only: a verification is evidence of what was done on a day,
 * so a mistake is answered by recording a new one, not by editing the old.
 *
 * Only the last four characters of a document number are ever stored.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	/** @return the new verification's id */
	numeric function insert( required numeric firmId, required struct data, required array documents ){
		var stamp  = now();
		var result = variables.query
			.from( "contact_verifications" )
			.insert( {
				"firm_id"          : arguments.firmId,
				"contact_id"       : arguments.data.contactId,
				"verified_on"      : { value : arguments.data.verifiedOn, cfsqltype : "cf_sql_date" },
				"method"           : arguments.data.method,
				"standard"         : nullable( arguments.data.standard ),
				"outcome"          : arguments.data.outcome,
				"provider"         : nullable( arguments.data.provider ),
				"verified_by_name" : arguments.data.verifiedBy,
				"recorded_by_user_id" : {
					value     : arguments.data.recordedBy,
					cfsqltype : "cf_sql_bigint",
					null      : arguments.data.recordedBy <= 0
				},
				"staff_id"         : {
					value     : arguments.data.staffId,
					cfsqltype : "cf_sql_bigint",
					null      : arguments.data.staffId <= 0
				},
				"review_on" : {
					value     : arguments.data.reviewOn,
					cfsqltype : "cf_sql_date",
					null      : !len( arguments.data.reviewOn )
				},
				"notes"      : nullable( arguments.data.notes ),
				"created_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" }
			} );
		var verificationId = generatedKey( result, "contact_verifications" );

		for ( var document in arguments.documents ) {
			variables.query
				.from( "contact_verification_documents" )
				.insert( {
					"firm_id"         : arguments.firmId,
					"verification_id" : verificationId,
					"document_type"   : document.documentType,
					"issuer"          : nullable( document.issuer ),
					"number_last4"    : nullable( document.numberLast4 ),
					"expires_on"      : {
						value     : document.expiresOn,
						cfsqltype : "cf_sql_date",
						null      : !len( document.expiresOn )
					},
					"created_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" }
				} );
		}

		return verificationId;
	}

	struct function findInFirm( required numeric firmId, required numeric id ){
		var found = load( arguments.firmId, "id", arguments.id );

		return found.isEmpty() ? {} : found[ 1 ];
	}

	/** A contact's verifications, newest first. */
	array function listForContact( required numeric firmId, required numeric contactId ){
		return load( arguments.firmId, "contact_id", arguments.contactId );
	}

	/**
	 * Checks whose review date is on or before a day and that still matter: no
	 * later successful check of the same contact, who is not archived or a
	 * former client.
	 *
	 * @throughDay yyyy-mm-dd
	 * @return [ { id, contactId, contactName, verifiedOn, reviewOn, checkedByUserId, recordedByUserId } ], soonest first.
	 *         A user id is 0 when there is none, or that staff member is inactive.
	 */
	array function reviewsDueBy( required numeric firmId, required string throughDay ){
		return queryExecute(
			"SELECT v.id, v.contact_id, v.verified_on, v.review_on, v.recorded_by_user_id,
			        c.display_name, s.user_id AS checked_by_user_id
			   FROM contact_verifications v
			   JOIN contacts c ON c.id = v.contact_id AND c.firm_id = v.firm_id
			   LEFT JOIN clients cl ON cl.contact_id = c.id AND cl.firm_id = c.firm_id
			   LEFT JOIN staff s ON s.id = v.staff_id AND s.firm_id = v.firm_id AND s.status = 'active'
			  WHERE v.firm_id = :firmId AND v.review_on <= :throughDay
			    AND c.status = 'active' AND ( cl.id IS NULL OR cl.status = 'active' )
			    AND NOT EXISTS ( SELECT 1 FROM contact_verifications later
			                      WHERE later.firm_id = v.firm_id AND later.contact_id = v.contact_id
			                        AND later.outcome = 'verified'
			                        AND ( later.verified_on > v.verified_on OR ( later.verified_on = v.verified_on AND later.id > v.id ) ) )
			  ORDER BY v.review_on, v.id",
			{
				firmId     : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				throughDay : { value : arguments.throughDay, cfsqltype : "cf_sql_date" }
			},
			{ returntype : "array" }
		).map( ( row ) => {
			return {
				"id"               : javacast( "long", row.id ),
				"contactId"        : javacast( "long", row.contact_id ),
				"contactName"      : row.display_name,
				"verifiedOn"       : dateFormat( row.verified_on, "yyyy-mm-dd" ),
				"reviewOn"         : dateFormat( row.review_on, "yyyy-mm-dd" ),
				"checkedByUserId"  : javacast( "long", val( row.checked_by_user_id ?: 0 ) ),
				"recordedByUserId" : javacast( "long", val( row.recorded_by_user_id ?: 0 ) )
			};
		} );
	}

	/* ----------------------------------------------------------- internals */

	private array function load( required numeric firmId, required string byColumn, required numeric byValue ){
		var records = [];
		var index   = {};

		for ( var row in variables.query
			.from( "contact_verifications" )
			.where( "firm_id", arguments.firmId )
			.where( arguments.byColumn, arguments.byValue )
			.orderBy( "verified_on", "desc" )
			.orderBy( "id", "desc" )
			.get() ) {
			records.append( {
				"id"         : javacast( "long", row.id ),
				"contactId"  : javacast( "long", row.contact_id ),
				"verifiedOn" : dateFormat( row.verified_on, "yyyy-mm-dd" ),
				"method"     : row.method,
				"standard"   : textOf( row, "standard" ),
				"outcome"    : row.outcome,
				"provider"   : textOf( row, "provider" ),
				"verifiedBy" : row.verified_by_name,
				"staffId"    : len( textOf( row, "staff_id" ) ) ? javacast( "long", row.staff_id ) : "",
				"reviewOn"   : len( textOf( row, "review_on" ) ) ? dateFormat( row.review_on, "yyyy-mm-dd" ) : "",
				"notes"      : textOf( row, "notes" ),
				"recordedAt" : dateTimeFormat( row.created_at, "iso" ),
				"documents"  : []
			} );
			index[ toString( row.id ) ] = records.len();
		}

		if ( records.isEmpty() ) {
			return records;
		}

		for ( var documentRow in variables.query
			.from( "contact_verification_documents" )
			.where( "firm_id", arguments.firmId )
			.whereIn( "verification_id", records.map( ( r ) => r.id ) )
			.orderBy( "id" )
			.get() ) {
			var position = index[ toString( documentRow.verification_id ) ];
			var target   = records[ position ];
			var list     = target.documents;

			list.append( {
				"documentType" : documentRow.document_type,
				"issuer"       : textOf( documentRow, "issuer" ),
				"numberLast4"  : textOf( documentRow, "number_last4" ),
				"expiresOn"    : len( textOf( documentRow, "expires_on" ) ) ? dateFormat( documentRow.expires_on, "yyyy-mm-dd" ) : ""
			} );
			target[ "documents" ] = list;
			records[ position ]   = target;
		}

		return records;
	}

	private struct function nullable( required string text ){
		return { value : arguments.text, cfsqltype : "cf_sql_varchar", null : !len( arguments.text ) };
	}

	private string function textOf( required struct row, required string column ){
		var raw = structKeyExists( arguments.row, arguments.column ) ? arguments.row[ arguments.column ] : "";

		if ( isNull( raw ) ) {
			return "";
		}

		return raw;
	}

}
