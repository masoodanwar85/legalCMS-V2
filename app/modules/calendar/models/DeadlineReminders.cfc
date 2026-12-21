/**
 * Deadline reminders for Core's reminder emails (see ReminderRegistry@core).
 *
 * A deadline is for its responsible person; with none, or one who cannot
 * act on it (left, no login, behind the matter's wall), for the matter's
 * responsible person instead, because a legal deadline nobody hears about is
 * the failure this exists to prevent.
 *
 * Reminds once per due date: a deadline moved to a new date reminds again.
 */
component singleton {

	property name="deadlines"    inject="DeadlineRepository@calendar";
	property name="staffRecords" inject="StaffRepository@core";
	property name="parts"        inject="MatterPartsRepository@matters";
	property name="walls"        inject="MatterAccessService@matters";

	string function heading(){
		return "Deadlines";
	}

	string function permission(){
		return "calendar.view";
	}

	array function dueFor( required numeric firmId, required string today ){
		var found = [];

		for ( var deadline in variables.deadlines.dueReminders( arguments.firmId, arguments.today ) ) {
			var userIds = recipients( arguments.firmId, deadline );

			if ( userIds.isEmpty() ) {
				continue;
			}

			found.append( {
				"key"     : "deadline:#deadline.id#:#deadline.dueOn#",
				"userIds" : userIds,
				"title"   : deadline.title,
				"when"    : whenText( deadline, arguments.today ),
				"context" : trim( deadline.matterNumber & " " & deadline.matterTitle ),
				"path"    : "/deadlines/#deadline.id#"
			} );
		}

		return found;
	}

	/* ----------------------------------------------------------- internals */

	private array function recipients( required numeric firmId, required struct deadline ){
		if ( isNumeric( arguments.deadline.responsibleStaffId ) && arguments.deadline.responsibleStaffId > 0 ) {
			var named  = variables.staffRecords.findInFirm( arguments.firmId, arguments.deadline.responsibleStaffId );
			var userId = usableUser( arguments.firmId, named, arguments.deadline.matterId );

			if ( userId > 0 ) {
				return [ userId ];
			}
		}

		var userIds = [];

		for ( var member in variables.parts.teamFor( arguments.firmId, arguments.deadline.matterId ) ) {
			if ( member.role != "responsible" ) {
				continue;
			}

			var teamUserId = usableUser( arguments.firmId, member, arguments.deadline.matterId );

			if ( teamUserId > 0 && !userIds.find( teamUserId ) ) {
				userIds.append( teamUserId );
			}
		}

		return userIds;
	}

	/** The member's login, if they are active and may see the matter; else 0. */
	private numeric function usableUser( required numeric firmId, required struct member, required numeric matterId ){
		if ( arguments.member.isEmpty() || arguments.member.status != "active" || !isNumeric( arguments.member.userId ) || arguments.member.userId <= 0 ) {
			return 0;
		}

		var userId = javacast( "long", arguments.member.userId );

		return variables.walls.canSee( arguments.firmId, { "id" : userId }, arguments.matterId ) ? userId : 0;
	}

	/** "Due Wed 23 Dec 2026, 16:00 Australia/Perth", or "Overdue: was due ...". */
	private string function whenText( required struct deadline, required string today ){
		var text = dateFormat( arguments.deadline.dueOn, "ddd d mmm yyyy" );

		if ( len( arguments.deadline.dueTime ) ) {
			text &= ", " & left( arguments.deadline.dueTime, 5 ) & " " & arguments.deadline.timezone;
		}

		if ( compare( arguments.deadline.dueOn, arguments.today ) < 0 ) {
			return "Overdue: was due " & text;
		}

		return ( compare( arguments.deadline.dueOn, arguments.today ) == 0 ? "Due today, " : "Due " ) & text;
	}

}
