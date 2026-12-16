/**
 * The link rows of the court tables, which carry no version of their own:
 * which matters a proceeding belongs to, and its parties. The service checks
 * that both ends belong to the firm; the composite keys check it again.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	variables.TABLES = [ "matter_proceedings", "proceeding_participants" ];

	/* ---------------------------------------------------------- matters */

	/** `{ id, matterId, matterNumber, title, note }` for each matter of the proceeding. */
	array function mattersOf( required numeric firmId, required numeric proceedingId ){
		var found = [];

		for ( var row in run(
			"
			SELECT mp.id, mp.matter_id, mp.note, m.matter_number, m.title
			FROM matter_proceedings mp
			JOIN matters m ON m.id = mp.matter_id AND m.firm_id = mp.firm_id
			WHERE mp.firm_id = :firmId AND mp.proceeding_id = :proceedingId
			ORDER BY mp.id
			",
			arguments.firmId,
			{ proceedingId : arguments.proceedingId }
		) ) {
			found.append( {
				"id"           : javacast( "long", row.id ),
				"matterId"     : javacast( "long", row.matter_id ),
				"matterNumber" : row.matter_number,
				"title"        : row.title,
				"note"         : textOf( row, "note" )
			} );
		}

		return found;
	}

	/** @throws Proceedings.MatterExists */
	numeric function linkMatter( required numeric firmId, required numeric proceedingId, required numeric matterId, string note = "" ){
		return insertRow(
			"matter_proceedings",
			{
				"firm_id"       : arguments.firmId,
				"matter_id"     : arguments.matterId,
				"proceeding_id" : arguments.proceedingId,
				"note"          : { value : arguments.note, cfsqltype : "cf_sql_varchar", null : !len( arguments.note ) },
				"created_at"    : { value : now(), cfsqltype : "cf_sql_timestamp" }
			},
			"Proceedings.MatterExists",
			"That matter is already linked to this proceeding.",
			"matterId"
		);
	}

	/* ----------------------------------------------------- participants */

	/** The parties, with contact names, and the names of who represents them. */
	array function participantsOf( required numeric firmId, required numeric proceedingId ){
		var found = [];

		for ( var row in run(
			"
			SELECT pp.id, pp.contact_id, pp.role, pp.represented_by_id, pp.is_our_client, pp.sort_order,
			       c.display_name, r.display_name AS rep_name
			FROM proceeding_participants pp
			JOIN contacts c ON c.id = pp.contact_id AND c.firm_id = pp.firm_id
			LEFT JOIN contacts r ON r.id = pp.represented_by_id AND r.firm_id = pp.firm_id
			WHERE pp.firm_id = :firmId AND pp.proceeding_id = :proceedingId
			ORDER BY pp.sort_order, pp.id
			",
			arguments.firmId,
			{ proceedingId : arguments.proceedingId }
		) ) {
			var repId = textOf( row, "represented_by_id" );

			found.append( {
				"id"               : javacast( "long", row.id ),
				"proceedingId"     : javacast( "long", arguments.proceedingId ),
				"contactId"        : javacast( "long", row.contact_id ),
				"name"             : row.display_name,
				"role"             : row.role,
				"representedById"  : len( repId ) ? javacast( "long", repId ) : "",
				"representedBy"    : textOf( row, "rep_name" ),
				"isOurClient"      : isBoolean( row.is_our_client ) && row.is_our_client,
				"sortOrder"        : javacast( "int", row.sort_order )
			} );
		}

		return found;
	}

	/** @throws Proceedings.ParticipantExists */
	numeric function addParticipant(
		required numeric firmId,
		required numeric proceedingId,
		required numeric contactId,
		required string role,
		numeric representedById = 0,
		boolean isOurClient     = false,
		numeric sortOrder       = 0
	){
		return insertRow(
			"proceeding_participants",
			{
				"firm_id"           : arguments.firmId,
				"proceeding_id"     : arguments.proceedingId,
				"contact_id"        : arguments.contactId,
				"role"              : { value : arguments.role, cfsqltype : "cf_sql_varchar" },
				"represented_by_id" : { value : arguments.representedById, cfsqltype : "cf_sql_bigint", null : arguments.representedById <= 0 },
				"is_our_client"     : { value : arguments.isOurClient ? 1 : 0, cfsqltype : "cf_sql_tinyint" },
				"sort_order"        : { value : arguments.sortOrder, cfsqltype : "cf_sql_integer" },
				"created_at"        : { value : now(), cfsqltype : "cf_sql_timestamp" }
			},
			"Proceedings.ParticipantExists",
			"That person is already a party in that role.",
			"contactId"
		);
	}

	/** Whether a contact belongs to the firm. */
	boolean function contactInFirm( required numeric firmId, required numeric contactId ){
		return run(
			"SELECT id FROM contacts WHERE id = :contactId AND firm_id = :firmId",
			arguments.firmId,
			{ contactId : arguments.contactId }
		).len() > 0;
	}

	/** A contact's display name in this firm, or "". */
	string function contactName( required numeric firmId, required numeric contactId ){
		var rows = run(
			"SELECT display_name FROM contacts WHERE id = :contactId AND firm_id = :firmId",
			arguments.firmId,
			{ contactId : arguments.contactId }
		);

		return rows.isEmpty() ? "" : rows[ 1 ].display_name;
	}

	/* ------------------------------------------------------------- staff */

	/** A staff member of this firm: { userId, status }, or {} when there is none. */
	struct function staffMember( required numeric firmId, required numeric staffId ){
		var rows = run(
			"SELECT user_id, status FROM staff WHERE id = :staffId AND firm_id = :firmId",
			arguments.firmId,
			{ staffId : arguments.staffId }
		);

		if ( rows.isEmpty() ) {
			return {};
		}

		var userId = textOf( rows[ 1 ], "user_id" );

		return { "userId" : len( userId ) ? val( userId ) : 0, "status" : rows[ 1 ].status };
	}

	/** Display names of these staff members, by id. */
	struct function staffNames( required numeric firmId, required array staffIds ){
		var names = {};

		if ( arguments.staffIds.isEmpty() ) {
			return names;
		}

		for ( var row in run(
			"SELECT id, first_name, last_name, preferred_name FROM staff WHERE firm_id = :firmId AND id IN ( :staffIds )",
			arguments.firmId,
			{ staffIds : { value : arguments.staffIds.toList(), cfsqltype : "cf_sql_bigint", list : true } }
		) ) {
			var preferred = textOf( row, "preferred_name" );

			names[ toString( row.id ) ] = trim( ( len( preferred ) ? preferred : row.first_name ) & " " & row.last_name );
		}

		return names;
	}

	/* ------------------------------------------------------------ shared */

	/** The row, as stored, or {} when this firm has none. Only for this module's link tables. */
	/**
	 * The proceeding's matter links, locked until the transaction ends, so two
	 * unlinks cannot both pass the "keeps one matter" check. Call inside a transaction.
	 */
	numeric function lockMatterLinks( required numeric firmId, required numeric proceedingId ){
		return run(
			"SELECT id FROM matter_proceedings WHERE firm_id = :firmId AND proceeding_id = :proceedingId FOR UPDATE",
			arguments.firmId,
			{ proceedingId : arguments.proceedingId }
		).len();
	}

	/** Deadlines of this matter that name this proceeding. */
	numeric function deadlinesNaming( required numeric firmId, required numeric matterId, required numeric proceedingId ){
		return run(
			"SELECT id FROM deadlines WHERE firm_id = :firmId AND matter_id = :matterId AND proceeding_id = :proceedingId",
			arguments.firmId,
			{ matterId : arguments.matterId, proceedingId : arguments.proceedingId }
		).len();
	}

	struct function findLink( required string table, required numeric firmId, required numeric id ){
		if ( !variables.TABLES.find( arguments.table ) ) {
			throw( type = "Proceedings.UnknownLink", message = "No link table called [#arguments.table#]." );
		}

		var rows = variables.query
			.from( arguments.table )
			.where( "firm_id", arguments.firmId )
			.where( "id", arguments.id )
			.get();

		return rows.isEmpty() ? {} : rows[ 1 ];
	}

	function deleteLink( required string table, required numeric firmId, required numeric id ){
		if ( findLink( arguments.table, arguments.firmId, arguments.id ).isEmpty() ) {
			return this;
		}

		variables.query
			.from( arguments.table )
			.where( "firm_id", arguments.firmId )
			.where( "id", arguments.id )
			.delete();

		return this;
	}

	private numeric function insertRow(
		required string table,
		required struct values,
		required string errorType,
		required string message,
		required string field
	){
		var result = "";

		try {
			result = variables.query.from( arguments.table ).insert( arguments.values );
		} catch ( any e ) {
			if ( isUniqueViolation( e ) ) {
				throw( type = arguments.errorType, message = arguments.message, extendedInfo = arguments.field );
			}
			rethrow;
		}

		return generatedKey( result, arguments.table );
	}

	private any function run( required string sql, required numeric firmId, required struct params ){
		var bound = {};

		for ( var key in arguments.params ) {
			bound[ key ] = isStruct( arguments.params[ key ] )
				? arguments.params[ key ]
				: { value : arguments.params[ key ], cfsqltype : "cf_sql_bigint" };
		}

		bound[ "firmId" ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };

		return queryExecute( arguments.sql, bound, { returntype : "array" } );
	}

	private string function textOf( required struct row, required string column ){
		var raw = structKeyExists( arguments.row, arguments.column ) ? arguments.row[ arguments.column ] : "";

		if ( isNull( raw ) ) {
			return "";
		}

		return raw;
	}

}
