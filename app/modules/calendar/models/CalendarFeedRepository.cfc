/**
 * The reads behind the calendar: events and hearings between two days that
 * a viewer may see. (Deadlines come from DeadlineRepository.search.)
 *
 * An event with no matter is the firm's own and is shown to everyone with
 * the calendar permission; one on a matter follows that matter's walls. A
 * hearing is shown when the viewer can see every matter of its proceeding.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	property name="matters" inject="MatterRepository@matters";

	array function events(
		required numeric firmId,
		required numeric viewerId,
		required string fromDay,
		required string toDay,
		numeric matterId    = 0,
		numeric staffUserId = 0
	){
		var walls  = variables.matters.wallFilter( arguments.viewerId );
		var params = walls.params;
		var sql    = "
			SELECT e.*, m.matter_number, m.title AS matter_title
			FROM calendar_events e
			LEFT JOIN matters m ON m.id = e.matter_id AND m.firm_id = e.firm_id
			WHERE e.firm_id = :firmId
			  AND e.starts_on <= :toDay AND COALESCE( e.ends_on, e.starts_on ) >= :fromDay
			  AND ( e.matter_id IS NULL OR ( 1 = 1 #walls.sql# ) )";

		params[ "firmId" ]  = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };
		params[ "fromDay" ] = { value : arguments.fromDay, cfsqltype : "cf_sql_date" };
		params[ "toDay" ]   = { value : arguments.toDay, cfsqltype : "cf_sql_date" };

		if ( arguments.matterId > 0 ) {
			sql &= " AND e.matter_id = :matterId";
			params[ "matterId" ] = { value : arguments.matterId, cfsqltype : "cf_sql_bigint" };
		}

		if ( arguments.staffUserId > 0 ) {
			sql &= " AND EXISTS ( SELECT 1 FROM staff s WHERE s.id = e.staff_id AND s.firm_id = e.firm_id AND s.user_id = :staffUserId )";
			params[ "staffUserId" ] = { value : arguments.staffUserId, cfsqltype : "cf_sql_bigint" };
		}

		return queryExecute( sql & " ORDER BY e.starts_on, e.starts_time, e.id LIMIT 1000", params, { returntype : "array" } );
	}

	/**
	 * @unassignedForUserId Only listed hearings nobody active is appearing at,
	 *                      on matters this user is responsible for.
	 */
	array function hearings(
		required numeric firmId,
		required numeric viewerId,
		required string fromDay,
		required string toDay,
		numeric matterId            = 0,
		numeric staffUserId         = 0,
		numeric unassignedForUserId = 0
	){
		var walls  = variables.matters.wallFilter( arguments.viewerId );
		var params = walls.params;
		var sql    = "
			SELECT h.*, p.title AS proceeding_title, p.court_name, p.file_number
			FROM hearings h
			JOIN proceedings p ON p.id = h.proceeding_id AND p.firm_id = h.firm_id
			WHERE h.firm_id = :firmId
			  AND h.listed_on >= :fromDay AND h.listed_on <= :toDay
			  AND EXISTS ( SELECT 1 FROM matter_proceedings ma
			               WHERE ma.proceeding_id = h.proceeding_id AND ma.firm_id = h.firm_id )
			  AND NOT EXISTS ( SELECT 1 FROM matter_proceedings mp
			                   JOIN matters m ON m.id = mp.matter_id AND m.firm_id = mp.firm_id
			                   WHERE mp.proceeding_id = h.proceeding_id AND mp.firm_id = h.firm_id
			                     AND NOT ( 1 = 1 #walls.sql# ) )";

		params[ "firmId" ]  = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };
		params[ "fromDay" ] = { value : arguments.fromDay, cfsqltype : "cf_sql_date" };
		params[ "toDay" ]   = { value : arguments.toDay, cfsqltype : "cf_sql_date" };

		if ( arguments.matterId > 0 ) {
			sql &= " AND EXISTS ( SELECT 1 FROM matter_proceedings mm WHERE mm.proceeding_id = h.proceeding_id AND mm.firm_id = h.firm_id AND mm.matter_id = :matterId )";
			params[ "matterId" ] = { value : arguments.matterId, cfsqltype : "cf_sql_bigint" };
		}

		if ( arguments.staffUserId > 0 ) {
			sql &= " AND EXISTS ( SELECT 1 FROM staff s WHERE s.id = h.appearing_staff_id AND s.firm_id = h.firm_id AND s.user_id = :staffUserId )";
			params[ "staffUserId" ] = { value : arguments.staffUserId, cfsqltype : "cf_sql_bigint" };
		}

		if ( arguments.unassignedForUserId > 0 ) {
			sql &= " AND h.status = 'listed'
			         AND NOT EXISTS ( SELECT 1 FROM staff ap WHERE ap.id = h.appearing_staff_id AND ap.firm_id = h.firm_id AND ap.status = 'active' )
			         AND EXISTS ( SELECT 1 FROM matter_proceedings rp
			                      JOIN matters rm ON rm.id = rp.matter_id AND rm.firm_id = rp.firm_id
			                      JOIN staff ms ON ms.id = rm.responsible_staff_id AND ms.firm_id = rm.firm_id
			                      WHERE rp.proceeding_id = h.proceeding_id AND rp.firm_id = h.firm_id AND ms.user_id = :unassignedForUserId )";
			params[ "unassignedForUserId" ] = { value : arguments.unassignedForUserId, cfsqltype : "cf_sql_bigint" };
		}

		return queryExecute( sql & " ORDER BY h.listed_on, h.listed_time, h.id LIMIT 1000", params, { returntype : "array" } );
	}

}
