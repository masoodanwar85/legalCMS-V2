/** Legal deadlines of matters. See FirmRecordRepository. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	property name="matters" inject="MatterRepository@matters";

	variables.TABLE    = "deadlines";
	variables.ORDER_BY = [ "due_on", "due_time" ];
	variables.FIELDS   = [
		{ column : "matter_id",            key : "matterId",           type : "id" },
		{ column : "proceeding_id",        key : "proceedingId",       type : "id" },
		{ column : "kind",                 key : "kind",               type : "string" },
		{ column : "title",                key : "title",              type : "string" },
		{ column : "description",          key : "description",        type : "string" },
		{ column : "due_on",               key : "dueOn",              type : "date" },
		{ column : "due_time",             key : "dueTime",            type : "string" },
		{ column : "timezone",             key : "timezone",           type : "string" },
		{ column : "original_due_on",      key : "originalDueOn",      type : "date" },
		{ column : "source_type",          key : "sourceType",         type : "string" },
		{ column : "source_reference",     key : "sourceReference",    type : "string" },
		{ column : "remind_days_before",   key : "remindDaysBefore",   type : "int" },
		{ column : "responsible_staff_id", key : "responsibleStaffId", type : "id" },
		{ column : "status",               key : "status",             type : "string" },
		{ column : "date_set_by_user_id",  key : "dateSetByUserId",    type : "id" },
		{ column : "verified_by_user_id",  key : "verifiedByUserId",   type : "id" },
		{ column : "verified_by",          key : "verifiedBy",         type : "string" },
		{ column : "verified_at",          key : "verifiedAt",         type : "datetime" },
		{ column : "completed_at",         key : "completedAt",        type : "datetime" },
		{ column : "completed_by",         key : "completedBy",        type : "string" },
		{ column : "closed_reason",        key : "closedReason",       type : "string" }
	];

	/**
	 * A page of deadlines this viewer may see, each with its matter's number
	 * and title.
	 *
	 * @filters matterId, proceedingId, status (open, met, vacated; "" for all),
	 *          due (overdue, week, month, reminders), unverified (true),
	 *          responsibleUserId, unassignedForUserId (nobody active is
	 *          responsible, on matters this user is responsible for), from, to (`yyyy-mm-dd`, inclusive)
	 */
	array function search(
		required numeric firmId,
		required numeric viewerId,
		required struct filters,
		required string today,
		numeric limit  = 25,
		numeric offset = 0
	){
		var where  = whereFor( arguments.firmId, arguments.viewerId, arguments.filters, arguments.today );
		var params = where.params;
		var found  = [];

		params[ "pageLimit" ]  = { value : arguments.limit, cfsqltype : "cf_sql_integer" };
		params[ "pageOffset" ] = { value : arguments.offset, cfsqltype : "cf_sql_integer" };

		for ( var row in queryExecute(
			"SELECT d.*, m.matter_number, m.title AS matter_title
			 FROM deadlines d JOIN matters m ON m.id = d.matter_id AND m.firm_id = d.firm_id
			 #where.sql#
			 ORDER BY d.due_on, d.due_time, d.id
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

	numeric function countSearch( required numeric firmId, required numeric viewerId, required struct filters, required string today ){
		var where = whereFor( arguments.firmId, arguments.viewerId, arguments.filters, arguments.today );

		return val( queryExecute(
			"SELECT COUNT(*) AS n FROM deadlines d JOIN matters m ON m.id = d.matter_id AND m.firm_id = d.firm_id #where.sql#",
			where.params,
			{ returntype : "array" }
		)[ 1 ].n );
	}

	array function forMatter( required numeric firmId, required numeric matterId ){
		return listForFirm( arguments.firmId, 0, 0, { "matter_id" : arguments.matterId } );
	}

	/** The matter a deadline belongs to, for its heading. Empty when there is none. */
	struct function matterOf( required numeric firmId, required numeric matterId ){
		return variables.matters.findInFirm( arguments.firmId, arguments.matterId );
	}

	/**
	 * Open deadlines of this firm whose reminder window has begun by this
	 * local day, overdue ones included, each with its matter's number and
	 * title. The same test as the `reminders` filter.
	 */
	array function dueReminders( required numeric firmId, required string today ){
		var found = [];

		for ( var row in queryExecute(
			"SELECT d.*, m.matter_number, m.title AS matter_title
			 FROM deadlines d JOIN matters m ON m.id = d.matter_id AND m.firm_id = d.firm_id
			 WHERE d.firm_id = :firmId AND d.status = 'open' AND d.remind_days_before IS NOT NULL
			   AND DATE_SUB( d.due_on, INTERVAL d.remind_days_before DAY ) <= :today
			 ORDER BY d.due_on, d.due_time, d.id",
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

	/* ----------------------------------------------------------- internals */

	private struct function whereFor(
		required numeric firmId,
		required numeric viewerId,
		required struct filters,
		required string today
	){
		var walls  = variables.matters.wallFilter( arguments.viewerId );
		var sql    = "WHERE d.firm_id = :firmId " & walls.sql;
		var params = walls.params;
		var given  = arguments.filters;

		params[ "firmId" ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };

		if ( structKeyExists( given, "matterId" ) ) {
			sql &= " AND d.matter_id = :matterId";
			params[ "matterId" ] = { value : given.matterId, cfsqltype : "cf_sql_bigint" };
		}

		if ( structKeyExists( given, "proceedingId" ) ) {
			sql &= " AND d.proceeding_id = :proceedingId";
			params[ "proceedingId" ] = { value : given.proceedingId, cfsqltype : "cf_sql_bigint" };
		}

		if ( structKeyExists( given, "notVacated" ) ) {
			sql &= " AND d.status <> 'vacated'";
		}

		if ( structKeyExists( given, "status" ) && len( given.status ) ) {
			sql &= " AND d.status = :deadlineStatus";
			params[ "deadlineStatus" ] = { value : given.status, cfsqltype : "cf_sql_varchar" };
		}

		if ( structKeyExists( given, "unverified" ) && given.unverified ) {
			sql &= " AND d.verified_at IS NULL";
		}

		if ( structKeyExists( given, "responsibleUserId" ) ) {
			sql &= " AND EXISTS ( SELECT 1 FROM staff rs WHERE rs.id = d.responsible_staff_id AND rs.firm_id = d.firm_id AND rs.user_id = :responsibleUserId )";
			params[ "responsibleUserId" ] = { value : given.responsibleUserId, cfsqltype : "cf_sql_bigint" };
		}

		// Somebody who has left cannot do it either.
		if ( structKeyExists( given, "unassignedForUserId" ) ) {
			sql &= " AND NOT EXISTS ( SELECT 1 FROM staff ra WHERE ra.id = d.responsible_staff_id AND ra.firm_id = d.firm_id AND ra.status = 'active' )
			         AND EXISTS ( SELECT 1 FROM staff ms WHERE ms.id = m.responsible_staff_id AND ms.firm_id = m.firm_id AND ms.user_id = :unassignedForUserId )";
			params[ "unassignedForUserId" ] = { value : given.unassignedForUserId, cfsqltype : "cf_sql_bigint" };
		}

		if ( structKeyExists( given, "from" ) ) {
			sql &= " AND d.due_on >= :fromDay";
			params[ "fromDay" ] = { value : given.from, cfsqltype : "cf_sql_date" };
		}

		if ( structKeyExists( given, "to" ) ) {
			sql &= " AND d.due_on <= :toDay";
			params[ "toDay" ] = { value : given.to, cfsqltype : "cf_sql_date" };
		}

		if ( structKeyExists( given, "due" ) && len( given.due ) ) {
			params[ "today" ] = { value : arguments.today, cfsqltype : "cf_sql_date" };

			switch ( given.due ) {
				case "overdue":
					sql &= " AND d.status = 'open' AND d.due_on < :today";
					break;
				case "week":
					sql &= " AND d.due_on >= :today AND d.due_on <= :rangeEnd";
					params[ "rangeEnd" ] = { value : dateFormat( dateAdd( "d", 7, arguments.today ), "yyyy-mm-dd" ), cfsqltype : "cf_sql_date" };
					break;
				case "month":
					sql &= " AND d.due_on >= :today AND d.due_on <= :rangeEnd";
					params[ "rangeEnd" ] = { value : dateFormat( dateAdd( "d", 31, arguments.today ), "yyyy-mm-dd" ), cfsqltype : "cf_sql_date" };
					break;
				case "reminders":
					sql &= " AND d.status = 'open' AND d.remind_days_before IS NOT NULL
					         AND DATE_SUB( d.due_on, INTERVAL d.remind_days_before DAY ) <= :today";
					break;
			}
		}

		return { "sql" : sql, "params" : params };
	}

}
