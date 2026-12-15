/**
 * The links between rows of this module: dependencies between workflow
 * steps, and a task's assignments and dependencies. The services check that
 * both ends belong to the firm, the version or the matter; the composite keys
 * make sure of the firm again in the database.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	variables.TABLES = [ "workflow_dependencies", "task_assignments", "task_dependencies" ];

	/* -------------------------------------------------- step dependencies */

	/** `{ id, stepId, dependsOnStepId }` for every step of the version. */
	array function stepEdges( required numeric firmId, required numeric versionId ){
		var found = [];

		for ( var row in run(
			"
			SELECT d.id, d.step_id, d.depends_on_step_id
			FROM workflow_dependencies d
			JOIN workflow_steps s ON s.id = d.step_id AND s.firm_id = d.firm_id
			WHERE d.firm_id = :firmId AND s.workflow_version_id = :versionId
			ORDER BY d.id
			",
			arguments.firmId,
			{ versionId : arguments.versionId }
		) ) {
			found.append( {
				"id"              : javacast( "long", row.id ),
				"stepId"          : javacast( "long", row.step_id ),
				"dependsOnStepId" : javacast( "long", row.depends_on_step_id )
			} );
		}

		return found;
	}

	/** @throws Workflow.DependencyExists */
	numeric function addStepEdge( required numeric firmId, required numeric stepId, required numeric dependsOnStepId ){
		return insertRow(
			"workflow_dependencies",
			{
				"firm_id"            : arguments.firmId,
				"step_id"            : arguments.stepId,
				"depends_on_step_id" : arguments.dependsOnStepId,
				"created_at"         : { value : now(), cfsqltype : "cf_sql_timestamp" }
			},
			"Workflow.DependencyExists",
			"That step already waits for that one.",
			"dependsOnStepId"
		);
	}

	/* ------------------------------------------------------- assignments */

	/** Assignments of these tasks, with staff names and their user ids. */
	array function assignmentsFor( required numeric firmId, required array taskIds ){
		if ( arguments.taskIds.isEmpty() ) {
			return [];
		}

		var found = [];

		for ( var row in run(
			"
			SELECT a.id, a.task_id, a.staff_id, a.role, s.first_name, s.last_name, s.preferred_name, s.user_id
			FROM task_assignments a
			JOIN staff s ON s.id = a.staff_id AND s.firm_id = a.firm_id
			WHERE a.firm_id = :firmId AND a.task_id IN ( :taskIds )
			ORDER BY a.id
			",
			arguments.firmId,
			{ taskIds : { value : arguments.taskIds.toList(), cfsqltype : "cf_sql_bigint", list : true } }
		) ) {
			var preferred = textOf( row, "preferred_name" );

			found.append( {
				"id"      : javacast( "long", row.id ),
				"taskId"  : javacast( "long", row.task_id ),
				"staffId" : javacast( "long", row.staff_id ),
				"role"    : row.role,
				"name"    : trim( ( len( preferred ) ? preferred : row.first_name ) & " " & row.last_name ),
				"userId"  : len( textOf( row, "user_id" ) ) ? javacast( "long", row.user_id ) : ""
			} );
		}

		return found;
	}

	/** @throws Tasks.AssignmentExists */
	numeric function addAssignment( required numeric firmId, required numeric taskId, required numeric staffId, required string role ){
		return insertRow(
			"task_assignments",
			{
				"firm_id"    : arguments.firmId,
				"task_id"    : arguments.taskId,
				"staff_id"   : arguments.staffId,
				"role"       : arguments.role,
				"created_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
			},
			"Tasks.AssignmentExists",
			"That person already has that role on this task.",
			"staffId"
		);
	}

	/** Add it unless it is there already (escalation may run twice). */
	function ensureAssignment( required numeric firmId, required numeric taskId, required numeric staffId, required string role ){
		run(
			"
			INSERT INTO task_assignments ( firm_id, task_id, staff_id, role, created_at )
			VALUES ( :firmId, :taskId, :staffId, :role, :createdAt )
			ON DUPLICATE KEY UPDATE id = id
			",
			arguments.firmId,
			{
				taskId    : arguments.taskId,
				staffId   : arguments.staffId,
				role      : { value : arguments.role, cfsqltype : "cf_sql_varchar" },
				createdAt : { value : now(), cfsqltype : "cf_sql_timestamp" }
			},
			false
		);

		return this;
	}

	/* -------------------------------------------------- task dependencies */

	/** `{ id, taskId, dependsOnTaskId }` among the tasks of one matter. */
	array function taskEdges( required numeric firmId, required numeric matterId ){
		var found = [];

		for ( var row in run(
			"
			SELECT d.id, d.task_id, d.depends_on_task_id
			FROM task_dependencies d
			JOIN tasks t ON t.id = d.task_id AND t.firm_id = d.firm_id
			WHERE d.firm_id = :firmId AND t.matter_id = :matterId
			ORDER BY d.id
			",
			arguments.firmId,
			{ matterId : arguments.matterId }
		) ) {
			found.append( {
				"id"              : javacast( "long", row.id ),
				"taskId"          : javacast( "long", row.task_id ),
				"dependsOnTaskId" : javacast( "long", row.depends_on_task_id )
			} );
		}

		return found;
	}

	/** @throws Tasks.DependencyExists */
	numeric function addTaskEdge( required numeric firmId, required numeric taskId, required numeric dependsOnTaskId ){
		return insertRow(
			"task_dependencies",
			{
				"firm_id"            : arguments.firmId,
				"task_id"            : arguments.taskId,
				"depends_on_task_id" : arguments.dependsOnTaskId,
				"created_at"         : { value : now(), cfsqltype : "cf_sql_timestamp" }
			},
			"Tasks.DependencyExists",
			"That task already waits for that one.",
			"dependsOnTaskId"
		);
	}

	/* ------------------------------------------------------------ common */

	/** The raw row, or {} when the firm has no such link. */
	struct function findLink( required string table, required numeric firmId, required numeric id ){
		if ( !variables.TABLES.find( arguments.table ) ) {
			throw( type = "Workflow.UnknownLink", message = "No link table called [#arguments.table#]." );
		}

		var rows = variables.query
			.from( arguments.table )
			.where( "firm_id", arguments.firmId )
			.where( "id", arguments.id )
			.get();

		return rows.isEmpty() ? {} : rows[ 1 ];
	}

	function deleteLink( required string table, required numeric firmId, required numeric id ){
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
	/** A staff member of this firm: { userId, status }, or {} when there is none. */
	struct function staffMember( required numeric firmId, required numeric staffId ){
		var rows = run(
			"SELECT user_id, status FROM staff WHERE id = :staffId AND firm_id = :firmId",
			arguments.firmId,
			{ staffId : arguments.staffId }
		);

		if ( rows.isEmpty() ) {
			return {};
		}

		var userId = textOf( rows[ 1 ], "user_id" );

		return { "userId" : len( userId ) ? val( userId ) : 0, "status" : rows[ 1 ].status };
	}

	private any function run( required string sql, required numeric firmId, required struct params, boolean returnRows = true ){
		var bound = {};

		for ( var key in arguments.params ) {
			bound[ key ] = isStruct( arguments.params[ key ] )
				? arguments.params[ key ]
				: { value : arguments.params[ key ], cfsqltype : "cf_sql_bigint" };
		}

		bound[ "firmId" ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };

		if ( !arguments.returnRows ) {
			queryExecute( arguments.sql, bound );
			return [];
		}

		return queryExecute( arguments.sql, bound, { returntype : "array" } );
	}

	private string function textOf( required struct row, required string column ){
		var raw = structKeyExists( arguments.row, arguments.column ) ? arguments.row[ arguments.column ] : "";

		if ( isNull( raw ) ) {
			return "";
		}

		return raw;
	}

}
