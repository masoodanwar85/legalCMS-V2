/**
 * Persistence for the API change log. Every read is scoped by firm.
 *
 * Insert-only by design: nothing in the application updates a row here, because
 * a log that can be edited is not a log. Rows go when the firm goes, by cascade.
 *
 * shortcut: no retention policy, so the log grows without bound. This project
 * has no scheduler to hang one on; add a pruning task when it does, or trim the
 * table from a deploy step.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	variables.TABLE = "api_change_log";

	// `l.*` as raw SQL rather than through `select()`: qb quotes each
	// identifier, and a quoted `*` is not valid SQL.
	// A sign-in token is named by the software, so it says nothing the user's name does not.
	variables.READ = "l.*, u.name AS user_name, CASE WHEN t.is_sign_in = 1 THEN '' ELSE t.name END AS token_name";

	core.models.api.ApiChange function create( required core.models.api.ApiChange change ){
		var stamp = now();

		var result = variables.query
			.from( variables.TABLE )
			.insert( {
				"firm_id"       : arguments.change.getFirmId(),
				"user_id"       : nullableNumber( arguments.change.getUserId() ),
				"token_id"      : nullableNumber( arguments.change.getTokenId() ),
				"action"        : left( arguments.change.getAction(), 32 ),
				"resource_type" : left( arguments.change.getResourceType(), 32 ),
				"resource_id"   : nullableNumber( arguments.change.getResourceId() ),
				"before_json"   : arguments.change.getBeforeJson() ?: "",
				"after_json"    : arguments.change.getAfterJson() ?: "",
				"created_at"    : { value : stamp, cfsqltype : "cf_sql_timestamp" }
			} );

		arguments.change.setId( generatedKey( result, variables.TABLE ) );
		arguments.change.setCreatedAt( stamp );

		return arguments.change;
	}

	/**
	 * The firm's changes, newest first.
	 *
	 * `LEFT JOIN`, both of them: a change outlives the user who made it and the
	 * token they used, and an inner join would make the log silently lose
	 * exactly the entries somebody deleting a token would want gone.
	 *
	 * @resourceType Narrow to `page` or `media`.
	 * @resourceId   Narrow to one thing's history. Needs `resourceType` to mean
	 *               anything — ids are unique within a type, not across them.
	 */
	array function findForFirm(
		required numeric firmId,
		numeric limit       = 50,
		numeric offset      = 0,
		string resourceType = "",
		numeric resourceId  = 0
	){
		return scoped( arguments.firmId, arguments.resourceType, arguments.resourceId )
			.selectRaw( variables.READ )
			.leftJoin( "users AS u", "u.id", "l.user_id" )
			.leftJoin( "api_tokens AS t", "t.id", "l.token_id" )
			.orderBy( "l.created_at", "desc" )
			// Then by id, because a burst of changes shares a second and
			// without this their order on the screen is whatever MySQL felt
			// like — which looks like the log being wrong.
			.orderBy( "l.id", "desc" )
			.limit( arguments.limit )
			.offset( arguments.offset )
			.get()
			.map( ( row ) => toChange( row ) );
	}

	numeric function countForFirm(
		required numeric firmId,
		string resourceType = "",
		numeric resourceId  = 0
	){
		return scoped( arguments.firmId, arguments.resourceType, arguments.resourceId ).count();
	}

	function findById( required numeric id, required numeric firmId ){
		var rows = scoped( arguments.firmId )
			.selectRaw( variables.READ )
			.leftJoin( "users AS u", "u.id", "l.user_id" )
			.leftJoin( "api_tokens AS t", "t.id", "l.token_id" )
			.where( "l.id", arguments.id )
			.get();

		if ( !rows.len() ) {
			return;
		}

		return toChange( rows[ 1 ] );
	}

	/**
	 * The changes a person may read that match what they asked for, newest
	 * first. See ChangeLogReader for the criteria.
	 */
	array function search( required struct criteria, required numeric limit, required numeric offset ){
		var built = searchSql( arguments.criteria );

		built.params[ "pageLimit" ]  = { value : arguments.limit, cfsqltype : "cf_sql_integer" };
		built.params[ "pageOffset" ] = { value : arguments.offset, cfsqltype : "cf_sql_integer" };

		// The page is picked by id first: sorting whole rows would drag two
		// snapshots each through the sort.
		return queryExecute(
			"SELECT #variables.READ#
			 FROM ( SELECT l.id FROM api_change_log l #built.where# ORDER BY l.created_at DESC, l.id DESC LIMIT :pageLimit OFFSET :pageOffset ) page
			 JOIN api_change_log l ON l.id = page.id
			 LEFT JOIN users u ON u.id = l.user_id
			 LEFT JOIN api_tokens t ON t.id = l.token_id
			 ORDER BY l.created_at DESC, l.id DESC",
			built.params,
			{ returntype : "array" }
		).map( ( row ) => toChange( row ) );
	}

	numeric function countMatching( required struct criteria ){
		var built = searchSql( arguments.criteria );

		return val( queryExecute( "SELECT COUNT(*) AS n FROM api_change_log l " & built.where, built.params ).n );
	}

	/** Everyone in the firm with an entry to their name, for a list to choose from. */
	array function peopleIn( required numeric firmId ){
		return queryExecute(
			"SELECT u.id, u.name FROM users u
			 WHERE u.firm_id = :firmId AND EXISTS ( SELECT 1 FROM api_change_log l WHERE l.firm_id = :logFirmId AND l.user_id = u.id )
			 ORDER BY u.name, u.id",
			{
				firmId    : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				logFirmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		).map( function( row ){
			return { "id" : javacast( "long", row.id ), "name" : row.name };
		} );
	}

	array function typesIn( required numeric firmId ){
		return queryExecute(
			"SELECT DISTINCT resource_type FROM api_change_log WHERE firm_id = :firmId ORDER BY resource_type",
			{ firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" } },
			{ returntype : "array" }
		).map( ( row ) => row.resource_type );
	}

	/* -------------------------------------------------------------- internals */

	private struct function searchSql( required struct criteria ){
		var asked  = arguments.criteria;
		var where  = "WHERE l.firm_id = :firmId";
		var params = { "firmId" : { value : asked.firmId, cfsqltype : "cf_sql_bigint" } };

		if ( structKeyExists( asked, "id" ) ) {
			where &= " AND l.id = :id";
			params[ "id" ] = { value : asked.id, cfsqltype : "cf_sql_bigint" };
		}
		if ( asked.userId > 0 ) {
			where &= " AND l.user_id = :userId";
			params[ "userId" ] = { value : asked.userId, cfsqltype : "cf_sql_bigint" };
		}
		if ( len( asked.resourceType ) ) {
			where &= " AND l.resource_type = :resourceType";
			params[ "resourceType" ] = { value : asked.resourceType, cfsqltype : "cf_sql_varchar" };
		}
		if ( asked.resourceId > 0 ) {
			where &= " AND l.resource_id = :resourceId";
			params[ "resourceId" ] = { value : asked.resourceId, cfsqltype : "cf_sql_bigint" };
		}
		if ( len( asked.action ) ) {
			where &= " AND l.action = :action";
			params[ "action" ] = { value : asked.action, cfsqltype : "cf_sql_varchar" };
		}
		if ( len( asked.since ) ) {
			where &= " AND l.created_at >= :since";
			params[ "since" ] = { value : asked.since, cfsqltype : "cf_sql_varchar" };
		}
		if ( len( asked.before ) ) {
			where &= " AND l.created_at < :before";
			params[ "before" ] = { value : asked.before, cfsqltype : "cf_sql_varchar" };
		}

		if ( asked.scope.walled ) {
			where &= wallSql( asked.scope, params );
		}

		return { "where" : where, "params" : params };
	}

	/**
	 * Leaves out what a wall hides: see ChangeLogAccess. An entry is kept only
	 * when it is shown to be harmless, so anything unclear is left out.
	 */
	private string function wallSql( required struct scope, required struct params ){
		// `[ "" ]` and `[ 0 ]`: an empty IN list is not valid SQL.
		arguments.params[ "openTypes" ]   = { value : arguments.scope.open.isEmpty() ? "" : arguments.scope.open.toList(), cfsqltype : "cf_sql_varchar", list : true };
		arguments.params[ "matterTypes" ] = { value : arguments.scope.matterTypes.isEmpty() ? "" : arguments.scope.matterTypes.toList(), cfsqltype : "cf_sql_varchar", list : true };

		for ( var name in [ "hiddenAsRecord", "hiddenBefore", "hiddenAfter" ] ) {
			arguments.params[ name ] = { value : arguments.scope.hiddenIds.toList(), cfsqltype : "cf_sql_bigint", list : true };
		}

		var was   = matterIdSql( "l.before_json" );
		var now   = matterIdSql( "l.after_json" );
		var words = "";

		for ( var i = 1; i <= arguments.scope.hiddenWords.len(); i++ ) {
			words &= " AND INSTR( l.before_json, :wordBefore#i# ) = 0 AND INSTR( l.after_json, :wordAfter#i# ) = 0";
			arguments.params[ "wordBefore#i#" ] = { value : asInJson( arguments.scope.hiddenWords[ i ] ), cfsqltype : "cf_sql_varchar" };
			arguments.params[ "wordAfter#i#" ]  = { value : asInJson( arguments.scope.hiddenWords[ i ] ), cfsqltype : "cf_sql_varchar" };
		}

		return " AND ( l.resource_type IN ( :openTypes )
			OR ( ( ( l.resource_type = 'matter' AND l.resource_id NOT IN ( :hiddenAsRecord ) )
			       OR ( l.resource_type IN ( :matterTypes ) AND GREATEST( #was#, #now# ) > 0
			            AND #was# NOT IN ( :hiddenBefore ) AND #now# NOT IN ( :hiddenAfter ) ) )
			     #words# ) )";
	}

	/** A snapshot's `matterId`, or 0. */
	private string function matterIdSql( required string column ){
		return "COALESCE( CAST( JSON_UNQUOTE( JSON_EXTRACT( IF( JSON_VALID( #arguments.column# ), #arguments.column#, '{}' ), '$.matterId' ) ) AS DECIMAL( 20, 0 ) ), 0 )";
	}

	/** Text as it is written inside a JSON string. The `x` keeps a word that looks like a number a string. */
	private string function asInJson( required string text ){
		var written = serializeJSON( "x" & arguments.text );

		return mid( written, 3, len( written ) - 3 );
	}

	private function scoped(
		required numeric firmId,
		string resourceType = "",
		numeric resourceId  = 0
	){
		var builder = variables.query
			.from( variables.TABLE & " AS l" )
			.where( "l.firm_id", arguments.firmId );

		if ( len( trim( arguments.resourceType ) ) ) {
			builder.where( "l.resource_type", trim( arguments.resourceType ) );

			if ( arguments.resourceId ) {
				builder.where( "l.resource_id", arguments.resourceId );
			}
		}

		return builder;
	}

	private core.models.api.ApiChange function toChange( required any row ){
		var change = wirebox
			.getInstance( "ApiChange@core" )
			.setId( arguments.row.id )
			.setFirmId( arguments.row.firm_id )
			.setAction( arguments.row.action )
			.setResourceType( arguments.row.resource_type )
			.setBeforeJson( arguments.row.before_json ?: "" )
			.setAfterJson( arguments.row.after_json ?: "" )
			.setCreatedAt( arguments.row.created_at )
			.setUserName( arguments.row.user_name ?: "" )
			.setTokenName( arguments.row.token_name ?: "" );

		// Nullable columns, so each is set only when there is a value: an
		// unset property reads as null, which is the truth for a change whose
		// user or token has since been deleted.
		if ( len( arguments.row.user_id ?: "" ) ) {
			change.setUserId( val( arguments.row.user_id ) );
		}
		if ( len( arguments.row.token_id ?: "" ) ) {
			change.setTokenId( val( arguments.row.token_id ) );
		}
		if ( len( arguments.row.resource_id ?: "" ) ) {
			change.setResourceId( val( arguments.row.resource_id ) );
		}

		return change;
	}

	private struct function nullableNumber( value ){
		return {
			value     : isNull( arguments.value ) ? "" : arguments.value,
			cfsqltype : "cf_sql_bigint",
			null      : isNull( arguments.value )
		};
	}

}
