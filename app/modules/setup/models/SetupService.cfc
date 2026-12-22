/**
 * Practice areas, matter types and subtypes, and number sequences.
 *
 * The three classification lists behave alike (a name unique where it sits, a
 * short code unique in the firm, an active flag, no deletion while anything
 * hangs off it), so one set of methods serves them and `kind` picks the list.
 * Types sit under an area and subtypes under a type; the parent must belong to
 * the same firm, and an inactive parent cannot be given new children.
 *
 * Deleting something in use is refused here rather than by the database; see
 * the migration for why the keys cascade. Deactivate instead.
 */
component singleton {

	property name="jurisdictionRepository" inject="JurisdictionRepository@setup";
	property name="areas"                  inject="PracticeAreaRepository@setup";
	property name="types"                  inject="MatterTypeRepository@setup";
	property name="subtypes"               inject="MatterSubtypeRepository@setup";
	property name="sequences"              inject="NumberSequenceRepository@setup";

	variables.COMMON_FIELDS = {
		"name"        : { max : 150, required : true },
		"code"        : { max : 20 },
		"description" : { max : 255 },
		"isActive"    : { boolean : true }
	};

	// kind -> label, the parent field (if any) and what uses it.
	variables.KINDS = {
		"practiceArea" : {
			label   : "practice area",
			parent  : "",
			usedBy  : "matter types"
		},
		"matterType" : {
			label   : "matter type",
			parent  : "practiceAreaId",
			parentKind : "practiceArea",
			usedBy  : "subtypes, matters or a period for keeping files"
		},
		"matterSubtype" : {
			label   : "matter subtype",
			parent  : "matterTypeId",
			parentKind : "matterType",
			usedBy  : "records"
		}
	};

	/**
	 * The sequences every firm has, and how a new one starts. Matter numbers
	 * are used by the matters group, client numbers by clients, invoice and
	 * credit note numbers by billing.
	 *
	 * Not `variables.SEQUENCES`: CFML names are case-insensitive, so that
	 * would be the same variable as the injected `sequences` repository.
	 */
	variables.SEQUENCE_DEFAULTS = {
		"matter"      : { prefix : "M", padding : 5 },
		"client"      : { prefix : "C", padding : 5 },
		"invoice"     : { prefix : "INV", padding : 6 },
		"credit_note" : { prefix : "CN", padding : 6 }
	};

	array function listJurisdictions(){
		return variables.jurisdictionRepository.listAll();
	}

	/* ------------------------------------------- areas, types and subtypes */

	/**
	 * @parentId For types and subtypes, only those under this parent. 0 for all.
	 */
	array function list( required string kind, required numeric firmId, numeric parentId = 0 ){
		var definition = definitionOf( arguments.kind );
		var filters    = {};

		if ( len( definition.parent ) && arguments.parentId > 0 ) {
			filters[ columnOf( definition.parent ) ] = arguments.parentId;
		}

		return repositoryFor( arguments.kind ).listForFirm( firmId = arguments.firmId, filters = filters );
	}

	/**
	 * @return The record, or an empty struct when this firm has none with that id.
	 */
	struct function get( required string kind, required numeric firmId, required numeric id ){
		return repositoryFor( arguments.kind ).findInFirm( arguments.firmId, arguments.id );
	}

	/**
	 * @throws Setup.InvalidRecord   a field is missing or unusable (named in extendedInfo)
	 * @throws Records.AlreadyExists the name or code is already used
	 */
	struct function create( required string kind, required numeric firmId, required struct input ){
		var data = clean( arguments.kind, arguments.firmId, arguments.input, true, 0 );

		return repositoryFor( arguments.kind ).insert( arguments.firmId, data );
	}

	/**
	 * @throws Setup.NotFound
	 * @throws Setup.InvalidRecord
	 * @throws Persistence.Stale
	 */
	struct function update(
		required string kind,
		required numeric firmId,
		required numeric id,
		required numeric version,
		required struct input
	){
		var repository = repositoryFor( arguments.kind );
		var current    = repository.findInFirm( arguments.firmId, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Setup.NotFound", message = "No such #definitionOf( arguments.kind ).label#." );
		}

		var definition = definitionOf( arguments.kind );
		var keepParent = len( definition.parent ) ? val( current[ definition.parent ] ) : 0;

		return repository.updateInFirm(
			arguments.firmId,
			arguments.id,
			arguments.version,
			clean( arguments.kind, arguments.firmId, arguments.input, false, keepParent )
		);
	}

	/**
	 * @throws Setup.NotFound
	 * @throws Setup.RecordInUse while anything sits under it
	 */
	function delete( required string kind, required numeric firmId, required numeric id ){
		var repository = repositoryFor( arguments.kind );
		var definition = definitionOf( arguments.kind );

		if ( repository.findInFirm( arguments.firmId, arguments.id ).isEmpty() ) {
			throw( type = "Setup.NotFound", message = "No such #definition.label#." );
		}

		var uses = repository.countUses( arguments.firmId, arguments.id );

		if ( uses > 0 ) {
			throw(
				type    = "Setup.RecordInUse",
				message = "This #definition.label# has #definition.usedBy#. Make it inactive instead, or remove those first."
			);
		}

		repository.deleteInFirm( arguments.firmId, arguments.id );

		return this;
	}

	/* ---------------------------------------------------- number sequences */

	array function listSequences( required numeric firmId ){
		variables.sequences.ensure( arguments.firmId, variables.SEQUENCE_DEFAULTS );

		return variables.sequences.listForFirm( arguments.firmId );
	}

	struct function getSequence( required numeric firmId, required numeric id ){
		return variables.sequences.findInFirm( arguments.firmId, arguments.id );
	}

	/**
	 * Change how a sequence's numbers are formed.
	 *
	 * `nextValue` can only move forwards: moving it back would issue a number
	 * that has already been given to a matter or client.
	 *
	 * @throws Setup.NotFound
	 * @throws Setup.InvalidSequence
	 * @throws Persistence.Stale
	 */
	struct function updateSequence(
		required numeric firmId,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = variables.sequences.findInFirm( arguments.firmId, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Setup.NotFound", message = "No such number sequence." );
		}

		var data = {};

		if ( structKeyExists( arguments.input, "prefix" ) ) {
			var prefix = isSimpleValue( arguments.input.prefix ) ? trim( arguments.input.prefix ) : "";

			if ( !isSimpleValue( arguments.input.prefix ) || len( prefix ) > 20 ) {
				invalidSequence( "prefix", "Must be text of 20 characters or fewer." );
			}

			if ( len( prefix ) && !reFind( "^[A-Za-z0-9/\-\.]+$", prefix ) ) {
				invalidSequence( "prefix", "Use letters, digits, / - or . only." );
			}

			data[ "prefix" ] = prefix;
		}

		if ( structKeyExists( arguments.input, "padding" ) ) {
			var padding = arguments.input.padding;

			if ( !isWholeNumber( padding ) || val( padding ) < 1 || val( padding ) > 12 ) {
				invalidSequence( "padding", "Must be a whole number from 1 to 12." );
			}

			data[ "padding" ] = int( val( padding ) );
		}

		if ( structKeyExists( arguments.input, "nextValue" ) ) {
			var nextValue = arguments.input.nextValue;

			if ( !isWholeNumber( nextValue ) || val( nextValue ) < 1 ) {
				invalidSequence( "nextValue", "Must be a whole number of 1 or more." );
			}

			if ( val( nextValue ) < current.nextValue ) {
				invalidSequence(
					"nextValue",
					"Cannot go back below #current.nextValue#: a lower number may already have been issued."
				);
			}

			data[ "nextValue" ] = int( val( nextValue ) );
		}

		return variables.sequences.updateInFirm( arguments.firmId, arguments.id, arguments.version, data );
	}

	/**
	 * Issue the next number of a sequence, e.g. "M00042". Two concurrent
	 * callers never get the same number.
	 *
	 * Runs in its own transaction, or joins the caller's: a matter that fails
	 * to save after taking a number then rolls the counter back with it, so
	 * numbers are not skipped for nothing. Keep the caller's transaction short;
	 * every other request for the same sequence waits on it.
	 *
	 * @throws Setup.UnknownSequence
	 */
	string function nextNumber( required numeric firmId, required string sequenceKey ){
		if ( !structKeyExists( variables.SEQUENCE_DEFAULTS, arguments.sequenceKey ) ) {
			throw( type = "Setup.UnknownSequence", message = "No sequence called [#arguments.sequenceKey#]." );
		}

		variables.sequences.ensure( arguments.firmId, variables.SEQUENCE_DEFAULTS );

		var taken = {};

		transaction {
			taken = variables.sequences.takeNext( arguments.firmId, arguments.sequenceKey );
		}

		return format( taken.prefix, taken.padding, taken.value );
	}

	/**
	 * Take many numbers at once, past those that came from somewhere else (an
	 * import keeps the firm's old ones), so none of them is ever issued again.
	 * The counter only ever moves forward.
	 *
	 * Counted as old numbers: digits alone, or the sequence's own prefix and
	 * digits. Any other style ("2019/0043") cannot clash with one issued here.
	 *
	 * For long work: call it before the caller's transaction, not inside, so
	 * others can go on taking numbers. If that work then fails, these are
	 * skipped.
	 *
	 * @return the numbers, in order; [] when howMany is 0
	 */
	array function reserveNumbers( required numeric firmId, required string sequenceKey, required array numbers, required numeric howMany ){
		var highest = highestOf( sequenceOf( arguments.firmId, arguments.sequenceKey ), arguments.numbers );
		var taken   = {};
		var issued  = [];

		transaction {
			taken = variables.sequences.takeMany( arguments.firmId, arguments.sequenceKey, highest + 1, arguments.howMany );
		}

		for ( var n = 0; n < arguments.howMany; n++ ) {
			issued.append( format( taken.prefix, taken.padding, taken.value + n ) );
		}

		return issued;
	}

	/** The first number `reserveNumbers` would give, without taking it. */
	string function nextAfter( required numeric firmId, required string sequenceKey, required array numbers ){
		var sequence = sequenceOf( arguments.firmId, arguments.sequenceKey );

		return format( sequence.prefix, sequence.padding, max( sequence.nextValue, highestOf( sequence, arguments.numbers ) + 1 ) );
	}

	/**
	 * How a number looks: prefix, then the value zero-padded. A value longer
	 * than the padding is not cut: 123456 with padding 5 is "123456".
	 */
	string function format( required string prefix, required numeric padding, required numeric value ){
		var digits = toString( arguments.value );

		if ( len( digits ) < arguments.padding ) {
			digits = repeatString( "0", arguments.padding - len( digits ) ) & digits;
		}

		return arguments.prefix & digits;
	}

	/* ----------------------------------------------------------- internals */

	private struct function sequenceOf( required numeric firmId, required string sequenceKey ){
		var key = arguments.sequenceKey;

		return listSequences( arguments.firmId ).filter( ( s ) => s.key == key )[ 1 ];
	}

	private numeric function highestOf( required struct sequence, required array numbers ){
		var highest = 0;
		var prefix  = arguments.sequence.prefix;

		for ( var number in arguments.numbers ) {
			var digits = len( prefix ) && left( number, len( prefix ) ) == prefix
				? mid( number, len( prefix ) + 1, len( number ) )
				: number;

			// Up to nine digits: a longer one is an account number, not a count.
			if ( reFind( "^0*[0-9]{1,9}$", digits ) ) {
				highest = max( highest, val( digits ) );
			}
		}

		return highest;
	}

	private struct function definitionOf( required string kind ){
		if ( !structKeyExists( variables.KINDS, arguments.kind ) ) {
			throw( type = "Setup.UnknownKind", message = "Unknown kind [#arguments.kind#]." );
		}

		return variables.KINDS[ arguments.kind ];
	}

	private function repositoryFor( required string kind ){
		switch ( arguments.kind ) {
			case "practiceArea":
				return variables.areas;
			case "matterType":
				return variables.types;
			case "matterSubtype":
				return variables.subtypes;
		}

		throw( type = "Setup.UnknownKind", message = "Unknown kind [#arguments.kind#]." );
	}

	private string function columnOf( required string key ){
		return lCase( reReplace( arguments.key, "([A-Z])", "_\1", "all" ) );
	}

	/**
	 * Only the fields the kind accepts, trimmed and checked.
	 *
	 * @isCreate      Required fields must be present on a create; on an update
	 *                only what was sent is checked.
	 * @currentParent On an update, the parent the record has now: keeping it is
	 *                allowed even if it has since been made inactive.
	 */
	private struct function clean(
		required string kind,
		required numeric firmId,
		required struct input,
		required boolean isCreate,
		required numeric currentParent
	){
		var definition = definitionOf( arguments.kind );
		var data       = {};

		for ( var field in variables.COMMON_FIELDS ) {
			var rule = variables.COMMON_FIELDS[ field ];

			if ( !structKeyExists( arguments.input, field ) ) {
				if ( arguments.isCreate && ( rule.required ?: false ) ) {
					invalid( field, "This field is required." );
				}
				continue;
			}

			var given = arguments.input[ field ];

			if ( rule.boolean ?: false ) {
				if ( !isSimpleValue( given ) || !isBoolean( given ) ) {
					invalid( field, "Must be true or false." );
				}
				data[ field ] = given ? true : false;
				continue;
			}

			if ( !isSimpleValue( given ) ) {
				invalid( field, "Must be text." );
			}

			var text = trim( given );

			if ( ( rule.required ?: false ) && !len( text ) ) {
				invalid( field, "This field is required." );
			}

			if ( len( text ) > rule.max ) {
				invalid( field, "Must be #rule.max# characters or fewer." );
			}

			data[ field ] = text;
		}

		if ( len( definition.parent ) ) {
			var parentField = definition.parent;

			if ( structKeyExists( arguments.input, parentField ) ) {
				data[ parentField ] = checkedParent(
					definition,
					arguments.firmId,
					arguments.input[ parentField ],
					arguments.currentParent
				);
			} else if ( arguments.isCreate ) {
				invalid( parentField, "This field is required." );
			}
		}

		return data;
	}

	/**
	 * The parent id, once it is known to be this firm's and usable.
	 */
	private numeric function checkedParent(
		required struct definition,
		required numeric firmId,
		required any given,
		required numeric currentParent
	){
		var field       = arguments.definition.parent;
		var parentLabel = definitionOf( arguments.definition.parentKind ).label;

		if ( !isWholeNumber( arguments.given ) || val( arguments.given ) < 1 ) {
			invalid( field, "Choose a #parentLabel#." );
		}

		var parentId = int( val( arguments.given ) );

		if ( parentId == arguments.currentParent ) {
			return parentId;
		}

		// Another firm's id reads as "no such", the same as one that never existed.
		var parent = repositoryFor( arguments.definition.parentKind ).findInFirm( arguments.firmId, parentId );

		if ( parent.isEmpty() ) {
			invalid( field, "No such #parentLabel#." );
		}

		if ( !parent.isActive ) {
			invalid( field, "That #parentLabel# is inactive. Make it active first, or choose another." );
		}

		return parentId;
	}

	private boolean function isWholeNumber( required any given ){
		return isSimpleValue( arguments.given ) && reFind( "^\s*[0-9]+\s*$", arguments.given ) > 0;
	}

	private function invalid( required string field, required string message ){
		throw( type = "Setup.InvalidRecord", message = arguments.message, extendedInfo = arguments.field );
	}

	private function invalidSequence( required string field, required string message ){
		throw( type = "Setup.InvalidSequence", message = arguments.message, extendedInfo = arguments.field );
	}

}
