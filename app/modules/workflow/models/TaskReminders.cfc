/**
 * Task reminders for Core's reminder emails (see ReminderRegistry@core).
 *
 * A task is for the people assigned to do it; with none who can act on it
 * (left, no login, behind the matter's wall), for the matter's responsible
 * person instead. Approvers and escalation contacts are not sent the
 * reminder: approval and escalation tell them already.
 *
 * Reminds once per reminder date: a task given a new reminder date reminds
 * again.
 */
component singleton {

	property name="tasks"   inject="TaskRepository@workflow";
	property name="links"   inject="TaskLinkRepository@workflow";
	property name="parts"   inject="MatterPartsRepository@matters";
	property name="service" inject="TaskService@workflow";

	string function heading(){
		return "Tasks";
	}

	string function permission(){
		return "tasks.view";
	}

	array function dueFor( required numeric firmId, required string today ){
		var due = variables.tasks.dueReminders( arguments.firmId, arguments.today );

		if ( due.isEmpty() ) {
			return [];
		}

		var assigned = {};

		for ( var assignment in variables.links.assignmentsFor( arguments.firmId, due.map( ( t ) => t.id ) ) ) {
			if ( assignment.role != "assignee" ) {
				continue;
			}

			var taskKey = toString( assignment.taskId );

			if ( !structKeyExists( assigned, taskKey ) ) {
				assigned[ taskKey ] = [];
			}

			assigned[ taskKey ].append( assignment );
		}

		var found = [];

		for ( var task in due ) {
			var userIds = recipients(
				arguments.firmId,
				task,
				structKeyExists( assigned, toString( task.id ) ) ? assigned[ toString( task.id ) ] : []
			);

			if ( userIds.isEmpty() ) {
				continue;
			}

			found.append( {
				"key"     : "task:#task.id#:#task.remindOn#",
				"userIds" : userIds,
				"title"   : task.title,
				"when"    : whenText( task, arguments.today ),
				"context" : trim( task.matterNumber & " " & task.matterTitle ),
				"path"    : "/tasks/#task.id#"
			} );
		}

		return found;
	}

	/* ----------------------------------------------------------- internals */

	private array function recipients( required numeric firmId, required struct task, required array assignees ){
		var userIds = usableUsers( arguments.firmId, arguments.assignees, arguments.task.matterId );

		if ( !userIds.isEmpty() ) {
			return userIds;
		}

		var responsible = variables.parts
			.teamFor( arguments.firmId, arguments.task.matterId )
			.filter( ( member ) => member.role == "responsible" );

		return usableUsers( arguments.firmId, responsible, arguments.task.matterId );
	}

	/** Logins of the staff given who are active and may work on the matter. */
	private array function usableUsers( required numeric firmId, required array members, required numeric matterId ){
		var userIds = [];

		for ( var member in arguments.members ) {
			if ( !isNumeric( member.userId ) || member.userId <= 0 ) {
				continue;
			}

			var userId = javacast( "long", member.userId );

			if ( !userIds.find( userId ) && variables.service.staffMayWorkOn( arguments.firmId, member.staffId, arguments.matterId ) ) {
				userIds.append( userId );
			}
		}

		return userIds;
	}

	/** "Due Wed 23 Dec 2026", "Overdue: was due ...", or "Reminder for Mon 21 Dec 2026" when it has no due date. */
	private string function whenText( required struct task, required string today ){
		if ( !len( arguments.task.dueOn ) ) {
			return "Reminder for " & dateFormat( arguments.task.remindOn, "ddd d mmm yyyy" ) & ", no due date";
		}

		var text = dateFormat( arguments.task.dueOn, "ddd d mmm yyyy" );

		if ( compare( arguments.task.dueOn, arguments.today ) < 0 ) {
			return "Overdue: was due " & text;
		}

		return ( compare( arguments.task.dueOn, arguments.today ) == 0 ? "Due today, " : "Due " ) & text;
	}

}
