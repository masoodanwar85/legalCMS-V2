/** Estates of people who have died, and the matters that work on each. See EstateService. */
component singleton extends="billing.models.BillingRepository" {

	property name="matters" inject="MatterRepository@matters";

	variables.TABLE    = "estates";
	variables.ORDER_BY = [ "deceased_name" ];
	variables.FIELDS   = [
		{ column : "contact_id",         key : "contactId",       type : "id" },
		{ column : "deceased_name",      key : "deceasedName",    type : "string" },
		{ column : "date_of_death",      key : "dateOfDeath",     type : "date" },
		{ column : "last_address",       key : "lastAddress",     type : "string" },
		{ column : "will_basis",         key : "willBasis",       type : "string" },
		{ column : "will_dated",         key : "willDated",       type : "date" },
		{ column : "will_id",            key : "willId",          type : "id" },
		{ column : "note",               key : "note",            type : "string" },
		{ column : "created_by_user_id", key : "createdByUserId", type : "id" },
		{ column : "created_by_name",    key : "createdByName",   type : "string" }
	];

	/** Estates the viewer may see, newest first. @filters q, matterId. Checked by the service. */
	array function search(
		required numeric firmId,
		required numeric viewerId,
		required struct filters,
		numeric limit  = 25,
		numeric offset = 0
	){
		var built = searchSql( arguments.firmId, arguments.viewerId, arguments.filters );
		var found = [];

		for ( var row in queryExecute(
			"SELECT e.* " & built.sql & " ORDER BY e.created_at DESC, e.id DESC LIMIT #int( arguments.limit )# OFFSET #int( arguments.offset )#",
			built.params,
			{ returntype : "array" }
		) ) {
			found.append( toRecord( row ) );
		}

		return found;
	}

	numeric function countSearch( required numeric firmId, required numeric viewerId, required struct filters ){
		var built = searchSql( arguments.firmId, arguments.viewerId, arguments.filters );

		return val( queryExecute( "SELECT COUNT(*) AS n " & built.sql, built.params ).n );
	}

	/** Ids of the matters that work on the estate. */
	array function matterIdsOf( required numeric firmId, required numeric estateId ){
		var found = [];

		for ( var row in variables.query
			.from( "estate_matters" )
			.select( "matter_id" )
			.where( "firm_id", arguments.firmId )
			.where( "estate_id", arguments.estateId )
			.orderBy( "matter_id" )
			.get() ) {
			found.append( javacast( "long", row.matter_id ) );
		}

		return found;
	}

	/**
	 * Lock the estate and which matters work on it until the transaction
	 * ends. Locking reads only: a plain read first would fix what the rest of
	 * the transaction sees at a moment before the lock was won.
	 *
	 * @return ids of its matters, lowest first
	 */
	array function lockWithMatters( required numeric firmId, required numeric estateId ){
		lockRow( arguments.firmId, arguments.estateId );

		var found = [];

		for ( var row in queryExecute(
			"SELECT matter_id FROM estate_matters WHERE estate_id = :estateId AND firm_id = :firmId ORDER BY matter_id FOR UPDATE",
			{
				estateId : { value : arguments.estateId, cfsqltype : "cf_sql_bigint" },
				firmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		) ) {
			found.append( javacast( "long", row.matter_id ) );
		}

		return found;
	}

	/** The estate a matter works on, or 0. */
	numeric function idForMatter( required numeric firmId, required numeric matterId ){
		var row = variables.query
			.from( "estate_matters" )
			.select( "estate_id" )
			.where( "firm_id", arguments.firmId )
			.where( "matter_id", arguments.matterId )
			.first();

		return row.isEmpty() ? 0 : javacast( "long", row.estate_id );
	}

	function addMatter( required numeric firmId, required numeric estateId, required numeric matterId ){
		var stamp = { value : now(), cfsqltype : "cf_sql_timestamp" };

		try {
			variables.query
				.from( "estate_matters" )
				.insert( {
					"firm_id"    : arguments.firmId,
					"estate_id"  : arguments.estateId,
					"matter_id"  : arguments.matterId,
					"created_at" : stamp,
					"updated_at" : stamp
				} );
		} catch ( any e ) {
			if ( isUniqueViolation( e ) ) {
				throw( type = "Estates.MatterInUse", message = "That matter already works on an estate.", extendedInfo = "matterId" );
			}

			rethrow;
		}
	}

	function removeMatter( required numeric firmId, required numeric estateId, required numeric matterId ){
		variables.query
			.from( "estate_matters" )
			.where( "firm_id", arguments.firmId )
			.where( "estate_id", arguments.estateId )
			.where( "matter_id", arguments.matterId )
			.delete();
	}

	/** An estate is seen only by those who can see every matter that works on it. */
	private struct function searchSql( required numeric firmId, required numeric viewerId, required struct filters ){
		var walls  = variables.matters.wallFilter( arguments.viewerId );
		var params = walls.params;
		var sql    = "FROM estates e
			WHERE e.firm_id = :firmId
			  AND EXISTS ( SELECT 1 FROM estate_matters a WHERE a.estate_id = e.id AND a.firm_id = e.firm_id )
			  AND NOT EXISTS ( SELECT 1 FROM estate_matters em
			                   JOIN matters m ON m.id = em.matter_id AND m.firm_id = em.firm_id
			                   WHERE em.estate_id = e.id AND em.firm_id = e.firm_id AND NOT ( 1 = 1 #walls.sql# ) )";

		params[ "firmId" ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };

		if ( arguments.filters.matterId > 0 ) {
			sql &= " AND EXISTS ( SELECT 1 FROM estate_matters f WHERE f.estate_id = e.id AND f.firm_id = e.firm_id AND f.matter_id = :matterId )";
			params[ "matterId" ] = { value : arguments.filters.matterId, cfsqltype : "cf_sql_bigint" };
		}

		if ( len( arguments.filters.q ) ) {
			sql &= " AND INSTR( e.deceased_name, :q ) > 0";
			params[ "q" ] = { value : arguments.filters.q, cfsqltype : "cf_sql_varchar" };
		}

		return { "sql" : sql, "params" : params };
	}

}
