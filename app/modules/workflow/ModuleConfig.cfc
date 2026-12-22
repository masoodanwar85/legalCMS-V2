/**
 * LegalCMS Workflow Module (plan modules B05 and B06)
 *
 * Workflow templates, versioned and published, that start on a matter as
 * tasks; tasks with assignees, dependencies, checklists, reminders,
 * escalation and approval.
 *
 * Depends on Core, on Setup (matter types) and on Matters (the matter, its
 * team, its custom fields, its timeline and its walls). Clients comes in
 * through Matters.
 */
component {

	this.title       = "LegalCMS Workflow";
	this.author      = "LegalCMS";
	this.description = "Workflow templates, tasks, dependencies, reminders, escalation and approvals.";
	this.version     = "0.1.0";

	this.cfmapping      = "workflow";
	this.modelNamespace = "workflow";
	this.autoMapModels  = true;

	this.entryPoint        = "";
	this.inheritEntryPoint = false;

	this.dependencies = [ "core", "setup", "clients", "matters" ];

	function configure(){
	}

	function onLoad(){
		wirebox.getInstance( "ClosureCheckRegistry@matters" ).register( "TaskClosureCheck@workflow" );
		wirebox.getInstance( "ReminderRegistry@core" ).register( "tasks", wirebox.getInstance( "TaskReminders@workflow" ) );

		wirebox
			.getInstance( "ChangeLogAccess@core" )
			.registerOpen( [ "workflow_template", "workflow_version", "workflow_stage", "workflow_step", "workflow_dependency" ] )
			.registerMatterTypes( [ "task" ] );

		wirebox
			.getInstance( "ApiRouteRegistry@core" )
			.resource( name = "workflow-templates", module = "workflow", handler = "WorkflowTemplatesApi" )
			.resource(
				name          = "workflow-versions",
				module        = "workflow",
				handler       = "WorkflowVersionsApi",
				only          = "show,create,remove",
				memberActions = "publish"
			)
			.resource( name = "workflow-stages", module = "workflow", handler = "WorkflowStagesApi", only = "create,update,remove" )
			.resource( name = "workflow-steps", module = "workflow", handler = "WorkflowStepsApi", only = "create,update,remove" )
			.resource( name = "workflow-dependencies", module = "workflow", handler = "WorkflowDependenciesApi", only = "create,remove" )
			.resource(
				name          = "workflow-instances",
				module        = "workflow",
				handler       = "WorkflowInstancesApi",
				only          = "index,show,create",
				memberActions = "cancel"
			)
			.resource(
				name          = "tasks",
				module        = "workflow",
				handler       = "TasksApi",
				only          = "index,show,create,update",
				memberActions = "complete,approve,reject,reopen,cancel"
			)
			.resource( name = "task-assignments", module = "workflow", handler = "TaskAssignmentsApi", only = "create,remove" )
			.resource( name = "task-dependencies", module = "workflow", handler = "TaskDependenciesApi", only = "create,remove" )
			.resource( name = "task-checklists", module = "workflow", handler = "TaskChecklistsApi", only = "create,update,remove" );

		// Staff work on tasks. Approving them, and setting up templates, stay
		// with the owner, who can grant them.
		wirebox
			.getInstance( "RoleService@core" )
			.extendDefaultRole( "staff", [ "tasks.view", "tasks.manage" ] );
	}

}
