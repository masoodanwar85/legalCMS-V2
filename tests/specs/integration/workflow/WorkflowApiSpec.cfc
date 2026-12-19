/**
 * Workflow and tasks (plan modules B05 and B06): versioned templates that
 * start on a matter as tasks, a running workflow untouched by a newer
 * version, dependencies that never loop, checklists, approval by someone
 * other than the person who submitted, escalation once, and walls and firms
 * that hide tasks completely.
 *
 * Fixtures are invented names and `example.test` addresses.
 *
 * Requires migrations to have run: `box migrate up`.
 */
component extends="coldbox.system.testing.BaseTestCase" appMapping="/app" {

	variables.PREFIX = "zzt-workflow-";

	function beforeAll(){
		super.beforeAll();
		variables.tokens          = getInstance( "ApiTokenService@core" );
		variables.firms           = getInstance( "FirmService@core" );
		variables.users           = getInstance( "UserService@core" );
		variables.roles           = getInstance( "RoleService@core" );
		variables.staffRecords    = getInstance( "StaffRepository@core" );
		variables.intakeService   = getInstance( "IntakeService@clients" );
		variables.conflictService = getInstance( "ConflictService@clients" );
		variables.taskService     = getInstance( "TaskService@workflow" );
		cleanup();

		variables.firm  = firms.createFirm( name = "Workflow One", slug = PREFIX & "one" );
		variables.other = firms.createFirm( name = "Workflow Two", slug = PREFIX & "two" );
		firms.addDomain( firm.getId(), "#PREFIX#one.test", true );
		firms.addDomain( other.getId(), "#PREFIX#two.test", true );
		roles.seedDefaultRolesForFirm( firm.getId() );
		roles.seedDefaultRolesForFirm( other.getId() );

		variables.owner = users.createUser( firm.getId(), "Owner", "o@#PREFIX#one.test", "demo-password-123" );
		users.assignRole( owner.getId(), roles.getRoleBySlugForFirm( "owner", firm.getId() ).getId() );
		variables.clerk = users.createUser( firm.getId(), "Clerk", "c@#PREFIX#one.test", "demo-password-123" );
		users.assignRole( clerk.getId(), roles.getRoleBySlugForFirm( "staff", firm.getId() ).getId() );
		variables.otherOwner = users.createUser( other.getId(), "Other", "o@#PREFIX#two.test", "demo-password-123" );
		users.assignRole( otherOwner.getId(), roles.getRoleBySlugForFirm( "owner", other.getId() ).getId() );

		variables.ownerToken      = tokens.issue( firmId = firm.getId(), userId = owner.getId(), name = "Owner" ).getPlainToken();
		variables.clerkToken      = tokens.issue( firmId = firm.getId(), userId = clerk.getId(), name = "Clerk" ).getPlainToken();
		variables.otherOwnerToken = tokens.issue( firmId = other.getId(), userId = otherOwner.getId(), name = "Other" ).getPlainToken();

		variables.ownerUser = { id : owner.getId(), name : "Owner" };
		variables.lawyerA   = staffRecords.insert( firm.getId(), { firstName : "Avery", lastName : "Assigned", status : "active", userId : owner.getId() } );
		variables.lawyerB   = staffRecords.insert( firm.getId(), { firstName : "Bailey", lastName : "Boss", status : "active", userId : clerk.getId() } );
		variables.outsider  = staffRecords.insert( other.getId(), { firstName : "Olly", lastName : "Outside", status : "active", userId : otherOwner.getId() } );
	}

	function afterAll(){
		cleanup();
		super.afterAll();
	}

	function run(){
		describe( "Workflow", function(){

			beforeEach( function( currentSpec ){
				setup();
			} );

			describe( "templates and versions", function(){

				it( "builds a template, refuses loops, and freezes a published version", function(){
					var made = call( "/api/v1/workflow-templates", "POST", { name : "Simple will #createUUID()#" }, ownerToken );

					expect( made.status ).toBe( 201, serializeJSON( made.body ) );
					expect( made.body.data.draftVersionId ).toBeGT( 0 );
					expect( made.body.data.publishedVersionId ).toBe( "" );

					var draftId = made.body.data.draftVersionId;
					var stage   = call( "/api/v1/workflow-stages", "POST", { workflowVersionId : draftId, name : "Instructions" }, ownerToken );
					var first   = addStep( draftId, { title : "Take instructions", stageId : stage.body.data.id } );
					var second  = addStep( draftId, { title : "Draft the will", dueOffsetDays : 7 } );

					expect( stage.status ).toBe( 201 );
					expect( call( "/api/v1/workflow-dependencies", "POST", { stepId : second.id, dependsOnStepId : first.id }, ownerToken ).status ).toBe( 201 );

					var loop = call( "/api/v1/workflow-dependencies", "POST", { stepId : first.id, dependsOnStepId : second.id }, ownerToken );

					expect( loop.status ).toBe( 422 );
					expect( loop.body.error.fieldErrors ).toHaveKey( "dependsOnStepId" );

					var published = call( "/api/v1/workflow-versions/#draftId#/publish", "POST", {}, ownerToken );

					expect( published.status ).toBe( 200, serializeJSON( published.body ) );
					expect( published.body.data.status ).toBe( "published" );
					expect( call( "/api/v1/workflow-steps/#first.id#", "PATCH", { title : "Changed" }, ownerToken ).status ).toBe( 422 );

					var next = call( "/api/v1/workflow-versions", "POST", { templateId : made.body.data.id }, ownerToken );

					expect( next.status ).toBe( 201 );
					expect( next.body.data.versionNumber ).toBe( 2 );
					expect( next.body.data.steps.len() ).toBe( 2 );
					expect( next.body.data.dependencies.len() ).toBe( 1 );
					expect( call( "/api/v1/workflow-versions", "POST", { templateId : made.body.data.id }, ownerToken ).status ).toBe( 409 );
					expect( call( "/api/v1/workflow-templates", "POST", { name : "Not mine to make" }, clerkToken ).status ).toBe( 403 );
				} );

			} );

			describe( "running a workflow", function(){

				it( "creates dated, assigned tasks, skips what does not apply, and is untouched by a new version", function(){
					var fieldKey = "zz_trust_#left( replace( createUUID(), '-', '', 'all' ), 6 )#";

					getInstance( "MatterSetupService@matters" ).createField(
						firm.getId(),
						{ fieldKey : lCase( fieldKey ), label : "Trust in will", fieldType : "yes_no" }
					);

					var template = publishedTemplate( "Will with trust #createUUID()#", [
						{ title : "Take instructions", dueOffsetDays : 0, assignRole : "responsible", checklist : [ "Identity checked", "Costs disclosed" ] },
						{ title : "Draft the will", dueOffsetDays : 7, remindBeforeDays : 2, escalateAfterDays : 3, needsApproval : true, after : 1 },
						{ title : "Draft the trust", conditionFieldKey : lCase( fieldKey ), conditionValue : "yes", after : 2 },
						{ title : "Sign the will", after : 3 }
					] );
					var matter  = openMatter( "Wren Willmaker", "Will for Wren", lawyerA.id );
					var started = call( "/api/v1/workflow-instances", "POST", { matterId : matter.id, templateId : template.id, startOn : "2027-01-04" }, clerkToken );

					expect( started.status ).toBe( 201, serializeJSON( started.body ) );
					expect( started.body.data.taskCount ).toBe( 3 );
					expect( started.body.data.versionNumber ).toBe( 1 );

					var listed = call( "/api/v1/tasks?matterId=#matter.id#", "GET", {}, clerkToken ).body.data;
					var byTitle = {};

					for ( var task in listed ) {
						byTitle[ task.title ] = task;
					}

					expect( byTitle ).notToHaveKey( "Draft the trust" );
					expect( byTitle[ "Take instructions" ].dueOn ).toBe( "2027-01-04" );
					expect( byTitle[ "Take instructions" ].assignments[ 1 ].staffId ).toBe( lawyerA.id );
					expect( byTitle[ "Draft the will" ].dueOn ).toBe( "2027-01-11" );
					expect( byTitle[ "Draft the will" ].remindOn ).toBe( "2027-01-09" );
					expect( byTitle[ "Draft the will" ].escalateOn ).toBe( "2027-01-14" );
					expect( byTitle[ "Draft the will" ].blocked ).toBeTrue();

					// The skipped step's place is taken by what it waited for.
					var sign = call( "/api/v1/tasks/#byTitle[ 'Sign the will' ].id#", "GET", {}, clerkToken ).body.data;

					expect( sign.waitsFor.len() ).toBe( 1 );
					expect( sign.waitsFor[ 1 ].title ).toBe( "Draft the will" );

					var instructions = call( "/api/v1/tasks/#byTitle[ 'Take instructions' ].id#", "GET", {}, clerkToken ).body.data;

					expect( instructions.checklist.len() ).toBe( 2 );

					// A new version, published, leaves the running workflow as it was.
					var draft = call( "/api/v1/workflow-versions", "POST", { templateId : template.id }, ownerToken ).body.data;

					addStep( draft.id, { title : "A step added later" } );
					expect( call( "/api/v1/workflow-versions/#draft.id#/publish", "POST", {}, ownerToken ).status ).toBe( 200 );

					var again = call( "/api/v1/workflow-instances/#started.body.data.id#", "GET", {}, clerkToken ).body.data;

					expect( again.versionNumber ).toBe( 1 );
					expect( again.taskCount ).toBe( 3 );
					expect( call( "/api/v1/tasks?matterId=#matter.id#", "GET", {}, clerkToken ).body.data.len() ).toBe( 3 );
				} );

				it( "completes tasks in order, after the checklist, with approval by someone else", function(){
					var template = publishedTemplate( "Ordered #createUUID()#", [
						{ title : "First", checklist : [ "Tick me" ] },
						{ title : "Second", needsApproval : true, after : 1 }
					] );
					var matter   = openMatter( "Olive Order", "Order test", lawyerA.id );
					var instance = call( "/api/v1/workflow-instances", "POST", { matterId : matter.id, templateId : template.id }, clerkToken ).body.data;
					var tasks    = call( "/api/v1/tasks?matterId=#matter.id#", "GET", {}, clerkToken ).body.data;
					var first    = tasks[ 1 ];
					var second   = tasks[ 2 ];

					expect( act( second.id, "complete", clerkToken ).status ).toBe( 422 );
					expect( act( first.id, "complete", clerkToken ).status ).toBe( 422 );

					var item = call( "/api/v1/tasks/#first.id#", "GET", {}, clerkToken ).body.data.checklist[ 1 ];

					expect( call( "/api/v1/task-checklists/#item.id#", "PATCH", { isDone : true }, clerkToken ).status ).toBe( 200 );
					expect( act( first.id, "complete", clerkToken ).body.data.status ).toBe( "done" );

					var sent = act( second.id, "complete", clerkToken );

					expect( sent.body.data.status ).toBe( "awaiting_approval" );
					expect( act( second.id, "approve", clerkToken ).status ).toBe( 403 );
					expect( act( second.id, "reject", ownerToken ).status ).toBe( 422 );

					var back = act( second.id, "reject", ownerToken, { note : "Add the executor's address." } );

					expect( back.body.data.status ).toBe( "open" );
					expect( back.body.data.approvalNote ).toBe( "Add the executor's address." );
					expect( act( second.id, "complete", clerkToken ).body.data.status ).toBe( "awaiting_approval" );
					expect( act( second.id, "approve", ownerToken ).body.data.status ).toBe( "done" );
					expect( call( "/api/v1/workflow-instances/#instance.id#", "GET", {}, clerkToken ).body.data.status ).toBe( "completed" );

					// Nobody approves what they sent for approval themselves.
					var own = call( "/api/v1/tasks", "POST", { matterId : matter.id, title : "Self check", needsApproval : true }, ownerToken ).body.data;

					expect( act( own.id, "complete", ownerToken ).body.data.status ).toBe( "awaiting_approval" );
					expect( act( own.id, "approve", ownerToken ).status ).toBe( 422 );
				} );

				it( "refuses task dependencies that loop or cross matters", function(){
					var matter = openMatter( "Lou Loop", "Loop test" );
					var elsewhere = openMatter( "Lou Loop", "Other matter" );
					var x = call( "/api/v1/tasks", "POST", { matterId : matter.id, title : "X" }, clerkToken ).body.data;
					var y = call( "/api/v1/tasks", "POST", { matterId : matter.id, title : "Y" }, clerkToken ).body.data;
					var z = call( "/api/v1/tasks", "POST", { matterId : elsewhere.id, title : "Z" }, clerkToken ).body.data;

					expect( call( "/api/v1/task-dependencies", "POST", { taskId : x.id, dependsOnTaskId : y.id }, clerkToken ).status ).toBe( 201 );
					expect( call( "/api/v1/task-dependencies", "POST", { taskId : y.id, dependsOnTaskId : x.id }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/task-dependencies", "POST", { taskId : x.id, dependsOnTaskId : x.id }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/task-dependencies", "POST", { taskId : x.id, dependsOnTaskId : z.id }, clerkToken ).status ).toBe( 422 );
				} );

			} );

			describe( "guards", function(){

				it( "keeps approval with approvers and freezes tasks that are not open", function(){
					var template = publishedTemplate( "Guarded #createUUID()#", [ { title : "Check it", needsApproval : true } ] );
					var matter   = openMatter( "Gus Guard", "Guard test", lawyerA.id );
					var instance = call( "/api/v1/workflow-instances", "POST", { matterId : matter.id, templateId : template.id }, clerkToken ).body.data;
					var task     = call( "/api/v1/tasks?matterId=#matter.id#", "GET", {}, clerkToken ).body.data[ 1 ];

					// Staff cannot drop the approval a step requires; an approver can.
					expect( call( "/api/v1/tasks/#task.id#", "PATCH", { needsApproval : false }, clerkToken ).status ).toBe( 403 );
					expect( call( "/api/v1/tasks/#task.id#", "PATCH", { title : "Check it carefully" }, clerkToken ).status ).toBe( 200 );

					// Waiting for approval: no edits, no checklist changes.
					expect( act( task.id, "complete", clerkToken ).body.data.status ).toBe( "awaiting_approval" );
					expect( call( "/api/v1/tasks/#task.id#", "PATCH", { title : "Changed after" }, clerkToken ).status ).toBe( 422 );
					expect( call( "/api/v1/task-checklists", "POST", { taskId : task.id, label : "Late item" }, clerkToken ).status ).toBe( 422 );

					// A task in a cancelled workflow stays cancelled.
					expect( call( "/api/v1/workflow-instances/#instance.id#/cancel", "POST", {}, clerkToken ).body.data.status ).toBe( "cancelled" );
					expect( act( task.id, "reopen", clerkToken ).status ).toBe( 422 );
				} );

				it( "assigns only active staff who can see the matter, and never on a closed matter", function(){
					var matter = openMatter( "Wren Wall", "Assignment test" );
					var task   = call( "/api/v1/tasks", "POST", { matterId : matter.id, title : "Who does it" }, ownerToken ).body.data;

					expect( call( "/api/v1/matter-access", "POST", { matterId : matter.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );
					expect( call( "/api/v1/task-assignments", "POST", { taskId : task.id, staffId : lawyerB.id }, ownerToken ).status ).toBe( 422 );
					expect( call( "/api/v1/tasks", "POST", { matterId : matter.id, title : "Also", assigneeStaffId : lawyerB.id }, ownerToken ).status ).toBe( 422 );
					expect( call( "/api/v1/task-assignments", "POST", { taskId : task.id, staffId : outsider.id }, ownerToken ).status ).toBe( 422 );
					expect( call( "/api/v1/task-assignments", "POST", { taskId : task.id, staffId : lawyerA.id }, ownerToken ).status ).toBe( 201 );

					var closed = openMatter( "Cleo Closed", "Closed test" );

					getInstance( "MatterRepository@matters" ).updateInFirm( firm.getId(), closed.id, closed.version, { status : "closed", closedOn : "2026-01-05" } );
					expect( call( "/api/v1/tasks", "POST", { matterId : closed.id, title : "Too late" }, ownerToken ).status ).toBe( 422 );
				} );

			} );

			describe( "lists, reminders and escalation", function(){

				it( "lists a user's own tasks and what is overdue", function(){
					var matter    = openMatter( "Myra Mine", "Mine test" );
					var yesterday = dateFormat( dateAdd( "d", -1, now() ), "yyyy-mm-dd" );
					var late      = call( "/api/v1/tasks", "POST", { matterId : matter.id, title : "Late one", dueOn : yesterday, assigneeStaffId : lawyerA.id }, clerkToken );

					expect( late.status ).toBe( 201, serializeJSON( late.body ) );
					expect( late.body.data.dueState ).toBe( "overdue" );

					var mine = call( "/api/v1/tasks?mine=true&due=overdue", "GET", {}, ownerToken ).body.data;

					expect( mine.map( ( t ) => t.id ) ).toInclude( late.body.data.id );
					expect( call( "/api/v1/tasks?mine=true", "GET", {}, clerkToken ).body.data.map( ( t ) => t.id ) ).notToInclude( late.body.data.id );
					expect( call( "/api/v1/tasks?due=sometime", "GET", {}, clerkToken ).status ).toBe( 422 );
				} );

				it( "escalates an overdue task once, to the matter's supervisor", function(){
					var matter    = openMatter( "Esme Escalate", "Escalation test", lawyerA.id );
					var yesterday = dateFormat( dateAdd( "d", -1, now() ), "yyyy-mm-dd" );

					expect( call( "/api/v1/matter-team-members", "POST", { matterId : matter.id, staffId : lawyerB.id, role : "supervisor" }, ownerToken ).status ).toBe( 201 );

					var task  = call( "/api/v1/tasks", "POST", { matterId : matter.id, title : "Left too long", escalateOn : yesterday }, clerkToken ).body.data;
					var today = dateFormat( now(), "yyyy-mm-dd" );

					expect( taskService.escalateDue( firm.getId(), today ) ).toBeGTE( 1 );
					expect( taskService.escalateDue( firm.getId(), today ) ).toBe( 0 );

					var after = call( "/api/v1/tasks/#task.id#", "GET", {}, clerkToken ).body.data;
					var held  = after.assignments.map( ( a ) => a.role & ":" & a.staffId );

					expect( after.escalatedAt ).notToBe( "" );
					expect( held ).toInclude( "escalation:#lawyerB.id#" );
					expect( call( "/api/v1/matters/#matter.id#", "GET", {}, clerkToken ).body.data.timeline.map( ( e ) => e.summary ) ).toInclude( "Task escalated: Left too long" );
				} );

			} );

			describe( "walls and firms", function(){

				it( "hides a walled matter's tasks completely", function(){
					var matter = openMatter( "Wally Walled", "Walled tasks" );
					var task   = call( "/api/v1/tasks", "POST", { matterId : matter.id, title : "Hidden task", assigneeStaffId : lawyerB.id }, ownerToken ).body.data;

					expect( call( "/api/v1/matter-access", "POST", { matterId : matter.id, userId : clerk.getId(), access : "deny" }, ownerToken ).status ).toBe( 201 );
					expect( call( "/api/v1/tasks/#task.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( act( task.id, "complete", clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/tasks?mine=true", "GET", {}, clerkToken ).body.data.map( ( t ) => t.id ) ).notToInclude( task.id );
					expect( call( "/api/v1/workflow-instances?matterId=#matter.id#", "GET", {}, clerkToken ).status ).toBe( 404 );
					expect( call( "/api/v1/tasks", "POST", { matterId : matter.id, title : "Sneaky" }, clerkToken ).status ).toBe( 404 );
				} );

				it( "keeps one firm's workflows and tasks away from another", function(){
					var template = publishedTemplate( "Firm only #createUUID()#", [ { title : "Ours" } ] );
					var matter   = openMatter( "Ida Isolated", "Isolation test" );
					var task     = call( "/api/v1/tasks", "POST", { matterId : matter.id, title : "Ours alone" }, clerkToken ).body.data;
					var host     = "#PREFIX#two.test";

					expect( call( "/api/v1/tasks/#task.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/tasks/#task.id#/complete", "POST", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/tasks", "POST", { matterId : matter.id, title : "Theirs" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/workflow-templates/#template.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/workflow-versions/#template.publishedVersionId#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/workflow-templates", "GET", {}, otherOwnerToken, host ).body.data.map( ( t ) => t.id ) ).notToInclude( template.id );
					expect( call( "/api/v1/workflow-instances", "POST", { matterId : matter.id, templateId : template.id }, otherOwnerToken, host ).status ).toBe( 404 );

					// Every other way in, one by one.
					var instance = call( "/api/v1/workflow-instances", "POST", { matterId : matter.id, templateId : template.id }, ownerToken ).body.data;
					var item     = call( "/api/v1/task-checklists", "POST", { taskId : task.id, label : "Ours" }, ownerToken ).body.data;
					var helper   = call( "/api/v1/task-assignments", "POST", { taskId : task.id, staffId : lawyerA.id }, ownerToken ).body.data.assignments[ 1 ];
					var draft    = call( "/api/v1/workflow-versions", "POST", { templateId : template.id }, ownerToken ).body.data;

					expect( call( "/api/v1/tasks/#task.id#", "PATCH", { title : "Taken" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/tasks/#task.id#/cancel", "POST", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/workflow-instances/#instance.id#", "GET", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/workflow-instances/#instance.id#/cancel", "POST", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/task-checklists/#item.id#", "PATCH", { isDone : true }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/task-checklists", "POST", { taskId : task.id, label : "Theirs" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/task-assignments/#helper.id#", "DELETE", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/workflow-templates/#template.id#", "PATCH", { name : "Taken" }, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/workflow-templates/#template.id#", "DELETE", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/workflow-versions/#draft.id#/publish", "POST", {}, otherOwnerToken, host ).status ).toBe( 404 );
					expect( call( "/api/v1/workflow-steps", "POST", { workflowVersionId : draft.id, title : "Theirs" }, otherOwnerToken, host ).status ).toBe( 404 );

					// Nothing changed.
					var still = call( "/api/v1/tasks/#task.id#", "GET", {}, ownerToken ).body.data;

					expect( still.title ).toBe( "Ours alone" );
					expect( still.status ).toBe( "open" );
					expect( still.checklist[ 1 ].isDone ).toBeFalse();
					expect( call( "/api/v1/workflow-instances/#instance.id#", "GET", {}, ownerToken ).body.data.status ).toBe( "active" );
				} );

			} );

		} );
	}

	/* ----------------------------------------------------------- helpers */

	/** A published template whose steps are given in order; `after` is the 1-based step each waits for. */
	private struct function publishedTemplate( required string name, required array stepList ){
		var made    = call( "/api/v1/workflow-templates", "POST", { name : arguments.name }, ownerToken );
		var draftId = made.body.data.draftVersionId;
		var ids     = [];

		expect( made.status ).toBe( 201, serializeJSON( made.body ) );

		for ( var given in arguments.stepList ) {
			var input = duplicate( given );

			structDelete( input, "after" );
			ids.append( addStep( draftId, input ).id );

			if ( structKeyExists( given, "after" ) ) {
				var linked = call( "/api/v1/workflow-dependencies", "POST", { stepId : ids[ ids.len() ], dependsOnStepId : ids[ given.after ] }, ownerToken );

				expect( linked.status ).toBe( 201, serializeJSON( linked.body ) );
			}
		}

		var published = call( "/api/v1/workflow-versions/#draftId#/publish", "POST", {}, ownerToken );

		expect( published.status ).toBe( 200, serializeJSON( published.body ) );

		return call( "/api/v1/workflow-templates/#made.body.data.id#", "GET", {}, ownerToken ).body.data;
	}

	private struct function addStep( required numeric versionId, required struct input ){
		var body = duplicate( arguments.input );

		body[ "workflowVersionId" ] = arguments.versionId;

		var res = call( "/api/v1/workflow-steps", "POST", body, ownerToken );

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data;
	}

	private struct function act( required numeric taskId, required string action, required string token, struct body = {} ){
		return call( "/api/v1/tasks/#arguments.taskId#/#arguments.action#", "POST", arguments.body, arguments.token );
	}

	/** An enquiry with this prospective client, cleared and accepted. */
	private struct function acceptedEnquiry( required string clientName ){
		var enquiry = intakeService.create(
			firm.getId(),
			{ parties : [ { givenNames : listFirst( arguments.clientName, " " ), familyName : listRest( arguments.clientName, " " ) } ] }
		);
		var check = conflictService.run( firm.getId(), enquiry.id, ownerUser );

		conflictService.decide( firm.getId(), check.id, { outcome : "no_conflict", reasons : "Checked." }, ownerUser );

		return intakeService.accept( firm.getId(), enquiry.id, 0 );
	}

	private struct function openMatter( required string clientName, required string title, numeric responsibleId = 0 ){
		var input = { enquiryId : acceptedEnquiry( arguments.clientName ).id, title : arguments.title };

		if ( arguments.responsibleId > 0 ) {
			input[ "responsibleStaffId" ] = arguments.responsibleId;
		}

		var res = call( "/api/v1/matters", "POST", input, ownerToken );

		expect( res.status ).toBe( 201, serializeJSON( res.body ) );

		return res.body.data;
	}

	private struct function call(
		required string uri,
		string method = "GET",
		struct params = {},
		string token  = "",
		string host   = "#PREFIX#one.test"
	){
		setup();

		var headers = { "Host" : arguments.host };

		if ( len( arguments.token ) ) {
			headers[ "Authorization" ] = "Bearer " & arguments.token;
		}

		var event = this.request( route = arguments.uri, params = arguments.params, headers = headers, method = arguments.method );
		var body  = event.getRenderedContent();

		return {
			"status" : event.getStatusCode(),
			"body"   : isJSON( body ) ? deserializeJSON( body ) : {}
		};
	}

	/**
	 * Matters go first, then the firms: deleting a firm that still holds
	 * matters in one statement can pass MySQL's limit on how many tables one
	 * cascade may touch.
	 */
	private function cleanup(){
		var firmIds = "SELECT id FROM firms WHERE slug LIKE :p";

		queryExecute( "DELETE FROM workflow_templates WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "UPDATE matters SET parent_matter_id = NULL WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM matters WHERE firm_id IN (#firmIds#)", { p : PREFIX & "%" } );
		queryExecute( "DELETE FROM firms WHERE slug LIKE :p", { p : PREFIX & "%" } );
	}

}
