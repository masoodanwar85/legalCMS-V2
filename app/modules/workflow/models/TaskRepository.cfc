/**
 * Tasks. Single rows go through FirmRecordRepository; the searches here join
 * the matter and add its walls rule, so a list never shows a task on a
 * matter the viewer is shut out of.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	property name="matters" inject="MatterRepository@matters";

	variables.TABLE    = "tasks";
	variables.ORDER_BY = [ "sort_order", "id" ];
	variables.FIELDS   = [
		{ column : "matter_id",            key : "matterId",           type : "id" },
		{ column : "workflow_instance_id", key : "workflowInstanceId", type : "id" },
		{ column : "workflow_step_id",     key : "workflowStepId",     type : "id" },
		{ column : "stage_name",           key : "stageName",          type : "string" },
		{ column : "title",                key : "title",              type : "string" },
		{ column : "description",          key : "description",        type : "string" },
		{ column : "status",               key : "status",             type : "string" },
		{ column : "priority",             key : "priority",           type : "string" },
		{ column : "due_on",               key : "dueOn",              type : "date" },
		{ column : "remind_on",            key : "remindOn",           type : "date" },
		{ column : "escalate_on",          key : "escalateOn",         type : "date" },
		{ column : "escalated_at",         key : "escalatedAt",        type : "datetime" },
		{ column : "needs_approval",       key : "needsApproval",      type : "bool" },
		{ column : "submitted_by_user_id", key : "submittedByUserId",  type : "id" },
		{ column : "completed_at",         key : "completedAt",        type : "datetime" },
		{ column : "completed_by",         key : "completedBy",        type : "string" },
		{ column : "approved_by",          key : "approvedBy",         type : "string" },
		{ column : "approval_note",        key : "approvalNote",       type : "string" },
		{ column : "sort_order",           key : "sortOrder",          type : "int" }
	];

	/**
	 * A page of tasks this viewer may see, each with its matter's number and
	 * title.
	 *
	 * @filters matterId, assignedUserId, staffId, status ("active" for open or
	 *          awaiting approval, "" for all), due (overdue, today, week,
	 *          reminders), escalated (true)
	 * @today   `yyyy-mm-dd`, the firm's today
	 */
	array function search(
		required numeric firmId,
		required numeric viewerId,
		required struct filters,
		required string today,
		numeric limit  = 25,
		numeric offset = 0
	){
		var where = whereFor( arguments.firmId, arguments.viewerId, arguments.filters, arguments.today );
		var order = structKeyExists( arguments.filters, "matterId" )
			? "t.sort_order, t.id"
			: "CASE WHEN t.due_on IS NULL THEN 1 ELSE 0 END, t.due_on, t.id";
		var params = where.params;

		params[ "pageLimit" ]  = { value : arguments.limit, cfsqltype : "cf_sql_integer" };
		params[ "pageOffset" ] = { value : arguments.offset, cfsqltype : "cf_sql_integer" };

		var found = [];

		for ( var row in queryExecute(
			"SELECT t.*, m.matter_number, m.title AS matter_title
			 FROM tasks t JOIN matters m ON m.id = t.matter_id AND m.firm_id = t.firm_id
			 #where.sql#
			 ORDER BY #order#
			 LIMIT :pageLimit OFFSET :pageOffset",
			params,
			{ returntype : "array" }
		) ) {
			var record = toRecord( row );

			record[ "matterNumber" ] = row.matter_number;
			record[ "matterTitle" ]  = row.matter_title;
			found.append( record );
		}

		return found;
	}

	numeric function countSearch(
		required numeric firmId,
		required numeric viewerId,
		required struct filters,
		required string today
	){
		var where = whereFor( arguments.firmId, arguments.viewerId, arguments.filters, arguments.today );

		return queryExecute(
			"SELECT COUNT(*) AS n FROM tasks t JOIN matters m ON m.id = t.matter_id AND m.firm_id = t.firm_id #where.sql#",
			where.params,
			{ returntype : "array" }
		)[ 1 ].n;
	}

	/** Every task of one matter, in order (no walls: the caller checked them). */
	/** The matter a task belongs to, in this firm, for its heading. Empty when there is none. */
	struct function matterOf( required numeric firmId, required numeric matterId ){
		return variables.matters.findInFirm( arguments.firmId, arguments.matterId );
	}

	array function forMatter( required numeric firmId, required numeric matterId ){
		return listForFirm( arguments.firmId, 0, 0, { "matter_id" : arguments.matterId } );
	}

	array function forInstance( required numeric firmId, required numeric instanceId ){
		return listForFirm( arguments.firmId, 0, 0, { "workflow_instance_id" : arguments.instanceId } );
	}

	/**
	 * Unfinished tasks of this firm whose reminder date has come by this local
	 * day, each with its matter's number and title. The same test as the
	 * `reminders` filter.
	 */
	array function dueReminders( required numeric firmId, required string today ){
		var found = [];

		for ( var row in queryExecute(
			"SELECT t.*, m.matter_number, m.title AS matter_title
			 FROM tasks t JOIN matters m ON m.id = t.matter_id AND m.firm_id = t.firm_id
			 WHERE t.firm_id = :firmId AND t.status IN ( 'open', 'awaiting_approval' )
			   AND t.remind_on IS NOT NULL AND t.remind_on <= :today
			 ORDER BY t.due_on, t.id",
			{
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				today  : { value : arguments.today, cfsqltype : "cf_sql_date" }
			},
			{ returntype : "array" }
		) ) {
			var record = toRecord( row );

			record[ "matterNumber" ] = row.matter_number;
			record[ "matterTitle" ]  = row.matter_title;
			found.append( record );
		}

		return found;
	}

	/** Open tasks of this firm whose escalation date has come and that were not escalated yet. */
	array function dueForEscalation( required numeric firmId, required string today ){
		var found = [];

		for ( var row in queryExecute(
			"SELECT * FROM tasks
			 WHERE firm_id = :firmId AND status IN ( 'open', 'awaiting_approval' )
			   AND escalate_on IS NOT NULL AND escalate_on <= :today AND escalated_at IS NULL
			 ORDER BY id",
			{
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				today  : { value : arguments.today, cfsqltype : "cf_sql_date" }
			},
			{ returntype : "array" }
		) ) {
			found.append( toRecord( row ) );
		}

		return found;
	}

	/**
	 * Mark it escalated, once: false when another run got there first. Call
	 * inside a transaction, so the row stays locked until the escalation is
	 * recorded.
	 */
	boolean function claimEscalation( required numeric firmId, required numeric id, required string today ){
		var params = {
			taskId : { value : arguments.id, cfsqltype : "cf_sql_bigint" },
			firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
			today  : { value : arguments.today, cfsqltype : "cf_sql_date" }
		};
		// Checked again under the lock: the task may have been finished,
		// escalated or given a later date since it was listed.
		var rows = queryExecute(
			"SELECT id FROM tasks
			 WHERE id = :taskId AND firm_id = :firmId AND escalated_at IS NULL
			   AND status IN ( 'open', 'awaiting_approval' )
			   AND escalate_on IS NOT NULL AND escalate_on <= :today
			 FOR UPDATE",
			params,
			{ returntype : "array" }
		);

		if ( rows.isEmpty() ) {
			return false;
		}

		params[ "escalatedAt" ] = { value : now(), cfsqltype : "cf_sql_timestamp" };
		params[ "changedAt" ]   = { value : now(), cfsqltype : "cf_sql_timestamp" };

		queryExecute(
			"UPDATE tasks SET escalated_at = :escalatedAt, version = version + 1, updated_at = :changedAt
			 WHERE id = :taskId AND firm_id = :firmId",
			params
		);

		return true;
	}

	/** Unfinished tasks of a workflow, counted with a locking read so tasks finished in parallel are seen. */
	numeric function countUnfinished( required numeric firmId, required numeric instanceId ){
		var rows = queryExecute(
			"SELECT COUNT(*) AS n FROM tasks
			 WHERE firm_id = :firmId AND workflow_instance_id = :instanceId AND status IN ( 'open', 'awaiting_approval' )
			 FOR SHARE",
			{
				firmId     : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				instanceId : { value : arguments.instanceId, cfsqltype : "cf_sql_bigint" }
			},
			{ returntype : "array" }
		);

		return val( rows[ 1 ].n );
	}

	/** Ids of firms with something to escalate today. */
	array function firmsWithEscalations( required string today ){
		var found = [];

		for ( var row in queryExecute(
			"SELECT DISTINCT firm_id FROM tasks
			 WHERE status IN ( 'open', 'awaiting_approval' )
			   AND escalate_on IS NOT NULL AND escalate_on <= :today AND escalated_at IS NULL",
			{ today : { value : arguments.today, cfsqltype : "cf_sql_date" } },
			{ returntype : "array" }
		) ) {
			found.append( javacast( "long", row.firm_id ) );
		}

		return found;
	}

	/* ----------------------------------------------------------- internals */

	private struct function whereFor(
		required numeric firmId,
		required numeric viewerId,
		required struct filters,
		required string today
	){
		var walls  = variables.matters.wallFilter( arguments.viewerId );
		var sql    = "WHERE t.firm_id = :firmId " & walls.sql;
		var params = walls.params;
		var given  = arguments.filters;

		params[ "firmId" ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };

		if ( structKeyExists( given, "matterId" ) ) {
			sql &= " AND t.matter_id = :matterId";
			params[ "matterId" ] = { value : given.matterId, cfsqltype : "cf_sql_bigint" };
		}

		if ( structKeyExists( given, "assignedUserId" ) ) {
			sql &= " AND EXISTS ( SELECT 1 FROM task_assignments au JOIN staff su ON su.id = au.staff_id AND su.firm_id = au.firm_id
			                      WHERE au.task_id = t.id AND au.firm_id = t.firm_id AND su.user_id = :assignedUserId )";
			params[ "assignedUserId" ] = { value : given.assignedUserId, cfsqltype : "cf_sql_bigint" };
		}

		if ( structKeyExists( given, "staffId" ) ) {
			sql &= " AND EXISTS ( SELECT 1 FROM task_assignments ast
			                      WHERE ast.task_id = t.id AND ast.firm_id = t.firm_id AND ast.staff_id = :assignedStaffId )";
			params[ "assignedStaffId" ] = { value : given.staffId, cfsqltype : "cf_sql_bigint" };
		}

		if ( structKeyExists( given, "status" ) && len( given.status ) ) {
			if ( given.status == "active" ) {
				sql &= " AND t.status IN ( 'open', 'awaiting_approval' )";
			} else {
				sql &= " AND t.status = :taskStatus";
				params[ "taskStatus" ] = { value : given.status, cfsqltype : "cf_sql_varchar" };
			}
		}

		if ( structKeyExists( given, "escalated" ) && given.escalated ) {
			sql &= " AND t.escalated_at IS NOT NULL";
		}

		if ( structKeyExists( given, "due" ) && len( given.due ) ) {
			params[ "today" ] = { value : arguments.today, cfsqltype : "cf_sql_date" };

			switch ( given.due ) {
				case "overdue":
					sql &= " AND t.due_on < :today";
					break;
				case "today":
					sql &= " AND t.due_on = :today";
					break;
				case "week":
					sql &= " AND t.due_on >= :today AND t.due_on <= :weekEnd";
					params[ "weekEnd" ] = { value : dateFormat( dateAdd( "d", 7, arguments.today ), "yyyy-mm-dd" ), cfsqltype : "cf_sql_date" };
					break;
				case "reminders":
					sql &= " AND t.remind_on <= :today";
					break;
			}
		}

		return { "sql" : sql, "params" : params };
	}

}
