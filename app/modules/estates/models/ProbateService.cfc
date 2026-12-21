/**
 * Probate (plan E02): applications for a grant, what the court asked, and
 * the grants made.
 *
 *     preparing ──lodge──> lodged ──grant recorded──> granted
 *         │                   ├──────decide─────────> refused
 *         └──────decide───────┴──────decide─────────> withdrawn
 *
 * - **A grant needs no application here**, because it may have been obtained
 *   by someone else.
 * - Which grant is needed, the notice to publish, how long to wait and when
 *   to answer the court are the lawyer's to decide. The dates are recorded as
 *   given, none is worked out, and a date to act by belongs in Deadlines.
 */
component singleton {

	property name="applications" inject="ProbateApplicationRepository@estates";
	property name="requisitions" inject="ProbateRequisitionRepository@estates";
	property name="grants"       inject="ProbateGrantRepository@estates";
	property name="estates"      inject="EstateService@estates";
	property name="input"        inject="EstateInput@estates";
	property name="reader"       inject="ValueReader@clients";
	property name="deadlines"    inject="DeadlineService@calendar";
	property name="estateRows"   inject="EstateRepository@estates";

	variables.ERROR              = "Estates.InvalidProbate";
	variables.GRANT_KINDS        = [ "probate", "administration", "administration_with_will", "reseal", "other" ];
	variables.APPLICATION_FIELDS = [
		{ name : "grantKind", choices : variables.GRANT_KINDS },
		{ name : "applicantNames", max : 1000, mandatory : true },
		{ name : "courtName", max : 255, mandatory : true },
		{ name : "courtReference", max : 100 },
		{ name : "noticePublishedOn", day : "past" },
		{ name : "noticeReference", max : 255 },
		{ name : "note", max : 2000 }
	];
	variables.REQUISITION_FIELDS = [
		{ name : "raisedOn", day : "past", mandatory : true },
		{ name : "respondBy", day : "any" },
		{ name : "details", max : 20000, mandatory : true }
	];
	variables.GRANT_FIELDS       = [
		{ name : "grantKind", choices : variables.GRANT_KINDS },
		{ name : "grantedOn", day : "past", mandatory : true },
		{ name : "grantedTo", max : 1000, mandatory : true },
		{ name : "courtName", max : 255, mandatory : true },
		{ name : "grantReference", max : 100 },
		{ name : "note", max : 2000 }
	];

	/* --------------------------------------------------------- applications */

	struct function getApplication( required numeric firmId, required struct user, required numeric id ){
		return variables.estates.partOf( arguments.firmId, arguments.user, variables.applications, arguments.id );
	}

	/** @input estateId, grantKind, applicantNames, courtName, courtReference?, noticePublishedOn?, noticeReference?, note? */
	struct function createApplication( required numeric firmId, required struct user, required struct input ){
		var estate = variables.estates.requireFrom( arguments.firmId, arguments.user, arguments.input );
		var data   = variables.input.fields( arguments.input, variables.APPLICATION_FIELDS, variables.ERROR );
		var made   = {};

		data[ "estateId" ] = estate.id;
		data[ "status" ]   = "preparing";

		transaction {
			variables.estates.lockOpen( arguments.firmId, estate.id, "prepare an application" );
			made = variables.applications.insert( arguments.firmId, data );
			variables.estates.note( arguments.firmId, arguments.user, estate.id, "Probate application started" );
		}

		return made;
	}

	/** Until it is decided. */
	struct function updateApplication(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		return changeApplication(
			arguments.firmId,
			arguments.user,
			arguments.id,
			arguments.version,
			variables.input.fields( arguments.input, variables.APPLICATION_FIELDS, variables.ERROR, false ),
			[ "preparing", "lodged" ]
		);
	}

	/** @input lodgedOn, courtReference? */
	struct function lodge(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var data = variables.input.fields( arguments.input, [ { name : "lodgedOn", day : "past", mandatory : true } ], variables.ERROR );

		structAppend( data, variables.input.fields( arguments.input, [ { name : "courtReference", max : 100 } ], variables.ERROR, false ) );
		data[ "status" ] = "lodged";

		return changeApplication( arguments.firmId, arguments.user, arguments.id, arguments.version, data, [ "preparing" ], "Probate application lodged" );
	}

	/** Refused or withdrawn. A grant is recorded with createGrant(). @input outcome, decidedOn, outcomeNote */
	struct function decide(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var outcome = reader.readChoice( reader.valueOf( arguments.input, "outcome" ), [ "refused", "withdrawn" ], "outcome", variables.ERROR );
		var data    = variables.input.fields(
			arguments.input,
			[ { name : "decidedOn", day : "past", mandatory : true }, { name : "outcomeNote", max : 1000, mandatory : true } ],
			variables.ERROR
		);

		data[ "status" ] = outcome;

		return changeApplication(
			arguments.firmId,
			arguments.user,
			arguments.id,
			arguments.version,
			data,
			outcome == "refused" ? [ "lodged" ] : [ "preparing", "lodged" ],
			"Probate application #outcome#"
		);
	}

	/* --------------------------------------------------------- requisitions */

	/** The requisition, or {} when its application is hidden or missing. */
	struct function getRequisition( required numeric firmId, required struct user, required numeric id ){
		var record = arguments.id > 0 ? variables.requisitions.findInFirm( arguments.firmId, arguments.id ) : {};

		return record.isEmpty() || getApplication( arguments.firmId, arguments.user, record.applicationId ).isEmpty() ? {} : record;
	}

	/** @input applicationId, raisedOn, respondBy?, details */
	struct function createRequisition( required numeric firmId, required struct user, required struct input ){
		var application = requireApplication(
			arguments.firmId,
			arguments.user,
			reader.readId( reader.valueOf( arguments.input, "applicationId" ), "applicationId", variables.ERROR )
		);
		var data        = variables.input.fields( arguments.input, variables.REQUISITION_FIELDS, variables.ERROR );
		var made        = {};

		data[ "applicationId" ] = application.id;

		transaction {
			variables.estates.lockOpen( arguments.firmId, application.estateId, "record a requisition" );

			if ( variables.applications.findInFirm( arguments.firmId, application.id ).status != "lodged" ) {
				invalid( "applicationId", "The court can only question an application that is lodged and not decided." );
			}

			made = variables.requisitions.insert( arguments.firmId, data );
			variables.estates.note( arguments.firmId, arguments.user, application.estateId, "Court requisition received" );
		}

		return made;
	}

	/** Correct one that has not been answered. */
	struct function updateRequisition(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		return changeRequisition(
			arguments.firmId,
			arguments.user,
			arguments.id,
			arguments.version,
			variables.input.fields( arguments.input, variables.REQUISITION_FIELDS, variables.ERROR, false )
		);
	}

	/** @input answeredOn, answer */
	struct function answerRequisition(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		return changeRequisition(
			arguments.firmId,
			arguments.user,
			arguments.id,
			arguments.version,
			variables.input.fields(
				arguments.input,
				[ { name : "answeredOn", day : "past", mandatory : true }, { name : "answer", max : 20000, mandatory : true } ],
				variables.ERROR
			)
		);
	}

	/* --------------------------------------------------------------- grants */

	struct function getGrant( required numeric firmId, required struct user, required numeric id ){
		return variables.estates.partOf( arguments.firmId, arguments.user, variables.grants, arguments.id );
	}

	/**
	 * @input  estateId, applicationId?, grantKind, grantedOn, grantedTo, courtName, grantReference?, note?
	 * @return { grant, application: {} or { before, after } }
	 */
	struct function createGrant( required numeric firmId, required struct user, required struct input ){
		var estate        = variables.estates.requireFrom( arguments.firmId, arguments.user, arguments.input );
		var applicationId = reader.readId( reader.valueOf( arguments.input, "applicationId" ), "applicationId", variables.ERROR );
		var data          = variables.input.fields( arguments.input, variables.GRANT_FIELDS, variables.ERROR );
		var outcome       = { "grant" : {}, "application" : {} };

		data[ "estateId" ]      = estate.id;
		data[ "applicationId" ] = applicationId;

		transaction {
			variables.estates.lockOpen( arguments.firmId, estate.id, "record a grant" );

			if ( applicationId > 0 ) {
				var before = variables.applications.findInFirm( arguments.firmId, applicationId );

				if ( before.isEmpty() || before.estateId != estate.id || before.status != "lodged" ) {
					invalid( "applicationId", "Choose a lodged application of this estate." );
				}

				if ( compare( data.grantedOn, before.lodgedOn ) < 0 ) {
					invalid( "grantedOn", "That application was lodged on #before.lodgedOn#." );
				}

				outcome.application = {
					"before" : before,
					"after"  : variables.applications.updateInFirm( arguments.firmId, before.id, before.version, { "status" : "granted", "decidedOn" : data.grantedOn } )
				};
			}

			outcome.grant = variables.grants.insert( arguments.firmId, data );
			variables.estates.note( arguments.firmId, arguments.user, estate.id, "Grant recorded" );
		}

		return outcome;
	}

	/** Correct how a grant was written down. Its application stays as it is. */
	struct function updateGrant(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = getGrant( arguments.firmId, arguments.user, arguments.id );
		var data    = variables.input.fields( arguments.input, variables.GRANT_FIELDS, variables.ERROR, false );
		var after   = {};

		if ( current.isEmpty() ) {
			throw( type = "Estates.NotFound", message = "No such grant." );
		}

		transaction {
			variables.estates.lockOpen( arguments.firmId, current.estateId, "correct the grant" );
			after = variables.grants.updateInFirm( arguments.firmId, current.id, arguments.version, data );
		}

		return after;
	}

	/* ----------------------------------------------------------- internals */

	private struct function requireApplication( required numeric firmId, required struct user, required numeric id ){
		var found = getApplication( arguments.firmId, arguments.user, arguments.id );

		if ( found.isEmpty() ) {
			throw( type = "Estates.NotFound", message = "No such application." );
		}

		return found;
	}

	private struct function changeApplication(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct data,
		required array allowed,
		string summary = ""
	){
		var current = requireApplication( arguments.firmId, arguments.user, arguments.id );
		var after   = {};

		transaction {
			variables.estates.lockOpen( arguments.firmId, current.estateId, "change the application" );

			var status = variables.applications.findInFirm( arguments.firmId, current.id ).status;

			if ( !arguments.allowed.find( status ) ) {
				invalid( "status", "This application is #status#." );
			}

			after = variables.applications.updateInFirm( arguments.firmId, current.id, arguments.version, arguments.data );

			if ( len( after.lodgedOn ) && len( after.decidedOn ) && compare( after.decidedOn, after.lodgedOn ) < 0 ) {
				invalid( "decidedOn", "It was lodged on #after.lodgedOn#." );
			}

			if ( len( arguments.summary ) ) {
				variables.estates.note( arguments.firmId, arguments.user, current.estateId, arguments.summary );
			}
		}

		return after;
	}

	/**
	 * A legal deadline for the day the court wants an answer by, on one of the
	 * estate's matters, so it is listed and reminded like any other. Like any
	 * deadline, a second person verifies the date. Once.
	 *
	 * @input matterId (one of the estate's open matters), remindDaysBefore?
	 */
	struct function addDeadline( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var current = getRequisition( arguments.firmId, arguments.user, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Estates.NotFound", message = "No such requisition." );
		}

		var application = variables.applications.findInFirm( arguments.firmId, current.applicationId );
		var matterId    = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );

		if ( !variables.estateRows.matterIdsOf( arguments.firmId, application.estateId ).find( matterId ) ) {
			invalid( "matterId", "Choose one of the estate's matters." );
		}

		var after = {};

		transaction {
			variables.estates.lockOpen( arguments.firmId, application.estateId, "add a deadline" );

			var latest = variables.requisitions.findInFirm( arguments.firmId, current.id );

			if ( len( latest.answeredOn ) || latest.deadlineId > 0 || !len( latest.respondBy ) ) {
				invalid( "respondBy", "Only an unanswered requisition with a day to respond by, and no deadline yet, can have one added." );
			}

			var made = variables.deadlines.add( arguments.firmId, arguments.user, {
				"matterId"         : matterId,
				"title"            : left( "Answer the court's requisition: #latest.details#", 255 ),
				"kind"             : "court",
				"dueOn"            : latest.respondBy,
				"sourceType"       : "correspondence",
				"sourceReference"  : left( "Requisition raised #latest.raisedOn#, #application.courtName# #application.courtReference#", 255 ),
				"remindDaysBefore" : reader.valueOf( arguments.input, "remindDaysBefore", "" )
			} );

			after = variables.requisitions.updateInFirm( arguments.firmId, current.id, arguments.version, { "deadlineId" : made.id } );
		}

		return after;
	}

	/**
	 * Keep the requisition's deadline in step: met once answered, moved with
	 * a new respond-by day, vacated when there is none. Only while it is open:
	 * one already met or vacated on the calendar is left as it is.
	 */
	private function followDeadline( required numeric firmId, required struct user, required struct requisition ){
		if ( !( arguments.requisition.deadlineId > 0 ) ) {
			return;
		}

		var due = variables.deadlines.requireDeadline( arguments.firmId, arguments.user, arguments.requisition.deadlineId );

		if ( due.status != "open" ) {
			return;
		}

		if ( len( arguments.requisition.answeredOn ) ) {
			variables.deadlines.markMet( arguments.firmId, arguments.user, due, due.version );
		} else if ( !len( arguments.requisition.respondBy ) ) {
			variables.deadlines.markVacated( arguments.firmId, arguments.user, due, due.version, { "reason" : "The court's requisition no longer gives a day to respond by." } );
		} else if ( arguments.requisition.respondBy != due.dueOn ) {
			variables.deadlines.moveDate( arguments.firmId, arguments.user, due, due.version, {
				"dueOn"  : arguments.requisition.respondBy,
				"reason" : "The day to respond to the court's requisition changed."
			} );
		}
	}

	private struct function changeRequisition(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct data
	){
		var current = getRequisition( arguments.firmId, arguments.user, arguments.id );
		var after   = {};

		if ( current.isEmpty() ) {
			throw( type = "Estates.NotFound", message = "No such requisition." );
		}

		var estateId = variables.applications.findInFirm( arguments.firmId, current.applicationId ).estateId;

		transaction {
			variables.estates.lockOpen( arguments.firmId, estateId, "change the requisition" );

			if ( len( variables.requisitions.findInFirm( arguments.firmId, current.id ).answeredOn ) ) {
				invalid( "answeredOn", "This requisition has already been answered." );
			}

			after = variables.requisitions.updateInFirm( arguments.firmId, current.id, arguments.version, arguments.data );

			if ( len( after.answeredOn ) && compare( after.answeredOn, after.raisedOn ) < 0 ) {
				invalid( "answeredOn", "It was raised on #after.raisedOn#." );
			}

			followDeadline( arguments.firmId, arguments.user, after );
		}

		return after;
	}

	private function invalid( required string field, required string message ){
		throw( type = variables.ERROR, message = arguments.message, extendedInfo = arguments.field );
	}

}
