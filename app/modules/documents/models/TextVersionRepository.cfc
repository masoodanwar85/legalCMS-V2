/**
 * The versions of a template's or a clause's text: drafted, approved (and
 * then frozen), and retired when a later one is approved. Subclassed once
 * for each, naming the table and the parent column.
 */
component extends="core.models.persistence.FirmRecordRepository" {

	variables.PARENT   = "";
	variables.ORDER_BY = [ "version_number" ];
	variables.FIELDS   = [
		{ column : "version_number",      key : "versionNumber",    type : "int" },
		{ column : "status",              key : "status",           type : "string" },
		{ column : "body",                key : "body",             type : "string" },
		{ column : "body_sha256",         key : "bodySha256",       type : "string" },
		{ column : "change_note",         key : "changeNote",       type : "string" },
		{ column : "created_by_user_id",  key : "createdByUserId",  type : "id" },
		{ column : "created_by_name",     key : "createdByName",    type : "string" },
		{ column : "approved_at",         key : "approvedAt",       type : "datetime" },
		{ column : "approved_by_user_id", key : "approvedByUserId", type : "id" },
		{ column : "approved_by_name",    key : "approvedByName",   type : "string" }
	];

	/** Oldest first. */
	array function forParent( required numeric firmId, required numeric parentId ){
		return listForFirm( arguments.firmId, 0, 0, parentFilter( arguments.parentId ) );
	}

	/** The approved version in use, or {}. */
	struct function approvedOf( required numeric firmId, required numeric parentId ){
		var filters = parentFilter( arguments.parentId );

		filters[ "status" ] = "approved";

		var found = listForFirm( arguments.firmId, 0, 0, filters );

		return found.isEmpty() ? {} : found[ found.len() ];
	}

	/** The draft being worked on, or {}. There is at most one. */
	struct function draftOf( required numeric firmId, required numeric parentId ){
		var filters = parentFilter( arguments.parentId );

		filters[ "status" ] = "draft";

		var found = listForFirm( arguments.firmId, 0, 0, filters );

		return found.isEmpty() ? {} : found[ found.len() ];
	}

	/** Lock the parent's versions for the rest of the transaction. */
	function lockParent( required numeric firmId, required numeric parentId ){
		// TABLE and PARENT are the subclass's own constants, never input.
		queryExecute(
			"SELECT `id` FROM `#variables.TABLE#` WHERE `firm_id` = :firmId AND `#variables.PARENT#` = :parentId FOR UPDATE",
			{
				firmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				parentId : { value : arguments.parentId, cfsqltype : "cf_sql_bigint" }
			}
		);

		return this;
	}

	/** Mark every approved version of the parent retired. */
	function retireApproved( required numeric firmId, required numeric parentId ){
		variables.query
			.from( variables.TABLE )
			.where( "firm_id", arguments.firmId )
			.where( variables.PARENT, arguments.parentId )
			.where( "status", "approved" )
			.update( {
				"status"     : "retired",
				"version"    : variables.query.raw( "`version` + 1" ),
				"updated_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return this;
	}

	/**
	 * Approve a draft, if it is still the draft at `version`.
	 *
	 * @throws Persistence.Stale otherwise
	 */
	function approveDraft(
		required numeric firmId,
		required numeric id,
		required numeric version,
		required numeric userId,
		required string userName
	){
		var stamp   = now();
		var outcome = variables.query
			.from( variables.TABLE )
			.where( "id", arguments.id )
			.where( "firm_id", arguments.firmId )
			.where( "status", "draft" )
			.where( "version", arguments.version )
			.update( {
				"status"              : "approved",
				"approved_at"         : { value : stamp, cfsqltype : "cf_sql_timestamp" },
				"approved_by_user_id" : { value : arguments.userId, cfsqltype : "cf_sql_bigint" },
				"approved_by_name"    : left( arguments.userName, 150 ),
				"version"             : variables.query.raw( "`version` + 1" ),
				"updated_at"          : { value : stamp, cfsqltype : "cf_sql_timestamp" }
			} );

		if ( affectedRows( outcome ) == 0 ) {
			throw(
				type    = "Persistence.Stale",
				message = "Someone else changed this since you opened it. Reload it and make your change again."
			);
		}

		return this;
	}

	private struct function parentFilter( required numeric parentId ){
		var filters = {};

		filters[ variables.PARENT ] = arguments.parentId;

		return filters;
	}

}
