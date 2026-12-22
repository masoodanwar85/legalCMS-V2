/** Emails, calls and file notes on matters. See CommunicationService. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "communications";
	variables.ORDER_BY = [ "occurred_at" ];
	variables.FIELDS   = [
		{ column : "matter_id",                key : "matterId",                type : "id" },
		{ column : "kind",                     key : "kind",                    type : "string" },
		{ column : "source",                   key : "source",                  type : "string" },
		{ column : "direction",                key : "direction",               type : "string" },
		{ column : "occurred_at",              key : "occurredAt",              type : "datetime" },
		{ column : "subject",                  key : "subject",                 type : "string" },
		{ column : "body",                     key : "body",                    type : "string" },
		{ column : "duration_minutes",         key : "durationMinutes",         type : "int" },
		{ column : "message_id",               key : "messageId",               type : "string" },
		{ column : "message_key",              key : "messageKey",              type : "string" },
		{ column : "corrects_communication_id", key : "correctsCommunicationId", type : "id" },
		{ column : "recorded_by_user_id",      key : "recordedByUserId",        type : "id" },
		{ column : "recorded_by_name",         key : "recordedByName",          type : "string" },
		{ column : "withdrawn_at",             key : "withdrawnAt",             type : "datetime" },
		{ column : "withdrawn_by_user_id",     key : "withdrawnByUserId",       type : "id" },
		{ column : "withdrawn_by_name",        key : "withdrawnByName",         type : "string" },
		{ column : "withdrawn_reason",         key : "withdrawnReason",         type : "string" }
	];

	/**
	 * One page of a matter's entries, newest first, without the full text.
	 *
	 * @filters { kind, words, readsWithdrawn }: a search never matches a
	 *          withdrawn entry for someone who may not read it, or searching
	 *          would tell them what it said
	 */
	array function page( required numeric firmId, required numeric matterId, required struct filters, required numeric limit, required numeric offset ){
		var search = searchFor( arguments.firmId, arguments.matterId, arguments.filters );
		var found  = [];

		search.params[ "rows" ] = { value : arguments.limit, cfsqltype : "cf_sql_integer" };
		search.params[ "skip" ] = { value : arguments.offset, cfsqltype : "cf_sql_integer" };

		for ( var row in queryExecute(
			"SELECT c.id FROM communications c WHERE #search.where# ORDER BY c.occurred_at DESC, c.id DESC LIMIT :rows OFFSET :skip",
			search.params,
			{ returntype : "array" }
		) ) {
			found.append( findInFirm( arguments.firmId, row.id ) );
		}

		return found;
	}

	numeric function countFor( required numeric firmId, required numeric matterId, required struct filters ){
		var search = searchFor( arguments.firmId, arguments.matterId, arguments.filters );

		return val( queryExecute( "SELECT COUNT(*) AS total FROM communications c WHERE #search.where#", search.params ).total );
	}

	/** The entry that corrects this one and still stands, or 0. */
	numeric function correctedBy( required numeric firmId, required numeric id ){
		return val(
			queryExecute(
				"SELECT MAX(id) AS newer FROM communications WHERE firm_id = :firmId AND corrects_communication_id = :id AND withdrawn_at IS NULL",
				{
					firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
					id     : { value : arguments.id, cfsqltype : "cf_sql_bigint" }
				}
			).newer
		);
	}

	/** The entry holding this email on the matter, or 0. */
	numeric function idOfMessage( required numeric firmId, required numeric matterId, required string messageKey ){
		var row = variables.query
			.from( variables.TABLE )
			.select( [ "id" ] )
			.where( "firm_id", arguments.firmId )
			.where( "matter_id", arguments.matterId )
			.where( "message_key", arguments.messageKey )
			.first();

		return row.isEmpty() ? 0 : val( row.id );
	}

	/** Is this the address of one of the firm's own users or staff? */
	boolean function isFirmAddress( required numeric firmId, required string address ){
		return len( arguments.address ) && queryExecute(
			"SELECT id FROM users WHERE firm_id = :firmId AND email = :address
			 UNION ALL
			 SELECT id FROM staff WHERE firm_id = :firmId AND email = :address
			 LIMIT 1",
			{
				firmId  : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				address : { value : arguments.address, cfsqltype : "cf_sql_varchar" }
			}
		).recordCount > 0;
	}

	/** Email address -> contact id, for the matter's own clients and other people. */
	struct function contactsByAddress( required numeric firmId, required numeric matterId ){
		var found = {};

		for ( var row in queryExecute(
			"SELECT e.email, e.contact_id
			 FROM contact_emails e
			 WHERE e.firm_id = :firmId AND e.contact_id IN (
				SELECT cl.contact_id FROM matter_clients mc JOIN clients cl ON cl.id = mc.client_id AND cl.firm_id = mc.firm_id
				WHERE mc.firm_id = :firmId AND mc.matter_id = :matterId
				UNION
				SELECT mp.contact_id FROM matter_participants mp WHERE mp.firm_id = :firmId AND mp.matter_id = :matterId
			 )
			 ORDER BY e.id DESC",
			{
				firmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				matterId : { value : arguments.matterId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		) ) {
			found[ lCase( trim( row.email ) ) ] = row.contact_id;
		}

		return found;
	}

	/* =========================================================== internals */

	/** The WHERE and its bound values, shared by the page and its count. */
	private struct function searchFor( required numeric firmId, required numeric matterId, required struct filters ){
		var where  = "c.firm_id = :firmId AND c.matter_id = :matterId";
		var params = {
			"firmId"   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
			"matterId" : { value : arguments.matterId, cfsqltype : "cf_sql_bigint" }
		};

		if ( len( arguments.filters.kind ) ) {
			where            &= " AND c.kind = :kind";
			params[ "kind" ]  = { value : arguments.filters.kind, cfsqltype : "cf_sql_varchar" };
		}

		if ( len( arguments.filters.words ) ) {
			// "!" escapes the wildcards, so "50%" finds only "50%".
			var words = reReplace( arguments.filters.words, "([!%_])", "!\1", "all" );

			where &= " AND ( c.subject LIKE :words ESCAPE '!' OR c.body LIKE :words ESCAPE '!' OR EXISTS (
				SELECT 1 FROM communication_participants p
				WHERE p.communication_id = c.id AND p.firm_id = c.firm_id
				  AND ( p.name LIKE :words ESCAPE '!' OR p.address LIKE :words ESCAPE '!' )
			) )";
			params[ "words" ] = { value : "%" & words & "%", cfsqltype : "cf_sql_varchar" };

			if ( !arguments.filters.readsWithdrawn ) {
				where &= " AND c.withdrawn_at IS NULL";
			}
		}

		return { "where" : where, "params" : params };
	}

}
