/**
 * Starting a workflow on a matter, and following it.
 *
 * Starting copies the published version's steps into tasks: each gets its
 * dates from the start day, its assignees from the matter's team by role,
 * and its checklist. A step whose condition does not match the matter's
 * custom field is left out, and whatever waited for it waits for what it
 * waited for instead. The instance stays pinned to that version.
 */
component singleton {

	property name="templates" inject="WorkflowTemplateRepository@workflow";
	property name="versions"  inject="WorkflowVersionRepository@workflow";
	property name="stages"    inject="WorkflowStageRepository@workflow";
	property name="steps"     inject="WorkflowStepRepository@workflow";
	property name="instances" inject="WorkflowInstanceRepository@workflow";
	property name="tasks"     inject="TaskRepository@workflow";
	property name="checklist" inject="TaskChecklistRepository@workflow";
	property name="links"     inject="TaskLinkRepository@workflow";
	property name="setup"     inject="WorkflowSetupService@workflow";
	property name="walls"     inject="MatterAccessService@matters";
	property name="matters"   inject="MatterService@matters";
	property name="timeline"  inject="MatterEventRepository@matters";
	property name="reader"    inject="ValueReader@clients";

	variables.ERROR = "Workflow.InvalidStart";

	/** The workflows on a matter, newest first, each with its name and progress. */
	array function listForMatter( required numeric firmId, required struct user, required numeric matterId ){
		variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		var shown = [];

		for ( var instance in variables.instances.forMatter( arguments.firmId, arguments.matterId ) ) {
			shown.prepend( describe( arguments.firmId, instance ) );
		}

		return shown;
	}

	/** @return {} when there is no such instance or its matter is hidden from the user */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var instance = variables.instances.findInFirm( arguments.firmId, arguments.id );

		if ( instance.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, instance.matterId ) ) {
			return {};
		}

		return describe( arguments.firmId, instance );
	}

	/**
	 * @input matterId, templateId, startOn? (yyyy-mm-dd, default today)
	 * @user  `{ id, name }`
	 * @throws Matters.NotFound, Workflow.InvalidStart
	 */
	struct function start( required numeric firmId, required struct user, required struct input ){
		var error      = variables.ERROR;
		var matterId   = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", error );
		var templateId = reader.readId( reader.valueOf( arguments.input, "templateId" ), "templateId", error );

		if ( matterId == 0 ) {
			throw( type = error, message = "This field is required.", extendedInfo = "matterId" );
		}

		variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		var matter   = variables.matters.get( arguments.firmId, arguments.user, matterId );
		var template = templateId > 0 ? variables.templates.findInFirm( arguments.firmId, templateId ) : {};

		if ( template.isEmpty() || !template.isActive ) {
			throw( type = error, message = "Choose an active workflow of this firm.", extendedInfo = "templateId" );
		}

		if ( matter.status == "closed" ) {
			throw( type = error, message = "This matter is closed. Reopen it to start a workflow.", extendedInfo = "matterId" );
		}

		if ( len( template.matterTypeId ) && template.matterTypeId != val( matter.matterTypeId ) ) {
			throw( type = error, message = "This workflow is for another type of matter.", extendedInfo = "templateId" );
		}

		var version = variables.versions.publishedOf( arguments.firmId, template.id );

		if ( version.isEmpty() ) {
			throw( type = error, message = "This workflow has no published version yet.", extendedInfo = "templateId" );
		}

		var startOn = reader.readDate( reader.valueOf( arguments.input, "startOn" ), "startOn", error );

		if ( !len( startOn ) ) {
			startOn = dateFormat( now(), "yyyy-mm-dd" );
		}

		var instance = {};

		transaction {
			instance = variables.instances.insert(
				arguments.firmId,
				{
					matterId          : matterId,
					workflowVersionId : version.id,
					status            : "active",
					startedOn         : startOn,
					startedBy         : left( arguments.user.name, 150 )
				}
			);

			createTasks( arguments.firmId, matter, version.id, instance.id, startOn );

			variables.timeline.add(
				arguments.firmId,
				matterId,
				"workflow",
				"Workflow started: #template.name# (version #version.versionNumber#)",
				"",
				val( arguments.user.id ),
				arguments.user.name
			);
		}

		return get( arguments.firmId, arguments.user, instance.id );
	}

	/** Cancel the workflow and its unfinished tasks. Finished tasks stay done. */
	struct function cancel( required numeric firmId, required struct user, required numeric id, required numeric version ){
		var instance = get( arguments.firmId, arguments.user, arguments.id );

		if ( instance.isEmpty() ) {
			throw( type = "Workflow.NotFound", message = "No such workflow." );
		}

		if ( instance.status != "active" ) {
			throw( type = variables.ERROR, message = "Only a running workflow can be cancelled.", extendedInfo = "status" );
		}

		transaction {
			variables.instances.updateInFirm(
				arguments.firmId,
				instance.id,
				arguments.version,
				{ status : "cancelled", finishedAt : now() }
			);

			for ( var task in variables.tasks.forInstance( arguments.firmId, instance.id ) ) {
				if ( [ "open", "awaiting_approval" ].find( task.status ) ) {
					variables.tasks.updateInFirm( arguments.firmId, task.id, task.version, { status : "cancelled" } );
				}
			}

			variables.timeline.add(
				arguments.firmId,
				instance.matterId,
				"workflow",
				"Workflow cancelled: #instance.templateName#",
				"",
				val( arguments.user.id ),
				arguments.user.name
			);
		}

		return get( arguments.firmId, arguments.user, instance.id );
	}

	/**
	 * Mark the instance completed once none of its tasks is still open, or
	 * active again when one is reopened. Called by TaskService after a change.
	 */
	function refreshStatus( required numeric firmId, required numeric instanceId ){
		// Two people finishing the last two tasks at once must not both see
		// the other's task as open: lock the instance, then count with a
		// locking read.
		var locked = variables.instances.lockInFirm( arguments.firmId, arguments.instanceId );

		if ( locked.isEmpty() || locked.status == "cancelled" ) {
			return this;
		}

		var unfinished = variables.tasks.countUnfinished( arguments.firmId, arguments.instanceId );

		if ( unfinished == 0 && locked.status == "active" ) {
			var instance = variables.instances.findInFirm( arguments.firmId, arguments.instanceId );

			variables.instances.updateInFirm( arguments.firmId, arguments.instanceId, locked.version, { status : "completed", finishedAt : now() } );
			variables.timeline.add( arguments.firmId, locked.matterId, "workflow", "Workflow completed: #nameOf( arguments.firmId, instance )#" );
		} else if ( unfinished > 0 && locked.status == "completed" ) {
			variables.instances.updateInFirm( arguments.firmId, arguments.instanceId, locked.version, { status : "active", finishedAt : "" } );
		}

		return this;
	}

	boolean function isCancelled( required numeric firmId, required numeric instanceId ){
		var instance = variables.instances.findInFirm( arguments.firmId, arguments.instanceId );

		return !instance.isEmpty() && instance.status == "cancelled";
	}

	/* ----------------------------------------------------------- internals */

	private function createTasks(
		required numeric firmId,
		required struct matter,
		required numeric versionId,
		required numeric instanceId,
		required string startOn
	){
		var values = {};

		for ( var field in arguments.matter.customFields ) {
			values[ field.fieldKey ] = toString( field.value );
		}

		var stageNames = {};

		for ( var stage in variables.stages.forVersion( arguments.firmId, arguments.versionId ) ) {
			stageNames[ toString( stage.id ) ] = stage.name;
		}

		var allSteps = variables.steps.forVersion( arguments.firmId, arguments.versionId );
		var made     = {};
		var position = 0;

		for ( var step in allSteps ) {
			if ( !applies( step, values ) ) {
				continue;
			}

			position++;

			var dueOn = len( step.dueOffsetDays ) ? dateAdd( "d", step.dueOffsetDays, arguments.startOn ) : "";
			var task  = variables.tasks.insert(
				arguments.firmId,
				{
					matterId           : arguments.matter.id,
					workflowInstanceId : arguments.instanceId,
					workflowStepId     : step.id,
					stageName          : len( step.stageId ) && structKeyExists( stageNames, toString( step.stageId ) ) ? stageNames[ toString( step.stageId ) ] : "",
					title              : step.title,
					description        : step.description,
					status             : "open",
					priority           : "normal",
					dueOn              : isDate( dueOn ) ? dateFormat( dueOn, "yyyy-mm-dd" ) : "",
					remindOn           : isDate( dueOn ) && len( step.remindBeforeDays ) ? dateFormat( dateAdd( "d", -step.remindBeforeDays, dueOn ), "yyyy-mm-dd" ) : "",
					escalateOn         : isDate( dueOn ) && len( step.escalateAfterDays ) ? dateFormat( dateAdd( "d", step.escalateAfterDays, dueOn ), "yyyy-mm-dd" ) : "",
					needsApproval      : step.needsApproval,
					sortOrder          : position
				}
			);

			made[ toString( step.id ) ] = task.id;

			if ( len( step.assignRole ) ) {
				for ( var member in arguments.matter.team ) {
					// Not someone who has left, or who is walled out of the matter.
					if ( member.role == step.assignRole
						&& member.status == "active"
						&& ( !len( member.userId ) || variables.walls.canSee( arguments.firmId, { "id" : member.userId }, arguments.matter.id ) ) ) {
						variables.links.ensureAssignment( arguments.firmId, task.id, member.staffId, "assignee" );
					}
				}
			}

			var order = 0;

			for ( var label in variables.setup.checklistOf( step ) ) {
				order++;
				variables.checklist.insert( arguments.firmId, { taskId : task.id, label : label, sortOrder : order } );
			}
		}

		// Dependencies, passing through any step that was left out.
		var edges = variables.links.stepEdges( arguments.firmId, arguments.versionId );

		for ( var stepKey in made ) {
			for ( var waitsFor in nearestMade( val( stepKey ), edges, made ) ) {
				variables.links.addTaskEdge( arguments.firmId, made[ stepKey ], made[ toString( waitsFor ) ] );
			}
		}
	}

	/** Whether a step's condition (if any) matches the matter's custom field value. */
	private boolean function applies( required struct step, required struct values ){
		if ( !len( arguments.step.conditionFieldKey ) ) {
			return true;
		}

		var actual = structKeyExists( arguments.values, arguments.step.conditionFieldKey ) ? arguments.values[ arguments.step.conditionFieldKey ] : "";

		return compareNoCase( trim( actual ), trim( arguments.step.conditionValue ) ) == 0;
	}

	/** The steps this one waits for that became tasks, looking through ones that did not. */
	private array function nearestMade( required numeric stepId, required array edges, required struct made ){
		var found   = [];
		var seen    = {};
		var pending = [];

		for ( var edge in arguments.edges ) {
			if ( edge.stepId == arguments.stepId ) {
				pending.append( edge.dependsOnStepId );
			}
		}

		while ( !pending.isEmpty() ) {
			var current = pending[ pending.len() ];

			pending.deleteAt( pending.len() );

			if ( structKeyExists( seen, toString( current ) ) ) {
				continue;
			}

			seen[ toString( current ) ] = true;

			if ( structKeyExists( arguments.made, toString( current ) ) ) {
				if ( !found.find( current ) ) {
					found.append( current );
				}
				continue;
			}

			for ( var further in arguments.edges ) {
				if ( further.stepId == current ) {
					pending.append( further.dependsOnStepId );
				}
			}
		}

		return found;
	}

	private struct function describe( required numeric firmId, required struct instance ){
		var shown = duplicate( arguments.instance );
		var total = 0;
		var done  = 0;

		for ( var task in variables.tasks.forInstance( arguments.firmId, arguments.instance.id ) ) {
			if ( task.status != "cancelled" ) {
				total++;
			}
			if ( task.status == "done" ) {
				done++;
			}
		}

		var version = variables.versions.findInFirm( arguments.firmId, arguments.instance.workflowVersionId );

		shown[ "templateId" ]    = version.isEmpty() ? "" : version.templateId;
		shown[ "templateName" ]  = nameOf( arguments.firmId, arguments.instance );
		shown[ "versionNumber" ] = version.isEmpty() ? "" : version.versionNumber;
		shown[ "taskCount" ]     = total;
		shown[ "doneCount" ]     = done;

		return shown;
	}

	private string function nameOf( required numeric firmId, required struct instance ){
		var version = variables.versions.findInFirm( arguments.firmId, arguments.instance.workflowVersionId );

		if ( version.isEmpty() ) {
			return "";
		}

		return reader.valueOf( variables.templates.findInFirm( arguments.firmId, version.templateId ), "name" );
	}

}
