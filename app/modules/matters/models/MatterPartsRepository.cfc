/**
 * What hangs off a matter: its clients, participants, team and related
 * matters. Each list is read with the names it needs to show, and each link
 * is added or removed on its own. The service checks that the matter is
 * visible to the caller and that every id belongs to the firm; the composite
 * keys make sure of the firm again in the database.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	/* -------------------------------------------------------------- clients */

	array function clientsFor( required numeric firmId, required numeric matterId ){
		var found = [];

		for ( var row in run(
			"
			SELECT mc.id, mc.client_id, mc.is_primary, cl.client_number, cl.status AS client_status,
			       c.id AS contact_id, c.display_name, c.kind
			FROM matter_clients mc
			JOIN clients cl ON cl.id = mc.client_id AND cl.firm_id = mc.firm_id
			JOIN contacts c ON c.id = cl.contact_id AND c.firm_id = cl.firm_id
			WHERE mc.firm_id = :firmId AND mc.matter_id = :matterId
			ORDER BY mc.is_primary DESC, c.sort_name
			",
			arguments.firmId,
			{ matterId : arguments.matterId }
		) ) {
			found.append( {
				"id"           : javacast( "long", row.id ),
				"clientId"     : javacast( "long", row.client_id ),
				"clientNumber" : row.client_number,
				"clientStatus" : row.client_status,
				"contactId"    : javacast( "long", row.contact_id ),
				"name"         : row.display_name,
				"kind"         : row.kind,
				"isPrimary"    : isBoolean( row.is_primary ) && row.is_primary
			} );
		}

		return found;
	}

	/** @throws Matters.ClientExists */
	numeric function addClient( required numeric firmId, required numeric matterId, required numeric clientId, required boolean isPrimary ){
		return insertRow(
			"matter_clients",
			{
				"firm_id"    : arguments.firmId,
				"matter_id"  : arguments.matterId,
				"client_id"  : arguments.clientId,
				"is_primary" : { value : arguments.isPrimary ? 1 : 0, cfsqltype : "cf_sql_tinyint" },
				"created_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
			},
			"Matters.ClientExists",
			"That client is already on this matter.",
			"clientId"
		);
	}

	/** Make one client link the primary, and the others not. */
	function setPrimaryClient( required numeric firmId, required numeric matterId, required numeric linkId ){
		queryExecute(
			"UPDATE matter_clients SET is_primary = ( id = :linkId ) WHERE firm_id = :firmId AND matter_id = :matterId",
			{
				linkId   : { value : arguments.linkId, cfsqltype : "cf_sql_bigint" },
				firmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				matterId : { value : arguments.matterId, cfsqltype : "cf_sql_bigint" }
			}
		);

		return this;
	}

	/* --------------------------------------------------------- participants */

	array function participantsFor( required numeric firmId, required numeric matterId ){
		var found = [];

		for ( var row in run(
			"
			SELECT mp.id, mp.contact_id, mp.role, mp.description, mp.reference, c.display_name, c.kind
			FROM matter_participants mp
			JOIN contacts c ON c.id = mp.contact_id AND c.firm_id = mp.firm_id
			WHERE mp.firm_id = :firmId AND mp.matter_id = :matterId
			ORDER BY mp.role, c.sort_name
			",
			arguments.firmId,
			{ matterId : arguments.matterId }
		) ) {
			found.append( {
				"id"          : javacast( "long", row.id ),
				"contactId"   : javacast( "long", row.contact_id ),
				"name"        : row.display_name,
				"kind"        : row.kind,
				"role"        : row.role,
				"description" : textOf( row, "description" ),
				"reference"   : textOf( row, "reference" )
			} );
		}

		return found;
	}

	/** @throws Matters.ParticipantExists */
	numeric function addParticipant( required numeric firmId, required numeric matterId, required struct data ){
		return insertRow(
			"matter_participants",
			{
				"firm_id"     : arguments.firmId,
				"matter_id"   : arguments.matterId,
				"contact_id"  : arguments.data.contactId,
				"role"        : arguments.data.role,
				"description" : nullable( arguments.data.description ),
				"reference"   : nullable( arguments.data.reference ),
				"created_at"  : { value : now(), cfsqltype : "cf_sql_timestamp" }
			},
			"Matters.ParticipantExists",
			"That contact already has that role on this matter.",
			"contactId"
		);
	}

	/* ----------------------------------------------------------------- team */

	array function teamFor( required numeric firmId, required numeric matterId ){
		var found = [];

		for ( var row in run(
			"
			SELECT tm.id, tm.staff_id, tm.role, s.first_name, s.last_name, s.preferred_name, s.user_id, s.status
			FROM matter_team_members tm
			JOIN staff s ON s.id = tm.staff_id AND s.firm_id = tm.firm_id
			WHERE tm.firm_id = :firmId AND tm.matter_id = :matterId
			ORDER BY FIELD( tm.role, 'responsible', 'supervisor', 'lawyer', 'paralegal', 'assistant', 'other' ), s.last_name
			",
			arguments.firmId,
			{ matterId : arguments.matterId }
		) ) {
			var preferred = textOf( row, "preferred_name" );

			found.append( {
				"id"      : javacast( "long", row.id ),
				"staffId" : javacast( "long", row.staff_id ),
				"name"    : trim( ( len( preferred ) ? preferred : row.first_name ) & " " & row.last_name ),
				"role"    : row.role,
				"userId"  : len( textOf( row, "user_id" ) ) ? javacast( "long", row.user_id ) : "",
				"status"  : row.status
			} );
		}

		return found;
	}

	/** @throws Matters.TeamMemberExists */
	numeric function addTeamMember( required numeric firmId, required numeric matterId, required numeric staffId, required string role ){
		return insertRow(
			"matter_team_members",
			{
				"firm_id"    : arguments.firmId,
				"matter_id"  : arguments.matterId,
				"staff_id"   : arguments.staffId,
				"role"       : arguments.role,
				"created_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
			},
			"Matters.TeamMemberExists",
			"That person is already on the team.",
			"staffId"
		);
	}

	function setTeamRole( required numeric firmId, required numeric linkId, required string role ){
		queryExecute(
			"UPDATE matter_team_members SET role = :role WHERE id = :linkId AND firm_id = :firmId",
			{
				role   : { value : arguments.role, cfsqltype : "cf_sql_varchar" },
				linkId : { value : arguments.linkId, cfsqltype : "cf_sql_bigint" },
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
			}
		);

		return this;
	}

	/** There is one responsible person: whoever held the role becomes a lawyer. */
	function demoteResponsible( required numeric firmId, required numeric matterId ){
		queryExecute(
			"UPDATE matter_team_members SET role = 'lawyer' WHERE firm_id = :firmId AND matter_id = :matterId AND role = 'responsible'",
			{
				firmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				matterId : { value : arguments.matterId, cfsqltype : "cf_sql_bigint" }
			}
		);

		return this;
	}

	/* -------------------------------------------------------------- related */

	/** Matters linked to this one, either way: [ { id, matterId, note } ]. */
	array function relatedFor( required numeric firmId, required numeric matterId ){
		var found = [];

		for ( var row in run(
			"
			SELECT id, related_matter_id AS other_id, note FROM matter_relationships
			WHERE firm_id = :firmId AND matter_id = :matterId
			UNION ALL
			SELECT id, matter_id AS other_id, note FROM matter_relationships
			WHERE firm_id = :sameFirmId AND related_matter_id = :sameMatterId
			ORDER BY id
			",
			arguments.firmId,
			{
				matterId     : arguments.matterId,
				sameFirmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				sameMatterId : { value : arguments.matterId, cfsqltype : "cf_sql_bigint" }
			}
		) ) {
			found.append( {
				"id"       : javacast( "long", row.id ),
				"matterId" : javacast( "long", row.other_id ),
				"note"     : textOf( row, "note" )
			} );
		}

		return found;
	}

	/**
	 * Stored with the lower id first, so A-B and B-A are the same link and
	 * the unique key refuses the second.
	 *
	 * @throws Matters.RelationshipExists
	 */
	numeric function addRelated( required numeric firmId, required numeric matterId, required numeric otherId, required string note ){
		return insertRow(
			"matter_relationships",
			{
				"firm_id"           : arguments.firmId,
				"matter_id"         : min( arguments.matterId, arguments.otherId ),
				"related_matter_id" : max( arguments.matterId, arguments.otherId ),
				"note"              : nullable( arguments.note ),
				"created_at"        : { value : now(), cfsqltype : "cf_sql_timestamp" }
			},
			"Matters.RelationshipExists",
			"Those matters are already linked.",
			"relatedMatterId"
		);
	}

	/* --------------------------------------------------------------- shared */

	/**
	 * One link row, by table and id, in this firm: `{ id, matterId, ... }`
	 * with its columns as they are, or {} when there is none.
	 *
	 * @table one of matter_clients, matter_participants, matter_team_members, matter_relationships
	 */
	struct function findLink( required string table, required numeric firmId, required numeric id ){
		if ( ![ "matter_clients", "matter_participants", "matter_team_members", "matter_relationships" ].find( arguments.table ) ) {
			throw( type = "Matters.UnknownLink", message = "No link table called [#arguments.table#]." );
		}

		var rows = variables.query
			.from( arguments.table )
			.where( "firm_id", arguments.firmId )
			.where( "id", arguments.id )
			.get();

		if ( rows.isEmpty() ) {
			return {};
		}

		var link = rows[ 1 ];

		link[ "matterId" ] = javacast( "long", link.matter_id );

		return link;
	}

	function deleteLink( required string table, required numeric firmId, required numeric id ){
		// findLink checks the table name against the list.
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

	/* ----------------------------------------------------------- internals */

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

	/** Run a query whose firm id is bound here, so none can forget it. */
	private array function run( required string sql, required numeric firmId, required struct params ){
		var bound = {};

		for ( var key in arguments.params ) {
			bound[ key ] = isStruct( arguments.params[ key ] )
				? arguments.params[ key ]
				: { value : arguments.params[ key ], cfsqltype : "cf_sql_bigint" };
		}

		bound[ "firmId" ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };

		return queryExecute( arguments.sql, bound, { returntype : "array" } );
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
