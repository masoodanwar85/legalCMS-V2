/**
 * Ethical walls: one row per user per matter, `allow` or `deny`. See
 * MatterRepository for how the rows are read on every matter query.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	array function listFor( required numeric firmId, required numeric matterId ){
		var found = [];

		for ( var row in queryExecute(
			"
			SELECT a.id, a.user_id, a.access, a.reason, a.recorded_by_name, a.created_at, u.name AS user_name
			FROM matter_access a
			JOIN users u ON u.id = a.user_id
			WHERE a.firm_id = :firmId AND a.matter_id = :matterId
			ORDER BY a.access, u.name
			",
			{
				firmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				matterId : { value : arguments.matterId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		) ) {
			found.append( toEntry( row ) );
		}

		return found;
	}

	struct function findInFirm( required numeric firmId, required numeric id ){
		var rows = queryExecute(
			"
			SELECT a.id, a.matter_id, a.user_id, a.access, a.reason, a.recorded_by_name, a.created_at, u.name AS user_name
			FROM matter_access a
			JOIN users u ON u.id = a.user_id
			WHERE a.firm_id = :firmId AND a.id = :id
			",
			{
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				id     : { value : arguments.id, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		);

		if ( rows.isEmpty() ) {
			return {};
		}

		var entry = toEntry( rows[ 1 ] );

		entry[ "matterId" ] = javacast( "long", rows[ 1 ].matter_id );

		return entry;
	}

	/** Set a user's access to a matter, replacing what they had. */
	function put(
		required numeric firmId,
		required numeric matterId,
		required numeric userId,
		required string access,
		required string reason,
		required string recordedBy
	){
		queryExecute(
			"
			INSERT INTO matter_access ( firm_id, matter_id, user_id, access, reason, recorded_by_name, created_at )
			VALUES ( :firmId, :matterId, :userId, :access, :reason, :recordedBy, :stamp )
			ON DUPLICATE KEY UPDATE access = VALUES( access ), reason = VALUES( reason ),
			                        recorded_by_name = VALUES( recorded_by_name ), created_at = VALUES( created_at )
			",
			{
				firmId     : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				matterId   : { value : arguments.matterId, cfsqltype : "cf_sql_bigint" },
				userId     : { value : arguments.userId, cfsqltype : "cf_sql_bigint" },
				access     : { value : arguments.access, cfsqltype : "cf_sql_varchar" },
				reason     : { value : arguments.reason, cfsqltype : "cf_sql_varchar", null : !len( arguments.reason ) },
				recordedBy : { value : left( arguments.recordedBy, 150 ), cfsqltype : "cf_sql_varchar" },
				stamp      : { value : now(), cfsqltype : "cf_sql_timestamp" }
			}
		);

		return this;
	}

	function deleteInFirm( required numeric firmId, required numeric id ){
		variables.query
			.from( "matter_access" )
			.where( "firm_id", arguments.firmId )
			.where( "id", arguments.id )
			.delete();

		return this;
	}

	numeric function countAllowed( required numeric firmId, required numeric matterId ){
		return variables.query
			.from( "matter_access" )
			.where( "firm_id", arguments.firmId )
			.where( "matter_id", arguments.matterId )
			.where( "access", "allow" )
			.count();
	}

	/** A user of this firm, or {}: `{ id, name }`. */
	struct function userInFirm( required numeric firmId, required numeric userId ){
		var rows = variables.query
			.from( "users" )
			.select( [ "id", "name" ] )
			.where( "firm_id", arguments.firmId )
			.where( "id", arguments.userId )
			.get();

		return rows.isEmpty() ? {} : { "id" : javacast( "long", rows[ 1 ].id ), "name" : rows[ 1 ].name };
	}

	private struct function toEntry( required struct row ){
		return {
			"id"         : javacast( "long", arguments.row.id ),
			"userId"     : javacast( "long", arguments.row.user_id ),
			"userName"   : arguments.row.user_name,
			"access"     : arguments.row.access,
			"reason"     : structKeyExists( arguments.row, "reason" ) && !isNull( arguments.row.reason ) ? arguments.row.reason : "",
			"recordedBy" : arguments.row.recorded_by_name,
			"recordedAt" : dateTimeFormat( arguments.row.created_at, "iso" )
		};
	}

}
