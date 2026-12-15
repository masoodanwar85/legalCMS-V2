/**
 * Tasks on matters: adding and changing them, who does and approves them,
 * what they wait for, their checklists, completing and approving them, and
 * escalating the ones left too long.
 *
 *     open ──complete──> done                    (no approval needed)
 *     open ──complete──> awaiting_approval ──approve──> done
 *                               └───reject (with a note)──> open
 *     done ──reopen──> open        open / awaiting_approval ──cancel──> cancelled
 *
 * A task cannot be completed while a task it waits for is unfinished, or
 * while its checklist has items left. Nobody approves a task they submitted.
 * Every task is on a matter, and every read or change needs that matter to
 * be visible to the user: behind a wall, a task does not exist.
 *
 * Task dates are the firm's own. A court or statutory deadline lives in the
 * calendar (B07), and nothing here moves one.
 */
component singleton {

	property name="tasks"     inject="TaskRepository@workflow";
	property name="checklist" inject="TaskChecklistRepository@workflow";
	property name="links"     inject="TaskLinkRepository@workflow";
	property name="runs"      inject="WorkflowRunService@workflow";
	property name="setup"     inject="WorkflowSetupService@workflow";
	property name="walls"     inject="MatterAccessService@matters";
	property name="parts"     inject="MatterPartsRepository@matters";
	property name="timeline"  inject="MatterEventRepository@matters";
	property name="staffRecords" inject="StaffRepository@core";
	property name="reader"    inject="ValueReader@clients";

	variables.ERROR        = "Tasks.InvalidTask";
	variables.STATE        = "Tasks.InvalidState";
	variables.STATUSES     = [ "open", "awaiting_approval", "done", "cancelled" ];
	variables.PRIORITIES   = [ "low", "normal", "high" ];
	variables.ASSIGN_ROLES = [ "assignee", "approver", "escalation" ];
	variables.UNFINISHED   = [ "open", "awaiting_approval" ];

	/* ----------------------------------------------------------------- reads */

	numeric function count( required numeric firmId, required struct user, struct filters = {}, string today = "" ){
		return variables.tasks.countSearch( arguments.firmId, val( arguments.user.id ), cleanFilters( arguments.firmId, arguments.user, arguments.filters ), dayOf( arguments.today ) );
	}

	/**
	 * Tasks the user may see, each with its assignees, whether it is waiting
	 * on another task, and how its dates stand today.
	 *
	 * @filters matterId, mine (true: assigned to the user), staffId, status
	 *          ("active", the default, or one status, or "all"), due
	 *          (overdue, today, week, reminders), escalated
	 */
	array function list(
		required numeric firmId,
		required struct user,
		struct filters = {},
		numeric limit  = 25,
		numeric offset = 0,
		string today   = ""
	){
		var day   = dayOf( arguments.today );
		var found = variables.tasks.search(
			arguments.firmId,
			val( arguments.user.id ),
			cleanFilters( arguments.firmId, arguments.user, arguments.filters ),
			day,
			arguments.limit,
			arguments.offset
		);

		return decorate( arguments.firmId, found, day );
	}

	/**
	 * One task with its assignees, dependencies (both ways), checklist and
	 * date state.
	 *
	 * @return {} when there is no such task or its matter is hidden from the user
	 */
	struct function get( required numeric firmId, required struct user, required numeric id, string today = "" ){
		var task = variables.tasks.findInFirm( arguments.firmId, arguments.id );

		if ( task.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, task.matterId ) ) {
			return {};
		}

		var shown  = decorate( arguments.firmId, [ task ], dayOf( arguments.today ) )[ 1 ];
		var titles = {};

		for ( var other in variables.tasks.forMatter( arguments.firmId, task.matterId ) ) {
			titles[ toString( other.id ) ] = { "title" : other.title, "status" : other.status };
		}

		shown[ "waitsFor" ]  = [];
		shown[ "neededBy" ]  = [];

		for ( var edge in variables.links.taskEdges( arguments.firmId, task.matterId ) ) {
			if ( edge.taskId == task.id ) {
				shown.waitsFor.append( {
					"id"     : edge.id,
					"taskId" : edge.dependsOnTaskId,
					"title"  : titles[ toString( edge.dependsOnTaskId ) ].title,
					"status" : titles[ toString( edge.dependsOnTaskId ) ].status
				} );
			}
			if ( edge.dependsOnTaskId == task.id ) {
				shown.neededBy.append( {
					"id"     : edge.id,
					"taskId" : edge.taskId,
					"title"  : titles[ toString( edge.taskId ) ].title,
					"status" : titles[ toString( edge.taskId ) ].status
				} );
			}
		}

		shown[ "checklist" ] = variables.checklist.forTask( arguments.firmId, task.id );

		var matter = variables.tasks.matterOf( arguments.firmId, task.matterId );

		shown[ "matterNumber" ] = matter.isEmpty() ? "" : matter.matterNumber;
		shown[ "matterTitle" ]  = matter.isEmpty() ? "" : matter.title;

		return shown;
	}

	/* ---------------------------------------------------------------- writes */

	/**
	 * A task added by hand.
	 *
	 * @input matterId, title, and optionally description, priority, dueOn,
	 *        remindOn, escalateOn, needsApproval, assigneeStaffId
	 */
	struct function create( required numeric firmId, required struct user, required struct input ){
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );

		if ( matterId == 0 ) {
			throw( type = variables.ERROR, message = "This field is required.", extendedInfo = "matterId" );
		}

		variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		if ( variables.tasks.matterOf( arguments.firmId, matterId ).status == "closed" ) {
			throw( type = variables.ERROR, message = "This matter is closed. Reopen it to add a task.", extendedInfo = "matterId" );
		}

		var data     = cleanTask( arguments.input, true );
		var assignee = reader.readId( reader.valueOf( arguments.input, "assigneeStaffId" ), "assigneeStaffId", variables.ERROR );

		if ( assignee > 0 && !staffMayWorkOn( arguments.firmId, assignee, matterId ) ) {
			throw( type = variables.ERROR, message = "Choose an active staff member who can see this matter.", extendedInfo = "assigneeStaffId" );
		}

		data[ "matterId" ]  = matterId;
		data[ "status" ]    = "open";
		data[ "sortOrder" ] = variables.tasks.forMatter( arguments.firmId, matterId ).len() + 1;

		var made = {};

		transaction {
			made = variables.tasks.insert( arguments.firmId, data );

			if ( assignee > 0 ) {
				variables.links.addAssignment( arguments.firmId, made.id, assignee, "assignee" );
			}

			note( arguments.firmId, arguments.user, matterId, "Task added: #made.title#" );
		}

		return get( arguments.firmId, arguments.user, made.id );
	}

	/** Change its title, description, priority, dates or whether it needs approval. */
	struct function update( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var task = requireTask( arguments.firmId, arguments.user, arguments.id );
		var data = cleanTask( arguments.input, false );

		if ( task.status != "open" ) {
			throw(
				type         = variables.STATE,
				message      = task.status == "awaiting_approval"
					? "This task is waiting for approval. Send it back before changing it."
					: "A finished task cannot be changed. Reopen it first.",
				extendedInfo = "status"
			);
		}

		// A new escalation date may escalate again.
		if ( structKeyExists( data, "escalateOn" ) && data.escalateOn != task.escalateOn ) {
			data[ "escalatedAt" ] = "";
		}

		variables.tasks.updateInFirm( arguments.firmId, task.id, arguments.version, data );

		if ( structKeyExists( data, "dueOn" ) && data.dueOn != task.dueOn ) {
			note( arguments.firmId, arguments.user, task.matterId, "Task due date changed: #task.title#", "#len( task.dueOn ) ? task.dueOn : '(none)'# to #len( data.dueOn ) ? data.dueOn : '(none)'#" );
		}

		return get( arguments.firmId, arguments.user, task.id );
	}

	/**
	 * Done, or sent for approval when it needs one.
	 *
	 * @throws Tasks.InvalidState when it is not open, waits on another task,
	 *         or has checklist items left
	 */
	struct function complete( required numeric firmId, required struct user, required numeric id, required numeric version ){
		var task = requireTask( arguments.firmId, arguments.user, arguments.id );

		if ( task.status != "open" ) {
			throw( type = variables.STATE, message = "Only an open task can be completed.", extendedInfo = "status" );
		}

		var waiting = unfinishedPrerequisites( arguments.firmId, task );

		if ( !waiting.isEmpty() ) {
			throw( type = variables.STATE, message = "This task waits for: #waiting.toList( '; ' )#.", extendedInfo = "status" );
		}

		for ( var item in variables.checklist.forTask( arguments.firmId, task.id ) ) {
			if ( !item.isDone ) {
				throw( type = variables.STATE, message = "Tick off the checklist first: #item.label#.", extendedInfo = "checklist" );
			}
		}

		transaction {
			if ( task.needsApproval ) {
				variables.tasks.updateInFirm(
					arguments.firmId,
					task.id,
					arguments.version,
					{
						status            : "awaiting_approval",
						submittedByUserId : val( arguments.user.id ),
						completedBy       : left( arguments.user.name, 150 ),
						approvalNote      : ""
					}
				);
				note( arguments.firmId, arguments.user, task.matterId, "Task sent for approval: #task.title#" );
			} else {
				variables.tasks.updateInFirm(
					arguments.firmId,
					task.id,
					arguments.version,
					{ status : "done", completedAt : now(), completedBy : left( arguments.user.name, 150 ) }
				);
				note( arguments.firmId, arguments.user, task.matterId, "Task done: #task.title#" );
				refreshInstance( arguments.firmId, task );
			}
		}

		return get( arguments.firmId, arguments.user, task.id );
	}

	/**
	 * Approve a task waiting for approval. Whoever sent it for approval cannot.
	 *
	 * @input note?
	 */
	struct function approve( required numeric firmId, required struct user, required numeric id, required numeric version, struct input = {} ){
		var task = requireAwaiting( arguments.firmId, arguments.user, arguments.id );
		var why  = reader.readText( reader.valueOf( arguments.input, "note" ), "note", 1000, variables.ERROR );

		if ( len( task.submittedByUserId ) && task.submittedByUserId == val( arguments.user.id ) ) {
			throw(
				type         = variables.STATE,
				message      = "Someone other than the person who sent it for approval must approve it.",
				extendedInfo = "status"
			);
		}

		transaction {
			variables.tasks.updateInFirm(
				arguments.firmId,
				task.id,
				arguments.version,
				{
					status       : "done",
					completedAt  : now(),
					approvedBy   : left( arguments.user.name, 150 ),
					approvalNote : why
				}
			);
			note( arguments.firmId, arguments.user, task.matterId, "Task approved: #task.title#", why );
			refreshInstance( arguments.firmId, task );
		}

		return get( arguments.firmId, arguments.user, task.id );
	}

	/** Send it back to open, with a note saying why. @input note */
	struct function reject( required numeric firmId, required struct user, required numeric id, required numeric version, struct input = {} ){
		var task = requireAwaiting( arguments.firmId, arguments.user, arguments.id );
		var why  = reader.readText( reader.valueOf( arguments.input, "note" ), "note", 1000, variables.ERROR, true );

		transaction {
			variables.tasks.updateInFirm(
				arguments.firmId,
				task.id,
				arguments.version,
				{ status : "open", approvalNote : why, submittedByUserId : 0, completedBy : "" }
			);
			note( arguments.firmId, arguments.user, task.matterId, "Task sent back: #task.title#", why );
		}

		return get( arguments.firmId, arguments.user, task.id );
	}

	struct function reopen( required numeric firmId, required struct user, required numeric id, required numeric version ){
		var task = requireTask( arguments.firmId, arguments.user, arguments.id );

		if ( !arrayFind( [ "done", "cancelled" ], task.status ) ) {
			throw( type = variables.STATE, message = "Only a finished or cancelled task can be reopened.", extendedInfo = "status" );
		}

		if ( len( task.workflowInstanceId ) && variables.runs.isCancelled( arguments.firmId, task.workflowInstanceId ) ) {
			throw( type = variables.STATE, message = "This task's workflow was cancelled, so the task cannot be reopened. Add a new task instead.", extendedInfo = "status" );
		}

		transaction {
			variables.tasks.updateInFirm(
				arguments.firmId,
				task.id,
				arguments.version,
				{ status : "open", completedAt : "", completedBy : "", approvedBy : "", submittedByUserId : 0 }
			);
			note( arguments.firmId, arguments.user, task.matterId, "Task reopened: #task.title#" );
			refreshInstance( arguments.firmId, task );
		}

		return get( arguments.firmId, arguments.user, task.id );
	}

	struct function cancel( required numeric firmId, required struct user, required numeric id, required numeric version ){
		var task = requireTask( arguments.firmId, arguments.user, arguments.id );

		if ( !variables.UNFINISHED.find( task.status ) ) {
			throw( type = variables.STATE, message = "Only an unfinished task can be cancelled.", extendedInfo = "status" );
		}

		transaction {
			variables.tasks.updateInFirm( arguments.firmId, task.id, arguments.version, { status : "cancelled" } );
			note( arguments.firmId, arguments.user, task.matterId, "Task cancelled: #task.title#" );
			refreshInstance( arguments.firmId, task );
		}

		return get( arguments.firmId, arguments.user, task.id );
	}

	/* ------------------------------------------------------- assignments */

	/** @return the task's id, its matter visible to the user, or 0 */
	numeric function assignmentTask( required numeric firmId, required struct user, required numeric id ){
		return linkTask( "task_assignments", arguments.firmId, arguments.user, arguments.id );
	}

	/** @input taskId, staffId, role? (assignee, the default, or approver) */
	struct function assign( required numeric firmId, required struct user, required struct input ){
		var task    = requireTask( arguments.firmId, arguments.user, reader.readId( reader.valueOf( arguments.input, "taskId" ), "taskId", variables.ERROR ) );
		var staffId = reader.readId( reader.valueOf( arguments.input, "staffId" ), "staffId", variables.ERROR );
		var role    = reader.readChoice( reader.valueOf( arguments.input, "role", "assignee" ), [ "assignee", "approver" ], "role", variables.ERROR );

		if ( !variables.UNFINISHED.find( task.status ) ) {
			throw( type = variables.STATE, message = "A finished task cannot be changed. Reopen it first.", extendedInfo = "status" );
		}

		if ( staffId == 0 || !staffMayWorkOn( arguments.firmId, staffId, task.matterId ) ) {
			throw( type = variables.ERROR, message = "Choose an active staff member who can see this matter.", extendedInfo = "staffId" );
		}

		variables.links.addAssignment( arguments.firmId, task.id, staffId, role );

		return get( arguments.firmId, arguments.user, task.id );
	}

	function unassign( required numeric firmId, required struct user, required numeric id ){
		if ( assignmentTask( arguments.firmId, arguments.user, arguments.id ) > 0 ) {
			variables.links.deleteLink( "task_assignments", arguments.firmId, arguments.id );
		}

		return this;
	}

	/* ------------------------------------------------------ dependencies */

	numeric function dependencyTask( required numeric firmId, required struct user, required numeric id ){
		return linkTask( "task_dependencies", arguments.firmId, arguments.user, arguments.id );
	}

	/**
	 * Make one task wait for another on the same matter.
	 *
	 * @input taskId, dependsOnTaskId
	 * @throws Tasks.CircularDependency when it would close a loop
	 */
	struct function addDependency( required numeric firmId, required struct user, required struct input ){
		var task    = requireOpen( requireTask( arguments.firmId, arguments.user, reader.readId( reader.valueOf( arguments.input, "taskId" ), "taskId", variables.ERROR ) ) );
		var otherId = reader.readId( reader.valueOf( arguments.input, "dependsOnTaskId" ), "dependsOnTaskId", variables.ERROR );
		var other   = otherId > 0 ? variables.tasks.findInFirm( arguments.firmId, otherId ) : {};

		if ( other.isEmpty() || other.matterId != task.matterId ) {
			throw( type = variables.ERROR, message = "Choose another task on the same matter.", extendedInfo = "dependsOnTaskId" );
		}

		var edges = [];

		for ( var edge in variables.links.taskEdges( arguments.firmId, task.matterId ) ) {
			edges.append( { "from" : edge.taskId, "to" : edge.dependsOnTaskId } );
		}

		if ( other.id == task.id || variables.setup.reaches( edges, other.id, task.id ) ) {
			throw(
				type         = "Tasks.CircularDependency",
				message      = "That would make the tasks wait for each other in a loop.",
				extendedInfo = "dependsOnTaskId"
			);
		}

		variables.links.addTaskEdge( arguments.firmId, task.id, other.id );

		return get( arguments.firmId, arguments.user, task.id );
	}

	function removeDependency( required numeric firmId, required struct user, required numeric id ){
		var taskId = dependencyTask( arguments.firmId, arguments.user, arguments.id );

		if ( taskId > 0 ) {
			requireOpen( variables.tasks.findInFirm( arguments.firmId, taskId ) );
			variables.links.deleteLink( "task_dependencies", arguments.firmId, arguments.id );
		}

		return this;
	}

	/* --------------------------------------------------------- checklists */

	/** The item, if its task's matter is visible to the user, else {}. */
	struct function getItem( required numeric firmId, required struct user, required numeric id ){
		var item = variables.checklist.findInFirm( arguments.firmId, arguments.id );

		if ( item.isEmpty() ) {
			return {};
		}

		var task = variables.tasks.findInFirm( arguments.firmId, item.taskId );

		return !task.isEmpty() && variables.walls.canSee( arguments.firmId, arguments.user, task.matterId ) ? item : {};
	}

	/** @input taskId, label */
	struct function addItem( required numeric firmId, required struct user, required struct input ){
		var task  = requireOpen( requireTask( arguments.firmId, arguments.user, reader.readId( reader.valueOf( arguments.input, "taskId" ), "taskId", variables.ERROR ) ) );
		var label = reader.readText( reader.valueOf( arguments.input, "label" ), "label", 255, variables.ERROR, true );

		return variables.checklist.insert(
			arguments.firmId,
			{ taskId : task.id, label : label, sortOrder : variables.checklist.forTask( arguments.firmId, task.id ).len() + 1 }
		);
	}

	/** @input label?, isDone? */
	struct function updateItem( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var item = getItem( arguments.firmId, arguments.user, arguments.id );
		var data = {};

		if ( item.isEmpty() ) {
			throw( type = "Tasks.NotFound", message = "No such checklist item." );
		}

		requireOpen( variables.tasks.findInFirm( arguments.firmId, item.taskId ) );

		if ( structKeyExists( arguments.input, "label" ) ) {
			data[ "label" ] = reader.readText( arguments.input.label, "label", 255, variables.ERROR, true );
		}

		if ( structKeyExists( arguments.input, "isDone" ) ) {
			var ticked = isBoolean( arguments.input.isDone ) && arguments.input.isDone;

			data[ "isDone" ] = ticked;
			data[ "doneAt" ] = ticked ? now() : "";
			data[ "doneBy" ] = ticked ? left( arguments.user.name, 150 ) : "";
		}

		return variables.checklist.updateInFirm( arguments.firmId, item.id, arguments.version, data );
	}

	function removeItem( required numeric firmId, required struct user, required numeric id ){
		var item = getItem( arguments.firmId, arguments.user, arguments.id );

		if ( !item.isEmpty() ) {
			requireOpen( variables.tasks.findInFirm( arguments.firmId, item.taskId ) );
			variables.checklist.deleteInFirm( arguments.firmId, item.id );
		}

		return this;
	}

	/* --------------------------------------------------------- escalation */

	/**
	 * Escalate every firm's open tasks whose escalation date has come. Run
	 * each morning by the module's scheduler.
	 *
	 * @return how many tasks were escalated
	 */
	numeric function runEscalations( required date asOf ){
		var today = dateFormat( arguments.asOf, "yyyy-mm-dd" );
		var total = 0;

		for ( var firmId in variables.tasks.firmsWithEscalations( today ) ) {
			total += escalateDue( firmId, today );
		}

		return total;
	}

	/**
	 * Escalate one firm's due tasks: each is marked once, the matter's
	 * supervisors (or, if it has none, its responsible person) are added to it
	 * as escalation contacts, and the matter's timeline says so. Running it
	 * twice escalates nothing twice.
	 *
	 * @return how many tasks were escalated
	 */
	numeric function escalateDue( required numeric firmId, required string today ){
		var escalated = 0;

		for ( var task in variables.tasks.dueForEscalation( arguments.firmId, arguments.today ) ) {
			transaction {
				if ( variables.tasks.claimEscalation( arguments.firmId, task.id, arguments.today ) ) {
					escalateOne( arguments.firmId, task );
					escalated++;
				}
			}
		}

		return escalated;
	}

	/* ----------------------------------------------------------- internals */

	/** Add the matter's supervisors (else its responsible person) and say so on the timeline. */
	private function escalateOne( required numeric firmId, required struct task ){
		var team = [];

		// Only people still working here who can see the matter.
		for ( var member in variables.parts.teamFor( arguments.firmId, arguments.task.matterId ) ) {
			if ( staffMayWorkOn( arguments.firmId, member.staffId, arguments.task.matterId ) ) {
				team.append( member );
			}
		}

		var targets = team.filter( ( member ) => member.role == "supervisor" );

		if ( targets.isEmpty() ) {
			targets = team.filter( ( member ) => member.role == "responsible" );
		}

		var names = [];

		for ( var target in targets ) {
			variables.links.ensureAssignment( arguments.firmId, arguments.task.id, target.staffId, "escalation" );
			names.append( target.name );
		}

		variables.timeline.add(
			arguments.firmId,
			arguments.task.matterId,
			"task",
			"Task escalated: #arguments.task.title#",
			names.isEmpty() ? "Nobody on the matter is responsible or supervising." : "Escalated to #names.toList( ', ' )#.",
			0,
			"System"
		);
	}

	/** The day given, or today. */
	private string function dayOf( required string given ){
		return len( arguments.given ) ? arguments.given : dateFormat( now(), "yyyy-mm-dd" );
	}

	/** The task, if it exists and its matter is visible. @throws Tasks.NotFound */
	private struct function requireTask( required numeric firmId, required struct user, required numeric id ){
		var task = arguments.id > 0 ? variables.tasks.findInFirm( arguments.firmId, arguments.id ) : {};

		if ( task.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, task.matterId ) ) {
			throw( type = "Tasks.NotFound", message = "No such task." );
		}

		return task;
	}

	/** Checklists and dependencies change only while a task is open. */
	private struct function requireOpen( required struct task ){
		if ( arguments.task.status != "open" ) {
			throw( type = variables.STATE, message = "Only an open task can be changed. Reopen it, or send it back, first.", extendedInfo = "status" );
		}

		return arguments.task;
	}

	/**
	 * Whether a staff member may be put on a task on this matter: active, and
	 * not walled out of the matter. Staff with no sign-in see nothing anyway.
	 */
	boolean function staffMayWorkOn( required numeric firmId, required numeric staffId, required numeric matterId ){
		var member = variables.links.staffMember( arguments.firmId, arguments.staffId );

		if ( member.isEmpty() || member.status != "active" ) {
			return false;
		}

		return member.userId == 0 || variables.walls.canSee( arguments.firmId, { "id" : member.userId }, arguments.matterId );
	}

	private struct function requireAwaiting( required numeric firmId, required struct user, required numeric id ){
		var task = requireTask( arguments.firmId, arguments.user, arguments.id );

		if ( task.status != "awaiting_approval" ) {
			throw( type = variables.STATE, message = "This task is not waiting for approval.", extendedInfo = "status" );
		}

		return task;
	}

	/** The task id behind a link row, if its matter is visible; else 0. */
	private numeric function linkTask( required string table, required numeric firmId, required struct user, required numeric id ){
		var row = variables.links.findLink( arguments.table, arguments.firmId, arguments.id );

		if ( row.isEmpty() ) {
			return 0;
		}

		var task = variables.tasks.findInFirm( arguments.firmId, val( row.task_id ) );

		return !task.isEmpty() && variables.walls.canSee( arguments.firmId, arguments.user, task.matterId ) ? task.id : 0;
	}

	/** Titles of the unfinished tasks this one waits for. */
	private array function unfinishedPrerequisites( required numeric firmId, required struct task ){
		var waiting = [];

		for ( var edge in variables.links.taskEdges( arguments.firmId, arguments.task.matterId ) ) {
			if ( edge.taskId == arguments.task.id ) {
				var other = variables.tasks.findInFirm( arguments.firmId, edge.dependsOnTaskId );

				if ( variables.UNFINISHED.find( other.status ) ) {
					waiting.append( other.title );
				}
			}
		}

		return waiting;
	}

	/** Assignees, `blocked`, and `dueState` (overdue, today, reminder, upcoming, none, finished). */
	private array function decorate( required numeric firmId, required array found, required string today ){
		var ids = [];

		for ( var task in arguments.found ) {
			ids.append( task.id );
		}

		var assignments = variables.links.assignmentsFor( arguments.firmId, ids );
		var blockedIds  = blockedAmong( arguments.firmId, arguments.found );

		for ( var shown in arguments.found ) {
			shown[ "assignments" ] = [];

			for ( var assignment in assignments ) {
				if ( assignment.taskId == shown.id ) {
					shown.assignments.append( assignment );
				}
			}

			shown[ "blocked" ]  = blockedIds.find( shown.id ) > 0;
			shown[ "dueState" ] = dueStateOf( shown, arguments.today );
		}

		return arguments.found;
	}

	/** Ids of these tasks that wait for an unfinished task. */
	private array function blockedAmong( required numeric firmId, required array found ){
		var blocked  = [];
		var byMatter = {};

		for ( var task in arguments.found ) {
			byMatter[ toString( task.matterId ) ] = true;
		}

		for ( var matterKey in byMatter ) {
			var statusOf = {};

			for ( var other in variables.tasks.forMatter( arguments.firmId, val( matterKey ) ) ) {
				statusOf[ toString( other.id ) ] = other.status;
			}

			for ( var edge in variables.links.taskEdges( arguments.firmId, val( matterKey ) ) ) {
				if ( structKeyExists( statusOf, toString( edge.dependsOnTaskId ) )
					&& variables.UNFINISHED.find( statusOf[ toString( edge.dependsOnTaskId ) ] )
					&& !blocked.find( edge.taskId ) ) {
					blocked.append( edge.taskId );
				}
			}
		}

		return blocked;
	}

	private string function dueStateOf( required struct task, required string today ){
		if ( !variables.UNFINISHED.find( arguments.task.status ) ) {
			return "finished";
		}

		if ( len( arguments.task.dueOn ) && arguments.task.dueOn < arguments.today ) {
			return "overdue";
		}

		if ( arguments.task.dueOn == arguments.today ) {
			return "today";
		}

		if ( len( arguments.task.remindOn ) && arguments.task.remindOn <= arguments.today ) {
			return "reminder";
		}

		return len( arguments.task.dueOn ) ? "upcoming" : "none";
	}

	private struct function cleanFilters( required numeric firmId, required struct user, required struct filters ){
		var given  = arguments.filters;
		var clean  = { "status" : "active" };

		if ( structKeyExists( given, "matterId" ) && len( given.matterId ) ) {
			var matterId = reader.readId( given.matterId, "matterId", variables.ERROR );

			variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );
			clean[ "matterId" ] = matterId;
		}

		if ( structKeyExists( given, "mine" ) && isBoolean( given.mine ) && given.mine ) {
			clean[ "assignedUserId" ] = val( arguments.user.id );
		}

		if ( structKeyExists( given, "staffId" ) && len( given.staffId ) ) {
			clean[ "staffId" ] = reader.readId( given.staffId, "staffId", variables.ERROR );
		}

		if ( structKeyExists( given, "status" ) && len( given.status ) ) {
			clean[ "status" ] = given.status == "all"
				? ""
				: reader.readChoice( given.status, [ "active", "open", "awaiting_approval", "done", "cancelled" ], "status", variables.ERROR );
		}

		if ( structKeyExists( given, "due" ) && len( given.due ) ) {
			clean[ "due" ] = reader.readChoice( given.due, [ "overdue", "today", "week", "reminders" ], "due", variables.ERROR );
		}

		if ( structKeyExists( given, "escalated" ) && isBoolean( given.escalated ) && given.escalated ) {
			clean[ "escalated" ] = true;
		}

		return clean;
	}

	private struct function cleanTask( required struct input, required boolean isCreate ){
		var data  = {};
		var given = arguments.input;
		var error = variables.ERROR;

		if ( arguments.isCreate || structKeyExists( given, "title" ) ) {
			data[ "title" ] = reader.readText( reader.valueOf( given, "title" ), "title", 255, error, true );
		}

		if ( structKeyExists( given, "description" ) ) {
			data[ "description" ] = reader.readText( given.description, "description", 20000, error );
		}

		if ( structKeyExists( given, "priority" ) ) {
			data[ "priority" ] = reader.readChoice( given.priority, variables.PRIORITIES, "priority", error );
		}

		for ( var key in [ "dueOn", "remindOn", "escalateOn" ] ) {
			if ( structKeyExists( given, key ) ) {
				data[ key ] = reader.readDate( given[ key ], key, error );
			}
		}

		if ( structKeyExists( given, "needsApproval" ) ) {
			data[ "needsApproval" ] = isBoolean( given.needsApproval ) && given.needsApproval;
		}

		return data;
	}

	private function note(
		required numeric firmId,
		required struct user,
		required numeric matterId,
		required string summary,
		string body = ""
	){
		variables.timeline.add(
			arguments.firmId,
			arguments.matterId,
			"task",
			arguments.summary,
			arguments.body,
			val( arguments.user.id ),
			arguments.user.name
		);
	}

	private function refreshInstance( required numeric firmId, required struct task ){
		if ( len( arguments.task.workflowInstanceId ) ) {
			variables.runs.refreshStatus( arguments.firmId, arguments.task.workflowInstanceId );
		}
	}

}
