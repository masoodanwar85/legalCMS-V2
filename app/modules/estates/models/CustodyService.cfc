/**
 * The safe custody register: original documents the firm holds, where each
 * one is, and who it was handed to.
 *
 * - **Handed over once.** A released record is finished. A document that
 *   comes back is a new record.
 * - **A legal hold keeps the original.** Nothing is released while its matter
 *   is held.
 * - **Releasing works on a closed matter**, because people come for their
 *   will years later. Receiving a document needs an open one, so that closing
 *   can say what is still held.
 *
 * Who may collect a document is the firm's judgement: the authority relied on
 * is recorded, not checked.
 */
component singleton {

	property name="records"  inject="CustodyRepository@estates";
	property name="wills"    inject="WillRepository@estates";
	property name="input"    inject="EstateInput@estates";
	property name="walls"    inject="MatterAccessService@matters";
	property name="holds"    inject="LegalHoldService@matters";
	property name="timeline" inject="MatterEventRepository@matters";
	property name="reader"   inject="ValueReader@clients";

	variables.ERROR    = "Estates.InvalidCustody";
	variables.STATUSES = [ "held", "released" ];
	variables.FIELDS   = [
		{ name : "kind", choices : [ "will", "codicil", "power_of_attorney", "deed", "grant", "other" ] },
		{ name : "description", max : 500, mandatory : true },
		{ name : "ownerName", max : 255, mandatory : true },
		{ name : "packetReference", max : 100 },
		{ name : "location", max : 255, mandatory : true },
		{ name : "receivedOn", day : "past", mandatory : true },
		{ name : "receivedFrom", max : 255, mandatory : true }
	];

	numeric function count( required numeric firmId, required struct user, required struct input ){
		return variables.records.countSearch( arguments.firmId, val( arguments.user.id ), variables.input.filters( arguments.input, variables.STATUSES, variables.ERROR ) );
	}

	/** @input q, status, matterId */
	array function list( required numeric firmId, required struct user, required struct input, numeric limit = 25, numeric offset = 0 ){
		return variables.records.search(
			arguments.firmId,
			val( arguments.user.id ),
			variables.input.filters( arguments.input, variables.STATUSES, variables.ERROR ),
			arguments.limit,
			arguments.offset
		);
	}

	struct function get( required numeric firmId, required struct user, required numeric id ){
		var record = arguments.id > 0 ? variables.records.findInFirm( arguments.firmId, arguments.id ) : {};

		return record.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, record.matterId ) ? {} : record;
	}

	/** @input matterId, willId?, kind, description, ownerName, location, receivedOn, receivedFrom, packetReference? */
	struct function create( required numeric firmId, required struct user, required struct input ){
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );
		var willId   = reader.readId( reader.valueOf( arguments.input, "willId" ), "willId", variables.ERROR );
		var data     = variables.input.fields( arguments.input, variables.FIELDS, variables.ERROR );
		var made     = {};

		variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		if ( willId > 0 ) {
			var will = variables.wills.findInFirm( arguments.firmId, willId );

			if ( will.isEmpty() || will.matterId != matterId ) {
				invalid( "willId", "Choose a will of this matter." );
			}
		}

		structAppend( data, {
			"matterId"        : matterId,
			"willId"          : willId,
			"status"          : "held",
			"createdByUserId" : val( arguments.user.id ),
			"createdByName"   : left( arguments.user.name, 150 )
		} );

		transaction {
			variables.walls.requireOpen( arguments.firmId, matterId, variables.ERROR, "take a document into safe custody" );
			made = variables.records.insert( arguments.firmId, data );
			note( arguments.firmId, arguments.user, matterId, "Original taken into safe custody: #data.description#" );
		}

		return made;
	}

	/** Correct a record, or say where the document has moved to. @input any field of create() except matterId and willId */
	struct function update(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireHeld( arguments.firmId, arguments.user, arguments.id );

		return variables.records.updateInFirm(
			arguments.firmId,
			current.id,
			arguments.version,
			variables.input.fields( arguments.input, variables.FIELDS, variables.ERROR, false )
		);
	}

	/** @input releasedOn, releasedTo, releaseAuthority */
	struct function release(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireHeld( arguments.firmId, arguments.user, arguments.id );
		var after   = {};
		var data    = variables.input.fields(
			arguments.input,
			[
				{ name : "releasedOn", day : "past", mandatory : true },
				{ name : "releasedTo", max : 255, mandatory : true },
				{ name : "releaseAuthority", max : 1000, mandatory : true }
			],
			variables.ERROR
		);

		if ( compare( data.releasedOn, current.receivedOn ) < 0 ) {
			invalid( "releasedOn", "It was received on #current.receivedOn#." );
		}

		data[ "status" ]         = "released";
		data[ "releasedByName" ] = left( arguments.user.name, 150 );

		transaction {
			variables.holds.requireNotHeld( arguments.firmId, [ current.matterId ] );
			after = variables.records.updateInFirm( arguments.firmId, current.id, arguments.version, data );
			note( arguments.firmId, arguments.user, current.matterId, "Original released from safe custody: #current.description#" );
		}

		return after;
	}

	/* ----------------------------------------------------------- internals */

	private struct function requireHeld( required numeric firmId, required struct user, required numeric id ){
		var found = get( arguments.firmId, arguments.user, arguments.id );

		if ( found.isEmpty() ) {
			throw( type = "Estates.NotFound", message = "No such custody record." );
		}

		if ( found.status != "held" ) {
			invalid( "status", "This document was released on #found.releasedOn#. If it came back, record it again." );
		}

		return found;
	}

	private function note( required numeric firmId, required struct user, required numeric matterId, required string summary ){
		variables.timeline.add( arguments.firmId, arguments.matterId, "custody", arguments.summary, "", val( arguments.user.id ), arguments.user.name );
	}

	private function invalid( required string field, required string message ){
		throw( type = variables.ERROR, message = arguments.message, extendedInfo = arguments.field );
	}

}
