/**
 * Reminders that an identity check is due for review (A04.9), by email and
 * on the dashboard: see ReminderRegistry@core.
 *
 * Goes to one person: the staff member who made the check, else whoever
 * recorded it. When neither can still sign in and see identity checks, it goes
 * to the firm's owners, so that a leaver's checks are not forgotten.
 *
 * The review date is the one the firm chose when it recorded the check.
 * Whether a check has to be repeated, and when, is for the firm to decide.
 */
component singleton {

	property name="verifications" inject="VerificationRepository@clients";
	property name="roleRecords"   inject="RoleRepository@core";
	property name="stages"        inject="DueStage@core";

	variables.STEPS = [ 30, 7 ];

	string function heading(){
		return "Identity checks";
	}

	string function permission(){
		return "identity.view";
	}

	array function dueFor( required numeric firmId, required string today ){
		var reviews = variables.verifications.reviewsDueBy( arguments.firmId, variables.stages.horizon( arguments.today, variables.STEPS ) );

		if ( reviews.isEmpty() ) {
			return [];
		}

		var able   = variables.roleRecords.findUserIdsWithPermission( arguments.firmId, permission() );
		var owners = variables.roleRecords.findUserIdsWithRole( arguments.firmId, "owner" );
		var found  = [];

		for ( var review in reviews ) {
			var userIds = owners;

			if ( able.find( review.checkedByUserId ) ) {
				userIds = [ review.checkedByUserId ];
			} else if ( able.find( review.recordedByUserId ) ) {
				userIds = [ review.recordedByUserId ];
			}

			var stage     = variables.stages.reached( review.reviewOn, arguments.today, variables.STEPS );
			var isOverdue = stage == "overdue";
			var dayText   = dateFormat( review.reviewOn, "ddd d mmm yyyy" );

			found.append( {
				"key"     : "identity:#review.id#:#stage#",
				"userIds" : userIds,
				"title"   : "#review.contactName#: identity check",
				"when"    : isOverdue ? "Overdue: review was due #dayText#" : "Review by #dayText#, #variables.stages.countdown( review.reviewOn, arguments.today )#",
				"context" : "Last checked #dateFormat( review.verifiedOn, 'd mmm yyyy' )#",
				"path"    : "/contacts/#review.contactId#",
				"overdue" : isOverdue
			} );
		}

		return found;
	}

}
