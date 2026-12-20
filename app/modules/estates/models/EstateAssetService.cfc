/**
 * What an estate owns and owes (plan E03).
 *
 * - **An asset is never marked sold by hand.** It is realised or handed over
 *   by a journal, and is held again when that journal is reversed.
 * - **A valuation is never changed.** A later one is added, and the newest
 *   by date is the asset's value.
 * - **An asset outside the estate** (held jointly, or with its own nominated
 *   recipient) can be listed, but not sold or handed over by the estate.
 *   Whether an asset is outside it is the lawyer's decision.
 * - An entry made by mistake can be removed until a journal names it.
 */
component singleton {

	property name="assets"      inject="EstateAssetRepository@estates";
	property name="valuations"  inject="EstateValuationRepository@estates";
	property name="liabilities" inject="EstateLiabilityRepository@estates";
	property name="journals"    inject="EstateJournalRepository@estates";
	property name="ledger"      inject="EstateLedger@estates";
	property name="estates"     inject="EstateService@estates";
	property name="input"       inject="EstateInput@estates";
	property name="reader"      inject="ValueReader@clients";
	property name="money"       inject="Money@billing";

	variables.ERROR            = "Estates.InvalidAsset";
	variables.ASSET_FIELDS     = [
		{
			name    : "kind",
			choices : [ "real_property", "bank_account", "shares", "superannuation", "insurance", "vehicle", "personal", "business", "other" ]
		},
		{ name : "description", max : 500, mandatory : true },
		{ name : "reference", max : 255 },
		{ name : "ownershipNote", max : 1000 }
	];
	variables.LIABILITY_FIELDS = [
		{ name : "creditorName", max : 255, mandatory : true },
		{ name : "description", max : 500, mandatory : true },
		{ name : "note", max : 1000 }
	];
	variables.DEBT_STATUSES    = [ "claimed", "accepted", "rejected" ];

	/* -------------------------------------------------------------- assets */

	/** The asset with its valuations, value and status; {} when missing or hidden. */
	struct function getAsset( required numeric firmId, required struct user, required numeric id ){
		var record = variables.estates.partOf( arguments.firmId, arguments.user, variables.assets, arguments.id );

		return record.isEmpty() ? {} : byId( variables.ledger.assetsOf( arguments.firmId, record.estateId ), record.id );
	}

	/** @input estateId, kind, description, reference?, inEstate?, ownershipNote? */
	struct function createAsset( required numeric firmId, required struct user, required struct input ){
		var estate = variables.estates.requireFrom( arguments.firmId, arguments.user, arguments.input );
		var data   = variables.input.fields( arguments.input, variables.ASSET_FIELDS, variables.ERROR );
		var made   = {};

		data[ "estateId" ] = estate.id;
		data[ "inEstate" ] = readFlag( arguments.input, true );
		requireReason( data.inEstate, data.ownershipNote );

		transaction {
			variables.estates.lockOpen( arguments.firmId, estate.id, "add an asset" );
			made = variables.assets.insert( arguments.firmId, data );
		}

		return getAsset( arguments.firmId, arguments.user, made.id );
	}

	struct function updateAsset(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireAsset( arguments.firmId, arguments.user, arguments.id );
		var data    = variables.input.fields( arguments.input, variables.ASSET_FIELDS, variables.ERROR, false );

		data[ "inEstate" ] = readFlag( arguments.input, current.inEstate );
		requireReason( data.inEstate, structKeyExists( data, "ownershipNote" ) ? data.ownershipNote : current.ownershipNote );

		transaction {
			variables.estates.lockOpen( arguments.firmId, current.estateId, "change an asset" );

			if ( !data.inEstate && getAsset( arguments.firmId, arguments.user, current.id ).status != "held" ) {
				invalid( "inEstate", "The estate has already sold or handed over this asset." );
			}

			variables.assets.updateInFirm( arguments.firmId, current.id, arguments.version, data );
		}

		return getAsset( arguments.firmId, arguments.user, current.id );
	}

	/** Add a valuation. @input valuedOn, amount, basis, source */
	struct function value( required numeric firmId, required struct user, required numeric id, required struct input ){
		var current = requireAsset( arguments.firmId, arguments.user, arguments.id );
		var data    = variables.input.fields(
			arguments.input,
			[
				{ name : "valuedOn", day : "past", mandatory : true },
				{ name : "basis", choices : [ "date_of_death", "current", "estimate" ] },
				{ name : "source", max : 500, mandatory : true }
			],
			variables.ERROR
		);

		data[ "assetId" ]        = current.id;
		data[ "amount" ]         = variables.money.read( reader.valueOf( arguments.input, "amount" ), "amount", variables.ERROR, true );
		data[ "recordedByName" ] = left( arguments.user.name, 150 );

		transaction {
			variables.estates.lockOpen( arguments.firmId, current.estateId, "value an asset" );
			variables.valuations.insert( arguments.firmId, data );
		}

		return getAsset( arguments.firmId, arguments.user, current.id );
	}

	function removeAsset( required numeric firmId, required struct user, required numeric id ){
		var current = requireAsset( arguments.firmId, arguments.user, arguments.id );

		transaction {
			variables.estates.lockToRemove( arguments.firmId, current.estateId );
			refuseIfNamed( arguments.firmId, "asset_id", current.id );
			variables.assets.deleteInFirm( arguments.firmId, current.id );
		}
	}

	/* --------------------------------------------------------------- debts */

	/** The debt with what is paid and outstanding; {} when missing or hidden. */
	struct function getLiability( required numeric firmId, required struct user, required numeric id ){
		var record = variables.estates.partOf( arguments.firmId, arguments.user, variables.liabilities, arguments.id );

		return record.isEmpty() ? {} : byId( variables.ledger.debtsOf( arguments.firmId, record.estateId ), record.id );
	}

	/** @input estateId, creditorName, description, amount, status?, note? */
	struct function createLiability( required numeric firmId, required struct user, required struct input ){
		var estate = variables.estates.requireFrom( arguments.firmId, arguments.user, arguments.input );
		var data   = variables.input.fields( arguments.input, variables.LIABILITY_FIELDS, variables.ERROR );
		var made   = {};

		data[ "estateId" ] = estate.id;
		data[ "amount" ]   = variables.money.read( reader.valueOf( arguments.input, "amount" ), "amount", variables.ERROR );
		data[ "status" ]   = reader.readChoice( reader.valueOf( arguments.input, "status", "claimed" ), variables.DEBT_STATUSES, "status", variables.ERROR );
		refuseUnexplained( data.status, data.note );

		transaction {
			variables.estates.lockOpen( arguments.firmId, estate.id, "add a debt" );
			made = variables.liabilities.insert( arguments.firmId, data );
		}

		return getLiability( arguments.firmId, arguments.user, made.id );
	}

	/** Change a debt, or decide on it: accepted, or rejected with a note saying why. */
	struct function updateLiability(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireLiability( arguments.firmId, arguments.user, arguments.id );
		var data    = variables.input.fields( arguments.input, variables.LIABILITY_FIELDS, variables.ERROR, false );

		if ( structKeyExists( arguments.input, "amount" ) ) {
			data[ "amount" ] = variables.money.read( reader.valueOf( arguments.input, "amount" ), "amount", variables.ERROR );
		}

		if ( structKeyExists( arguments.input, "status" ) ) {
			data[ "status" ] = reader.readChoice( reader.valueOf( arguments.input, "status" ), variables.DEBT_STATUSES, "status", variables.ERROR );
		}

		transaction {
			variables.estates.lockOpen( arguments.firmId, current.estateId, "change a debt" );
			variables.liabilities.updateInFirm( arguments.firmId, current.id, arguments.version, data );

			var after = getLiability( arguments.firmId, arguments.user, current.id );

			refuseUnexplained( after.status, after.note );

			if ( variables.money.compareAmounts( after.amount, after.paid ) < 0 ) {
				invalid( "amount", "$#after.paid# of this debt has already been paid." );
			}

			if ( after.status == "rejected" && !variables.money.isZero( after.paid ) ) {
				invalid( "status", "Part of this debt has already been paid, so it cannot be rejected." );
			}
		}

		return after;
	}

	function removeLiability( required numeric firmId, required struct user, required numeric id ){
		var current = requireLiability( arguments.firmId, arguments.user, arguments.id );

		transaction {
			variables.estates.lockToRemove( arguments.firmId, current.estateId );
			refuseIfNamed( arguments.firmId, "liability_id", current.id );
			variables.liabilities.deleteInFirm( arguments.firmId, current.id );
		}
	}

	/* ----------------------------------------------------------- internals */

	private struct function byId( required array records, required numeric id ){
		for ( var record in arguments.records ) {
			if ( record.id == arguments.id ) {
				return record;
			}
		}

		return {};
	}

	private struct function requireAsset( required numeric firmId, required struct user, required numeric id ){
		var found = getAsset( arguments.firmId, arguments.user, arguments.id );

		if ( found.isEmpty() ) {
			throw( type = "Estates.NotFound", message = "No such asset." );
		}

		return found;
	}

	private struct function requireLiability( required numeric firmId, required struct user, required numeric id ){
		var found = getLiability( arguments.firmId, arguments.user, arguments.id );

		if ( found.isEmpty() ) {
			throw( type = "Estates.NotFound", message = "No such debt." );
		}

		return found;
	}

	private function refuseIfNamed( required numeric firmId, required string column, required numeric id ){
		if ( variables.journals.names( arguments.firmId, arguments.column, arguments.id ) ) {
			throw( type = "Estates.RecordInUse", message = "The estate account has entries about this, so it stays on the record." );
		}
	}

	private function requireReason( required boolean inEstate, required string reason ){
		if ( !arguments.inEstate && !len( arguments.reason ) ) {
			invalid( "ownershipNote", "Say why this is not part of the estate." );
		}
	}

	private function refuseUnexplained( required string status, required string reason ){
		if ( arguments.status == "rejected" && !len( arguments.reason ) ) {
			invalid( "note", "Say why this debt is rejected." );
		}
	}

	private boolean function readFlag( required struct input, required boolean current ){
		if ( !structKeyExists( arguments.input, "inEstate" ) ) {
			return arguments.current;
		}

		var given = reader.valueOf( arguments.input, "inEstate" );

		if ( !isSimpleValue( given ) || !isBoolean( given ) ) {
			invalid( "inEstate", "Say yes or no." );
		}

		return given ? true : false;
	}

	private function invalid( required string field, required string message ){
		throw( type = variables.ERROR, message = arguments.message, extendedInfo = arguments.field );
	}

}
