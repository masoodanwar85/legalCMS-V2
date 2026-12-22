/**
 * The `matters` rows. See FirmRecordRepository for the plain reads and the
 * versioned update; the searches here add the walls rule, so a list never
 * shows a matter its viewer is shut out of.
 *
 * The rule, for a viewer (a user id):
 *   - no `deny` row for them on the matter, and
 *   - the matter is not restricted, or they have an `allow` row.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "matters";
	variables.ORDER_BY = [ "opened_on" ];
	variables.FIELDS   = [
		{ column : "matter_number",        key : "matterNumber",       type : "string" },
		{ column : "title",                key : "title",              type : "string" },
		{ column : "description",          key : "description",        type : "string" },
		{ column : "practice_area_id",     key : "practiceAreaId",     type : "id" },
		{ column : "matter_type_id",       key : "matterTypeId",       type : "id" },
		{ column : "matter_subtype_id",    key : "matterSubtypeId",    type : "id" },
		{ column : "jurisdiction_id",      key : "jurisdictionId",     type : "id" },
		{ column : "status",               key : "status",             type : "string" },
		{ column : "stage_id",             key : "stageId",            type : "id" },
		{ column : "parent_matter_id",     key : "parentMatterId",     type : "id" },
		{ column : "matter_group_id",      key : "matterGroupId",      type : "id" },
		{ column : "enquiry_id",           key : "enquiryId",          type : "id" },
		{ column : "responsible_staff_id", key : "responsibleStaffId", type : "id" },
		{ column : "opened_on",            key : "openedOn",           type : "date" },
		{ column : "closed_on",            key : "closedOn",           type : "date" },
		{ column : "restricted",           key : "restricted",         type : "bool" },
		{ column : "origin",               key : "origin",             type : "string" }
	];

	/**
	 * A page of the matters this viewer may see, newest first, as summaries.
	 *
	 * @filters q (number, title or a client's name), status, clientId, staffId
	 */
	array function search(
		required numeric firmId,
		required numeric viewerId,
		required struct filters,
		numeric limit  = 25,
		numeric offset = 0
	){
		var built = searchSql( arguments.firmId, arguments.viewerId, arguments.filters );
		var sql   = "
			SELECT m.id, m.matter_number, m.title, m.status, m.opened_on, m.closed_on, m.restricted,
			       s.name AS stage_name, t.name AS type_name, pa.name AS area_name,
			       CONCAT_WS( ' ', rs.first_name, rs.last_name ) AS responsible_name,
			       ( SELECT GROUP_CONCAT( c.display_name ORDER BY mc.is_primary DESC, c.sort_name SEPARATOR ', ' )
			         FROM matter_clients mc
			         JOIN clients cl ON cl.id = mc.client_id
			         JOIN contacts c ON c.id = cl.contact_id
			         WHERE mc.matter_id = m.id AND mc.firm_id = m.firm_id ) AS client_names
			FROM matters m
			LEFT JOIN matter_stages s ON s.id = m.stage_id
			LEFT JOIN matter_types t ON t.id = m.matter_type_id
			LEFT JOIN practice_areas pa ON pa.id = m.practice_area_id
			LEFT JOIN staff rs ON rs.id = m.responsible_staff_id
			" & built.where & "
			ORDER BY m.opened_on DESC, m.id DESC
			LIMIT :pageLimit OFFSET :pageOffset";
		var params = built.params;

		params[ "pageLimit" ]  = { value : arguments.limit, cfsqltype : "cf_sql_integer" };
		params[ "pageOffset" ] = { value : arguments.offset, cfsqltype : "cf_sql_integer" };

		var found = [];

		for ( var row in queryExecute( sql, params, { returntype : "array" } ) ) {
			found.append( {
				"id"              : javacast( "long", row.id ),
				"matterNumber"    : row.matter_number,
				"title"           : row.title,
				"status"          : row.status,
				"openedOn"        : dateFormat( row.opened_on, "yyyy-mm-dd" ),
				"closedOn"        : len( textOf( row, "closed_on" ) ) ? dateFormat( row.closed_on, "yyyy-mm-dd" ) : "",
				"restricted"      : isBoolean( row.restricted ) && row.restricted,
				"stageName"       : textOf( row, "stage_name" ),
				"typeName"        : textOf( row, "type_name" ),
				"areaName"        : textOf( row, "area_name" ),
				"responsibleName" : textOf( row, "responsible_name" ),
				"clientNames"     : textOf( row, "client_names" )
			} );
		}

		return found;
	}

	numeric function countSearch( required numeric firmId, required numeric viewerId, required struct filters ){
		var built = searchSql( arguments.firmId, arguments.viewerId, arguments.filters );
		var rows  = queryExecute(
			"SELECT COUNT(*) AS n FROM matters m " & built.where,
			built.params,
			{ returntype : "array" }
		);

		return val( rows[ 1 ].n );
	}

	// What `countByStatus` can group by. These are SQL, so never taken from input. A type's name is
	// unique only within its practice area, and a stage's not at all, so each says what it belongs to.
	variables.GROUPINGS = {
		"lawyer" : { column : "responsible_staff_id", table : "staff", label : "CONCAT_WS( ' ', g.first_name, g.last_name )", within : "" },
		"type"   : {
			column : "matter_type_id",
			table  : "matter_types",
			label  : "CONCAT( g.name, COALESCE( CONCAT( ' (', w.name, ')' ), '' ) )",
			within : "LEFT JOIN practice_areas w ON w.id = g.practice_area_id AND w.firm_id = g.firm_id"
		},
		"area"   : { column : "practice_area_id", table : "practice_areas", label : "g.name", within : "" },
		"stage"  : {
			column : "stage_id",
			table  : "matter_stages",
			label  : "CONCAT( g.name, COALESCE( CONCAT( ' (', w.name, ')' ), '' ) )",
			within : "LEFT JOIN matter_types w ON w.id = g.matter_type_id AND w.firm_id = g.firm_id"
		}
	};

	/**
	 * How many matters this viewer may see at each status, by lawyer, type,
	 * area or stage. Matters with none come last, with id 0 and no name.
	 *
	 * @groupBy A key of GROUPINGS
	 */
	array function countByStatus( required numeric firmId, required numeric viewerId, required string groupBy ){
		var by     = variables.GROUPINGS[ arguments.groupBy ];
		var params = wallParams( arguments.viewerId );
		var found  = [];

		params[ "firmId" ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };

		for ( var row in queryExecute(
			"SELECT c.group_id, c.group_name, COUNT(*) AS n,
			        SUM( CASE WHEN c.status = 'open' THEN 1 ELSE 0 END ) AS open_n,
			        SUM( CASE WHEN c.status = 'on_hold' THEN 1 ELSE 0 END ) AS on_hold_n,
			        SUM( CASE WHEN c.status = 'closed' THEN 1 ELSE 0 END ) AS closed_n
			 FROM ( SELECT COALESCE( g.id, 0 ) AS group_id, COALESCE( #by.label#, '' ) AS group_name, m.status
			        FROM matters m
			        LEFT JOIN #by.table# g ON g.id = m.#by.column# AND g.firm_id = m.firm_id
			        #by.within#
			        WHERE m.firm_id = :firmId #wallClause()# ) c
			 GROUP BY c.group_id, c.group_name
			 ORDER BY c.group_id = 0, c.group_name, c.group_id",
			params,
			{ returntype : "array" }
		) ) {
			found.append( {
				"id"     : javacast( "long", row.group_id ),
				"name"   : row.group_name,
				"open"   : javacast( "int", row.open_n ),
				"onHold" : javacast( "int", row.on_hold_n ),
				"closed" : javacast( "int", row.closed_n ),
				"total"  : javacast( "int", row.n )
			} );
		}

		return found;
	}

	/** Of these matter ids, the ones in this firm that the viewer may see. */
	array function visibleIds( required numeric firmId, required numeric viewerId, required array ids ){
		if ( arguments.ids.isEmpty() ) {
			return [];
		}

		var params = wallParams( arguments.viewerId );

		params[ "firmId" ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };
		params[ "ids" ]    = { value : arguments.ids.toList(), cfsqltype : "cf_sql_bigint", list : true };

		var found = [];

		for ( var row in queryExecute(
			"SELECT m.id FROM matters m WHERE m.firm_id = :firmId AND m.id IN ( :ids ) " & wallClause(),
			params,
			{ returntype : "array" }
		) ) {
			found.append( javacast( "long", row.id ) );
		}

		return found;
	}

	/** How many of the firm's matters a wall hides from this viewer. */
	numeric function countHiddenFrom( required numeric firmId, required numeric viewerId ){
		var params = wallParams( arguments.viewerId );

		params[ "firmId" ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };

		return val( queryExecute(
			"SELECT COUNT(*) AS n FROM matters m WHERE m.firm_id = :firmId AND NOT ( 1 = 1 " & wallClause() & " )",
			params
		).n );
	}

	/** @return `[ { id, words : [ number, title ] } ]` for each matter a wall hides from this viewer */
	array function listHiddenFrom( required numeric firmId, required numeric viewerId ){
		var params = wallParams( arguments.viewerId );

		params[ "firmId" ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };

		return queryExecute(
			"SELECT m.id, m.matter_number, m.title FROM matters m WHERE m.firm_id = :firmId AND NOT ( 1 = 1 " & wallClause() & " )",
			params,
			{ returntype : "array" }
		).map( function( row ){
			return { "id" : javacast( "long", row.id ), "words" : [ row.matter_number, row.title ] };
		} );
	}

	/**
	 * Of these matter ids, the ones with no wall of any kind. For a count
	 * shown to everyone on another matter: a walled matter must not be given
	 * away by being counted.
	 */
	array function unwalledIds( required numeric firmId, required array ids ){
		if ( arguments.ids.isEmpty() ) {
			return [];
		}

		var found = [];

		for ( var row in queryExecute(
			"SELECT m.id FROM matters m
			 WHERE m.firm_id = :firmId AND m.id IN ( :ids ) AND m.restricted = 0
			   AND NOT EXISTS ( SELECT 1 FROM matter_access a
			                    WHERE a.matter_id = m.id AND a.firm_id = m.firm_id AND a.access = 'deny' )",
			{
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				ids    : { value : arguments.ids.toList(), cfsqltype : "cf_sql_bigint", list : true }
			},
			{ returntype : "array" }
		) ) {
			found.append( javacast( "long", row.id ) );
		}

		return found;
	}

	/**
	 * Lock the matter's row until the transaction ends, so two people closing
	 * or reopening it take turns. Call first inside a `transaction`: what is
	 * read after it is then as committed now.
	 *
	 * @return its status as committed now, or "" when there is no such matter
	 */
	string function lockRow( required numeric firmId, required numeric id ){
		return queryExecute(
			"SELECT status FROM matters WHERE id = :id AND firm_id = :firmId FOR UPDATE",
			{
				id     : { value : arguments.id, cfsqltype : "cf_sql_bigint" },
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
			}
		).status;
	}

	boolean function isVisible( required numeric firmId, required numeric viewerId, required numeric id ){
		return !visibleIds( arguments.firmId, arguments.viewerId, [ arguments.id ] ).isEmpty();
	}

	/** The parent chain above a matter, nearest first (ids only, any visibility). */
	array function ancestorsOf( required numeric firmId, required numeric id ){
		var chain   = [];
		var current = arguments.id;

		// The depth cap stops a loop that somehow got into the data.
		for ( var depth = 1; depth <= 50; depth++ ) {
			var rows = queryExecute(
				"SELECT parent_matter_id FROM matters WHERE id = :id AND firm_id = :firmId",
				{
					id     : { value : current, cfsqltype : "cf_sql_bigint" },
					firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
				},
				{ returntype : "array" }
			);

			if ( rows.isEmpty() || !len( textOf( rows[ 1 ], "parent_matter_id" ) ) ) {
				break;
			}

			current = val( rows[ 1 ].parent_matter_id );
			chain.append( current );
		}

		return chain;
	}

	/** Ids of the matters directly under this one. */
	array function childIdsOf( required numeric firmId, required numeric id ){
		var found = [];

		for ( var row in variables.query
			.from( "matters" )
			.select( "id" )
			.where( "firm_id", arguments.firmId )
			.where( "parent_matter_id", arguments.id )
			.orderBy( "id" )
			.get() ) {
			found.append( javacast( "long", row.id ) );
		}

		return found;
	}

	/** id, number and title of these matters, keyed by id as a string. */
	struct function headlines( required numeric firmId, required array ids ){
		var found = {};

		if ( arguments.ids.isEmpty() ) {
			return found;
		}

		for ( var row in variables.query
			.from( "matters" )
			.select( [ "id", "matter_number", "title", "status" ] )
			.where( "firm_id", arguments.firmId )
			.whereIn( "id", arguments.ids )
			.get() ) {
			found[ toString( row.id ) ] = {
				"id"           : javacast( "long", row.id ),
				"matterNumber" : row.matter_number,
				"title"        : row.title,
				"status"       : row.status
			};
		}

		return found;
	}

	/* ----------------------------------------------------------- internals */

	private struct function searchSql( required numeric firmId, required numeric viewerId, required struct filters ){
		var where  = "WHERE m.firm_id = :firmId " & wallClause();
		var params = wallParams( arguments.viewerId );

		params[ "firmId" ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };

		if ( len( arguments.filters.status ) ) {
			where &= " AND m.status = :status";
			params[ "status" ] = { value : arguments.filters.status, cfsqltype : "cf_sql_varchar" };
		}

		if ( arguments.filters.clientId > 0 ) {
			where &= " AND EXISTS ( SELECT 1 FROM matter_clients fc WHERE fc.matter_id = m.id AND fc.firm_id = m.firm_id AND fc.client_id = :clientId )";
			params[ "clientId" ] = { value : arguments.filters.clientId, cfsqltype : "cf_sql_bigint" };
		}

		if ( arguments.filters.staffId > 0 ) {
			where &= " AND EXISTS ( SELECT 1 FROM matter_team_members ft WHERE ft.matter_id = m.id AND ft.firm_id = m.firm_id AND ft.staff_id = :staffId )";
			params[ "staffId" ] = { value : arguments.filters.staffId, cfsqltype : "cf_sql_bigint" };
		}

		if ( len( arguments.filters.q ) ) {
			var like = "%" & escapeLike( arguments.filters.q ) & "%";

			where &= "
				AND ( m.matter_number LIKE :qNumber OR m.title LIKE :qTitle
				      OR EXISTS ( SELECT 1 FROM matter_clients qc
				                  JOIN clients qcl ON qcl.id = qc.client_id
				                  JOIN contacts qct ON qct.id = qcl.contact_id
				                  WHERE qc.matter_id = m.id AND qc.firm_id = m.firm_id
				                    AND ( qct.display_name LIKE :qName OR qcl.client_number LIKE :qClient ) ) )";
			params[ "qNumber" ] = { value : like, cfsqltype : "cf_sql_varchar" };
			params[ "qTitle" ]  = { value : like, cfsqltype : "cf_sql_varchar" };
			params[ "qName" ]   = { value : like, cfsqltype : "cf_sql_varchar" };
			params[ "qClient" ] = { value : like, cfsqltype : "cf_sql_varchar" };
		}

		return { where : where, params : params };
	}

	/**
	 * The walls rule for another module's query that joins matters as `m`:
	 * `{ sql, params }`, the sql starting with AND. One copy of the rule, so
	 * a task list cannot drift from the matter list.
	 */
	struct function wallFilter( required numeric viewerId ){
		return { "sql" : wallClause(), "params" : wallParams( arguments.viewerId ) };
	}

	/**
	 * Whose job it is to put someone on a matter's work, as `{ sql, params }`:
	 * a condition (no leading AND) for a query that joins matters as `m`.
	 * True for the matter's responsible lawyer, and for a firm owner when the
	 * matter has none who can sign in and act, so no matter is left to nobody.
	 */
	struct function staffedByFilter( required numeric userId ){
		return {
			"sql" : "( EXISTS ( SELECT 1 FROM staff ms WHERE ms.id = m.responsible_staff_id AND ms.firm_id = m.firm_id AND ms.user_id = :staffedByUser )
			           OR ( EXISTS ( SELECT 1 FROM user_roles our JOIN roles o ON o.id = our.role_id AND o.firm_id = our.firm_id
			                         WHERE our.user_id = :staffedByOwner AND our.firm_id = m.firm_id AND o.slug = 'owner' )
			                AND NOT EXISTS ( SELECT 1 FROM staff rl JOIN users ru ON ru.id = rl.user_id AND ru.firm_id = rl.firm_id
			                                 WHERE rl.id = m.responsible_staff_id AND rl.firm_id = m.firm_id
			                                   AND rl.status = 'active' AND ru.status = 'active' ) ) )",
			"params" : {
				staffedByUser  : { value : arguments.userId, cfsqltype : "cf_sql_bigint" },
				staffedByOwner : { value : arguments.userId, cfsqltype : "cf_sql_bigint" }
			}
		};
	}

	/** The walls rule, for a query whose matters alias is `m`. */
	private string function wallClause(){
		return "
			AND NOT EXISTS ( SELECT 1 FROM matter_access wd
			                 WHERE wd.matter_id = m.id AND wd.firm_id = m.firm_id
			                   AND wd.user_id = :wallDenyUser AND wd.access = 'deny' )
			AND ( m.restricted = 0
			      OR EXISTS ( SELECT 1 FROM matter_access wa
			                  WHERE wa.matter_id = m.id AND wa.firm_id = m.firm_id
			                    AND wa.user_id = :wallAllowUser AND wa.access = 'allow' ) )";
	}

	private struct function wallParams( required numeric viewerId ){
		return {
			wallDenyUser  : { value : arguments.viewerId, cfsqltype : "cf_sql_bigint" },
			wallAllowUser : { value : arguments.viewerId, cfsqltype : "cf_sql_bigint" }
		};
	}

	/**
	 * Set the responsible staff member (0 for nobody). Bumps the version, so
	 * an edit made against the old one is refused as stale.
	 */
	function setResponsibleStaff( required numeric firmId, required numeric matterId, required numeric staffId ){
		queryExecute(
			"UPDATE matters SET responsible_staff_id = :responsibleId, version = version + 1, updated_at = :changedAt
			 WHERE id = :matterId AND firm_id = :firmId",
			{
				responsibleId : { value : arguments.staffId, cfsqltype : "cf_sql_bigint", null : arguments.staffId <= 0 },
				changedAt     : { value : now(), cfsqltype : "cf_sql_timestamp" },
				matterId      : { value : arguments.matterId, cfsqltype : "cf_sql_bigint" },
				firmId        : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
			}
		);

		return this;
	}

	/** Jurisdictions are shared by every firm. */
	boolean function jurisdictionExists( required numeric id ){
		return !queryExecute(
			"SELECT id FROM jurisdictions WHERE id = :jurisdictionId",
			{ jurisdictionId : { value : arguments.id, cfsqltype : "cf_sql_bigint" } },
			{ returntype : "array" }
		).isEmpty();
	}

	private string function escapeLike( required string text ){
		return replace( replace( replace( arguments.text, "\", "\\", "all" ), "%", "\%", "all" ), "_", "\_", "all" );
	}

	private string function textOf( required struct row, required string column ){
		var raw = structKeyExists( arguments.row, arguments.column ) ? arguments.row[ arguments.column ] : "";

		if ( isNull( raw ) ) {
			return "";
		}

		return raw;
	}

}
