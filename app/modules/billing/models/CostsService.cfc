/**
 * Legal costs (plan module C01): fee earners' rates, how each matter is
 * charged, estimates, disclosures and costs agreements.
 *
 * **Nothing here decides what the law requires.** When costs must be
 * disclosed, what a disclosure or agreement must say, and when an estimate
 * must be revised are questions for the firm under the Legal Profession
 * Uniform Law and its rules; they have not been verified for this product.
 * These records keep what the firm did and when, with the document that
 * proves it.
 *
 * - A rate or a charging rule starts on a date and is never edited: a change
 *   is a new one from a later date, so a time entry already recorded keeps
 *   the rate it was charged at.
 * - Estimates are numbered and never edited; the latest is the one in use.
 * - A costs agreement is drafted, then signed once. Signing one supersedes
 *   the matter's earlier signed agreement.
 */
component singleton {

	property name="rates"       inject="StaffRateRepository@billing";
	property name="rules"       inject="ChargingRuleRepository@billing";
	property name="estimates"   inject="CostEstimateRepository@billing";
	property name="disclosures" inject="CostDisclosureRepository@billing";
	property name="agreements"  inject="CostAgreementRepository@billing";
	property name="staff"       inject="StaffRepository@core";
	property name="documents"   inject="DocumentRepository@documents";
	property name="walls"       inject="MatterAccessService@matters";
	property name="timeline"    inject="MatterEventRepository@matters";
	property name="reader"      inject="ValueReader@clients";
	property name="money"       inject="Money@billing";
	property name="clock"       inject="Clock@billing";
	property name="settings"    inject="coldbox:moduleSettings:billing";

	variables.ERROR   = "Billing.InvalidCosts";
	variables.STATE   = "Billing.InvalidState";
	variables.BASES   = [ "hourly", "fixed_fee" ];
	variables.METHODS = [ "letter", "email", "in_person", "other" ];

	/* ----------------------------------------------------------- rates */

	array function listRates( required numeric firmId, required struct input ){
		var staffId = reader.readId( reader.valueOf( arguments.input, "staffId" ), "staffId", variables.ERROR );

		return variables.rates.listWithNames( arguments.firmId, staffId );
	}

	/** @input staffId, effectiveFrom, hourlyRate, note? */
	struct function createRate( required numeric firmId, required struct user, required struct input ){
		var staffId = reader.readId( reader.valueOf( arguments.input, "staffId" ), "staffId", variables.ERROR );

		if ( staffId == 0 || variables.staff.findInFirm( arguments.firmId, staffId ).isEmpty() ) {
			throw( type = variables.ERROR, message = "Choose a staff member of this firm.", extendedInfo = "staffId" );
		}

		return variables.rates.insert( arguments.firmId, {
			"staffId"         : staffId,
			"effectiveFrom"   : reader.readDate( reader.valueOf( arguments.input, "effectiveFrom" ), "effectiveFrom", variables.ERROR, true ),
			"hourlyRate"      : variables.money.read( reader.valueOf( arguments.input, "hourlyRate" ), "hourlyRate", variables.ERROR, true ),
			"note"            : reader.readText( reader.valueOf( arguments.input, "note" ), "note", 500, variables.ERROR ),
			"createdByUserId" : val( arguments.user.id ),
			"createdByName"   : arguments.user.name
		} );
	}

	/** The fee earner's rate on a date, or {} when none has started. */
	struct function rateOn( required numeric firmId, required numeric staffId, required string onDate ){
		return variables.rates.inEffectOn( arguments.firmId, { "staff_id" : arguments.staffId }, arguments.onDate );
	}

	/* ----------------------------------------------------------- charging rules */

	array function listRules( required numeric firmId, required struct user, required numeric matterId ){
		variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		return variables.rules.forMatter( arguments.firmId, arguments.matterId );
	}

	/** The matter's rule on a date, or {} when none has started (charged hourly at staff rates). */
	struct function ruleOn( required numeric firmId, required numeric matterId, required string onDate ){
		return variables.rules.inEffectOn( arguments.firmId, { "matter_id" : arguments.matterId }, arguments.onDate );
	}

	/** @input matterId, effectiveFrom, basis, billingUnitMinutes?, hourlyRate?, fixedFeeAmount?, note? */
	struct function createRule( required numeric firmId, required struct user, required struct input ){
		var matterId = requireMatter( arguments.firmId, arguments.user, arguments.input );
		var basis    = reader.readChoice( reader.valueOf( arguments.input, "basis" ), variables.BASES, "basis", variables.ERROR );
		var unit     = readUnit( reader.valueOf( arguments.input, "billingUnitMinutes", variables.settings.billingUnitMinutes ) );
		var rate     = trim( toString( reader.valueOf( arguments.input, "hourlyRate" ) ) );
		var fee      = trim( toString( reader.valueOf( arguments.input, "fixedFeeAmount" ) ) );

		if ( len( rate ) ) {
			rate = variables.money.read( rate, "hourlyRate", variables.ERROR, true );
		}

		if ( basis == "fixed_fee" ) {
			fee = variables.money.read( fee, "fixedFeeAmount", variables.ERROR );
		} else if ( len( fee ) ) {
			throw( type = variables.ERROR, message = "Only a fixed fee rule has a fixed fee amount.", extendedInfo = "fixedFeeAmount" );
		}

		var made = variables.rules.insert( arguments.firmId, {
			"matterId"           : matterId,
			"effectiveFrom"      : reader.readDate( reader.valueOf( arguments.input, "effectiveFrom" ), "effectiveFrom", variables.ERROR, true ),
			"basis"              : basis,
			"billingUnitMinutes" : unit,
			"hourlyRate"         : rate,
			"fixedFeeAmount"     : fee,
			"note"               : reader.readText( reader.valueOf( arguments.input, "note" ), "note", 500, variables.ERROR ),
			"createdByUserId"    : val( arguments.user.id ),
			"createdByName"      : arguments.user.name
		} );

		var described = basis == "fixed_fee" ? "fixed fee of $" & made.fixedFeeAmount : "hourly";

		note( arguments.firmId, arguments.user, matterId, "Charging rule from #made.effectiveFrom#: #described#" );

		return made;
	}

	/* ----------------------------------------------------------- estimates */

	array function listEstimates( required numeric firmId, required struct user, required numeric matterId ){
		variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		return variables.estimates.forMatter( arguments.firmId, arguments.matterId );
	}

	struct function latestEstimate( required numeric firmId, required numeric matterId ){
		return variables.estimates.latestFor( arguments.firmId, arguments.matterId );
	}

	/** @input matterId, amountExGst, basis, providedOn? (today) */
	struct function createEstimate( required numeric firmId, required struct user, required struct input ){
		var matterId = requireMatter( arguments.firmId, arguments.user, arguments.input );
		var data     = {
			"matterId"        : matterId,
			"amountExGst"     : variables.money.read( reader.valueOf( arguments.input, "amountExGst" ), "amountExGst", variables.ERROR, true ),
			"basis"           : reader.readText( reader.valueOf( arguments.input, "basis" ), "basis", 5000, variables.ERROR, true ),
			"providedOn"      : readDayOrToday( arguments.input, "providedOn" ),
			"createdByUserId" : val( arguments.user.id ),
			"createdByName"   : arguments.user.name
		};
		var made = {};

		transaction {
			data[ "versionNumber" ] = variables.estimates.nextVersionNumber( arguments.firmId, matterId );
			made = variables.estimates.insert( arguments.firmId, data );
			note( arguments.firmId, arguments.user, matterId, "Costs estimate #made.versionNumber#: $#made.amountExGst# plus GST" );
		}

		return made;
	}

	/* ----------------------------------------------------------- disclosures */

	array function listDisclosures( required numeric firmId, required struct user, required numeric matterId ){
		variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		return variables.disclosures.forMatter( arguments.firmId, arguments.matterId );
	}

	/** @input matterId, disclosedOn, disclosureMethod, recipientName, costEstimateId?, documentId?, summary? */
	struct function createDisclosure( required numeric firmId, required struct user, required struct input ){
		var matterId   = requireMatter( arguments.firmId, arguments.user, arguments.input );
		var estimateId = reader.readId( reader.valueOf( arguments.input, "costEstimateId" ), "costEstimateId", variables.ERROR );

		if ( estimateId > 0 ) {
			var estimate = variables.estimates.findInFirm( arguments.firmId, estimateId );

			if ( estimate.isEmpty() || estimate.matterId != matterId ) {
				throw( type = variables.ERROR, message = "Choose an estimate of this matter.", extendedInfo = "costEstimateId" );
			}
		}

		var made = variables.disclosures.insert( arguments.firmId, {
			"matterId"        : matterId,
			"disclosedOn"     : reader.readDate( reader.valueOf( arguments.input, "disclosedOn" ), "disclosedOn", variables.ERROR, true ),
			"disclosureMethod" : reader.readChoice( reader.valueOf( arguments.input, "disclosureMethod" ), variables.METHODS, "disclosureMethod", variables.ERROR ),
			"recipientName"   : reader.readText( reader.valueOf( arguments.input, "recipientName" ), "recipientName", 255, variables.ERROR, true ),
			"costEstimateId"  : estimateId,
			"documentId"      : readMatterDocument( arguments.firmId, matterId, arguments.input ),
			"summary"         : reader.readText( reader.valueOf( arguments.input, "summary" ), "summary", 5000, variables.ERROR ),
			"createdByUserId" : val( arguments.user.id ),
			"createdByName"   : arguments.user.name
		} );

		note( arguments.firmId, arguments.user, matterId, "Costs disclosure recorded: #made.disclosureMethod# to #made.recipientName# on #made.disclosedOn#" );

		return made;
	}

	/* ----------------------------------------------------------- agreements */

	array function listAgreements( required numeric firmId, required struct user, required numeric matterId ){
		variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		return variables.agreements.forMatter( arguments.firmId, arguments.matterId );
	}

	/** The agreement, or {} when it is not there or not visible. */
	struct function getAgreement( required numeric firmId, required struct user, required numeric id ){
		var found = arguments.id > 0 ? variables.agreements.findInFirm( arguments.firmId, arguments.id ) : {};

		if ( found.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, found.matterId ) ) {
			return {};
		}

		return found;
	}

	/** @input matterId, title, termsSummary?, documentId? */
	struct function createAgreement( required numeric firmId, required struct user, required struct input ){
		var matterId = requireMatter( arguments.firmId, arguments.user, arguments.input );
		var data     = {
			"matterId"        : matterId,
			"title"           : reader.readText( reader.valueOf( arguments.input, "title" ), "title", 255, variables.ERROR, true ),
			"termsSummary"    : reader.readText( reader.valueOf( arguments.input, "termsSummary" ), "termsSummary", 5000, variables.ERROR ),
			"documentId"      : readMatterDocument( arguments.firmId, matterId, arguments.input ),
			"status"          : "draft",
			"createdByUserId" : val( arguments.user.id ),
			"createdByName"   : arguments.user.name
		};
		var made = {};

		transaction {
			data[ "versionNumber" ] = variables.agreements.nextVersionNumber( arguments.firmId, matterId );
			made = variables.agreements.insert( arguments.firmId, data );
		}

		return made;
	}

	/** A draft only. @input title?, termsSummary?, documentId? */
	struct function updateAgreement(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireDraftAgreement( arguments.firmId, arguments.user, arguments.id );
		var data    = {};

		if ( structKeyExists( arguments.input, "title" ) ) {
			data[ "title" ] = reader.readText( arguments.input.title, "title", 255, variables.ERROR, true );
		}

		if ( structKeyExists( arguments.input, "termsSummary" ) ) {
			data[ "termsSummary" ] = reader.readText( arguments.input.termsSummary, "termsSummary", 5000, variables.ERROR );
		}

		if ( structKeyExists( arguments.input, "documentId" ) ) {
			data[ "documentId" ] = readMatterDocument( arguments.firmId, current.matterId, arguments.input );
		}

		return variables.agreements.updateInFirm( arguments.firmId, current.id, arguments.version, data );
	}

	/**
	 * Record that the client signed. Once only; the matter's earlier signed
	 * agreement is superseded.
	 *
	 * @input signedOn, signedByName, evidenceNote?
	 */
	struct function signAgreement(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current  = requireDraftAgreement( arguments.firmId, arguments.user, arguments.id );
		var signedOn = reader.readDate( reader.valueOf( arguments.input, "signedOn" ), "signedOn", variables.ERROR, true );

		if ( compare( signedOn, variables.clock.today() ) > 0 ) {
			throw( type = variables.ERROR, message = "The signing date cannot be in the future.", extendedInfo = "signedOn" );
		}

		var data = {
			"status"                 : "signed",
			"signedOn"               : signedOn,
			"signedByName"           : reader.readText( reader.valueOf( arguments.input, "signedByName" ), "signedByName", 255, variables.ERROR, true ),
			"evidenceNote"           : reader.readText( reader.valueOf( arguments.input, "evidenceNote" ), "evidenceNote", 1000, variables.ERROR ),
			"recordedSignedByUserId" : val( arguments.user.id ),
			"recordedSignedByName"   : arguments.user.name
		};
		var signed = {};

		transaction {
			signed = variables.agreements.updateInFirm( arguments.firmId, current.id, arguments.version, data );
			variables.agreements.supersedeOthers( arguments.firmId, current.matterId, current.id );
			note( arguments.firmId, arguments.user, current.matterId, "Costs agreement #signed.versionNumber# signed by #signed.signedByName# on #signed.signedOn#" );
		}

		return signed;
	}

	/** The matter's signed agreement in force, or {}. */
	struct function currentAgreement( required numeric firmId, required numeric matterId ){
		for ( var agreement in variables.agreements.forMatter( arguments.firmId, arguments.matterId ) ) {
			if ( agreement.status == "signed" ) {
				return agreement;
			}
		}

		return {};
	}

	/* ----------------------------------------------------------- internals */

	private numeric function requireMatter( required numeric firmId, required struct user, required struct input ){
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );

		if ( matterId == 0 ) {
			throw( type = variables.ERROR, message = "This field is required.", extendedInfo = "matterId" );
		}

		variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		return matterId;
	}

	private struct function requireDraftAgreement( required numeric firmId, required struct user, required numeric id ){
		var current = getAgreement( arguments.firmId, arguments.user, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Billing.NotFound", message = "No such costs agreement." );
		}

		if ( current.status != "draft" ) {
			throw( type = variables.STATE, message = "Only a draft agreement can be changed or signed. Make a new version instead." );
		}

		return current;
	}

	/** A document id on this matter, or 0 when none was given. */
	private numeric function readMatterDocument( required numeric firmId, required numeric matterId, required struct input ){
		var documentId = reader.readId( reader.valueOf( arguments.input, "documentId" ), "documentId", variables.ERROR );

		if ( documentId == 0 ) {
			return 0;
		}

		var document = variables.documents.findInFirm( arguments.firmId, documentId );

		if ( document.isEmpty() || document.matterId != arguments.matterId ) {
			throw( type = variables.ERROR, message = "Choose a document of this matter.", extendedInfo = "documentId" );
		}

		return documentId;
	}

	private numeric function readUnit( required any given ){
		var text = isSimpleValue( arguments.given ) ? trim( toString( arguments.given ) ) : "";

		if ( !reFind( "^[0-9]{1,2}$", text ) || val( text ) < 1 || val( text ) > 60 ) {
			throw( type = variables.ERROR, message = "A billing unit is 1 to 60 minutes.", extendedInfo = "billingUnitMinutes" );
		}

		return val( text );
	}

	private string function readDayOrToday( required struct input, required string field ){
		var day = reader.readDate( reader.valueOf( arguments.input, arguments.field ), arguments.field, variables.ERROR );

		return len( day ) ? day : variables.clock.today();
	}

	private function note( required numeric firmId, required struct user, required numeric matterId, required string summary ){
		variables.timeline.add(
			arguments.firmId,
			arguments.matterId,
			"billing",
			left( arguments.summary, 255 ),
			"",
			val( arguments.user.id ),
			arguments.user.name
		);
	}

}
