/**
 * Reminders that a practising certificate is about to end (A02.5), by email
 * and on the dashboard: see ReminderRegistry.
 *
 * For the person who holds it, and for everyone who may change staff
 * records, because they are the ones who record the renewal. It stops once a
 * later certificate for the same jurisdiction is recorded.
 *
 * When to remind is this software's choice, not a rule about when to renew.
 */
component singleton {

	property name="certificates" inject="PractisingCertificateRepository@core";
	property name="roleRecords"  inject="RoleRepository@core";
	property name="stages"       inject="DueStage@core";

	variables.STEPS = [ 60, 30, 7 ];

	string function heading(){
		return "Practising certificates";
	}

	/** None: a person is always told about their own. */
	string function permission(){
		return "";
	}

	array function dueFor( required numeric firmId, required string today ){
		var ending = variables.certificates.endingBy( arguments.firmId, variables.stages.horizon( arguments.today, variables.STEPS ) );

		if ( ending.isEmpty() ) {
			return [];
		}

		var keepers = variables.roleRecords.findUserIdsWithPermission( arguments.firmId, "staff.update" );
		var found   = [];

		for ( var certificate in ending ) {
			var userIds = duplicate( keepers );

			if ( certificate.userId > 0 && !userIds.find( certificate.userId ) ) {
				userIds.append( certificate.userId );
			}

			var stage     = variables.stages.reached( certificate.validTo, arguments.today, variables.STEPS );
			var isOverdue = stage == "overdue";
			var dayText   = dateFormat( certificate.validTo, "ddd d mmm yyyy" );

			found.append( {
				"key"     : "certificate:#certificate.id#:#certificate.validTo#:#stage#",
				"userIds" : userIds,
				"title"   : "#certificate.staffName#: #certificate.jurisdiction# practising certificate",
				"when"    : isOverdue ? "Expired: was valid to #dayText#" : "Valid to #dayText#, #variables.stages.countdown( certificate.validTo, arguments.today )#",
				"context" : certificate.category,
				"path"    : "/admin/staff?person=#certificate.staffId#",
				"overdue" : isOverdue
			} );
		}

		return found;
	}

}
