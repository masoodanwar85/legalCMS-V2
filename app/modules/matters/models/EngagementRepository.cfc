/** What the firm was engaged to do, and the matters each engagement covers. See EngagementService. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "engagements";
	variables.ORDER_BY = [ "created_at" ];
	variables.FIELDS   = [
		{ column : "title",                  key : "title",                type : "string" },
		{ column : "scope",                  key : "scope",                type : "string" },
		{ column : "exclusions",             key : "exclusions",           type : "string" },
		{ column : "status",                 key : "status",               type : "string" },
		{ column : "replaces_engagement_id", key : "replacesEngagementId", type : "id" },
		{ column : "ended_on",               key : "endedOn",              type : "date" },
		{ column : "ended_reason",           key : "endedReason",          type : "string" },
		{ column : "created_by_user_id",     key : "createdByUserId",      type : "id" },
		{ column : "created_by_name",        key : "createdByName",        type : "string" }
	];

	/** Ids of the engagements that cover a matter, newest first. */
	array function idsForMatter( required numeric firmId, required numeric matterId ){
		return linkIds( arguments.firmId, "engagement_id", "desc", "matter_id", arguments.matterId );
	}

	array function matterIdsOf( required numeric firmId, required numeric id ){
		return linkIds( arguments.firmId, "matter_id", "asc", "engagement_id", arguments.id );
	}

	/** Make these the matters the engagement covers. Call inside a `transaction`. */
	function setMatters( required numeric firmId, required numeric id, required array matterIds ){
		variables.query
			.from( "engagement_matters" )
			.where( "firm_id", arguments.firmId )
			.where( "engagement_id", arguments.id )
			.delete();

		for ( var matterId in arguments.matterIds ) {
			variables.query
				.from( "engagement_matters" )
				.insert( {
					"firm_id"       : arguments.firmId,
					"engagement_id" : arguments.id,
					"matter_id"     : matterId,
					"created_at"    : { value : now(), cfsqltype : "cf_sql_timestamp" }
				} );
		}

		return this;
	}

	/**
	 * Lock the engagement until the transaction ends, and read its status as
	 * committed now. Two acceptances at once then see each other's.
	 */
	string function lockStatus( required numeric firmId, required numeric id ){
		return queryExecute(
			"SELECT status FROM engagements WHERE id = :id AND firm_id = :firmId FOR UPDATE",
			{
				id     : { value : arguments.id, cfsqltype : "cf_sql_bigint" },
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
			}
		).status;
	}

	/** Mark an engagement superseded, if it is still current. Its version moves, so an edit of the old one is stale. */
	function supersede( required numeric firmId, required numeric id ){
		variables.query
			.from( variables.TABLE )
			.where( "firm_id", arguments.firmId )
			.where( "id", arguments.id )
			.where( "status", "current" )
			.update( {
				"status"     : "superseded",
				"version"    : variables.query.raw( "version + 1" ),
				"updated_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return this;
	}

	private array function linkIds(
		required numeric firmId,
		required string column,
		required string direction,
		required string filterColumn,
		required numeric filterId
	){
		var found = [];

		for ( var row in variables.query
			.from( "engagement_matters" )
			.select( arguments.column )
			.where( "firm_id", arguments.firmId )
			.where( arguments.filterColumn, arguments.filterId )
			.orderBy( arguments.column, arguments.direction )
			.get() ) {
			found.append( javacast( "long", row[ arguments.column ] ) );
		}

		return found;
	}

}
