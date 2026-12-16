/**
 * A firm-owned table read and written as plain structs.
 *
 * For the firm's own reference records (offices, departments, job titles,
 * staff, certificates): rows with a handful of columns and no behaviour worth
 * an entity class. A subclass names its table and fields; this does the
 * firm-scoped reads, the versioned update and the column <-> camelCase mapping
 * once, so five repositories do not carry five copies of it.
 *
 *     variables.TABLE  = "departments";
 *     variables.FIELDS = [
 *         { column : "name",        key : "name",        type : "string" },
 *         { column : "description", key : "description", type : "string" },
 *         { column : "is_active",   key : "isActive",    type : "bool" }
 *     ];
 *
 * Types: `string` (empty is stored as NULL), `bool`, `date` (`yyyy-mm-dd`),
 * `datetime` (`yyyy-mm-dd HH:nn`, shown as ISO 8601), `int` (empty is NULL),
 * `id` (0 or empty is stored as NULL), `money` (a DECIMAL column: bound as an
 * exact decimal from its text, shown as a string with two decimals, "1234.50",
 * so no amount ever passes through a floating-point number).
 *
 * Every read takes the firm id. There is deliberately no unscoped `findById`:
 * a lookup that forgets the firm is how one firm sees another's staff list.
 */
component extends="core.models.persistence.BaseRepository" {

	variables.TABLE    = "";
	variables.FIELDS   = [];
	variables.ORDER_BY = [ "name" ];

	/**
	 * @return The record, or an empty struct when the firm has no such row.
	 */
	struct function findInFirm( required numeric firmId, required numeric id ){
		var row = variables.query
			.from( variables.TABLE )
			.select( selectColumns() )
			.where( "id", arguments.id )
			.where( "firm_id", arguments.firmId )
			.first();

		return row.isEmpty() ? {} : toRecord( row );
	}

	/**
	 * @limit   0 for every row.
	 * @filters column -> value, ANDed: `{ practice_area_id : 4 }`. Columns come
	 *          from the calling code, never from a request.
	 */
	array function listForFirm(
		required numeric firmId,
		numeric limit  = 0,
		numeric offset = 0,
		struct filters = {}
	){
		var q = variables.query
			.from( variables.TABLE )
			.select( selectColumns() )
			.where( "firm_id", arguments.firmId );

		for ( var column in arguments.filters ) {
			q.where( column, arguments.filters[ column ] );
		}

		for ( var column in variables.ORDER_BY ) {
			q.orderBy( column );
		}

		q.orderBy( "id" );

		if ( arguments.limit > 0 ) {
			q.limit( arguments.limit ).offset( arguments.offset );
		}

		var records = [];

		// A loop rather than `.map()` calling a method of this component from a
		// closure: one less ACF scoping question.
		for ( var row in q.get() ) {
			records.append( toRecord( row ) );
		}

		return records;
	}

	numeric function countForFirm( required numeric firmId ){
		return variables.query.from( variables.TABLE ).where( "firm_id", arguments.firmId ).count();
	}

	/**
	 * Which of these ids belong to the firm. Used to refuse another firm's id
	 * with a clear message before the composite foreign key refuses it.
	 */
	array function idsInFirm( required numeric firmId, required array ids ){
		if ( arguments.ids.isEmpty() ) {
			return [];
		}

		var found = [];

		for ( var row in variables.query
			.from( variables.TABLE )
			.select( [ "id" ] )
			.where( "firm_id", arguments.firmId )
			.whereIn( "id", arguments.ids )
			.get() ) {
			found.append( val( row.id ) );
		}

		return found;
	}

	/**
	 * @data camelCase keys, as named in FIELDS. Missing keys take the column default.
	 *
	 * @return The stored record.
	 */
	struct function insert( required numeric firmId, required struct data ){
		var stamp  = now();
		var values = bindValues( arguments.data );

		values[ "firm_id" ]    = arguments.firmId;
		values[ "created_at" ] = { value : stamp, cfsqltype : "cf_sql_timestamp" };
		values[ "updated_at" ] = { value : stamp, cfsqltype : "cf_sql_timestamp" };

		var result = "";

		try {
			result = variables.query.from( variables.TABLE ).insert( values );
		} catch ( any e ) {
			rethrowTranslated( e );
		}

		return findInFirm( arguments.firmId, generatedKey( result, variables.TABLE ) );
	}

	/**
	 * Change the fields given, if the row is still at `version`.
	 *
	 * @throws Persistence.Stale when someone saved it since.
	 */
	struct function updateInFirm(
		required numeric firmId,
		required numeric id,
		required numeric version,
		required struct data
	){
		var values = bindValues( arguments.data );

		values[ "updated_at" ] = { value : now(), cfsqltype : "cf_sql_timestamp" };

		try {
			updateVersioned(
				table   = variables.TABLE,
				id      = arguments.id,
				version = arguments.version,
				values  = values
			);
		} catch ( any e ) {
			rethrowTranslated( e );
		}

		return findInFirm( arguments.firmId, arguments.id );
	}

	function deleteInFirm( required numeric firmId, required numeric id ){
		variables.query
			.from( variables.TABLE )
			.where( "id", arguments.id )
			.where( "firm_id", arguments.firmId )
			.delete();

		return this;
	}

	/* ----------------------------------------------------------- internals */

	/**
	 * A unique-key collision becomes `<Table>.AlreadyExists` (a 409), naming
	 * the field from the key's name where it can: `uq_staff_firm_initials`
	 * -> `initials`. Anything else is rethrown as it was.
	 */
	private function rethrowTranslated( required any error ){
		if ( !isUniqueViolation( arguments.error ) ) {
			throw( object = arguments.error );
		}

		var text  = lCase( ( arguments.error.message ?: "" ) & " " & ( arguments.error.detail ?: "" ) );
		var field = "";

		for ( var definition in variables.FIELDS ) {
			if ( find( "_" & definition.column & "'", text ) ) {
				field = definition.key;
			}
		}

		throw(
			type         = "Records.AlreadyExists",
			message      = len( field )
				? "Another record in this firm already has that #humanise( field )#."
				: "That record already exists in this firm.",
			extendedInfo = field,
			detail       = arguments.error.message ?: ""
		);
	}

	private string function humanise( required string key ){
		return lCase( reReplace( arguments.key, "([A-Z])", " \1", "all" ) );
	}

	private array function selectColumns(){
		var columns = [ "id", "version", "created_at", "updated_at" ];

		for ( var definition in variables.FIELDS ) {
			columns.append( definition.column );
		}

		return columns;
	}

	private struct function bindValues( required struct data ){
		var values = {};

		for ( var definition in variables.FIELDS ) {
			if ( !structKeyExists( arguments.data, definition.key ) ) {
				continue;
			}

			var given = arguments.data[ definition.key ];

			switch ( definition.type ) {
				case "bool":
					values[ definition.column ] = { value : given ? 1 : 0, cfsqltype : "cf_sql_tinyint" };
					break;
				case "date":
					values[ definition.column ] = {
						value     : given,
						cfsqltype : "cf_sql_date",
						null      : !len( given )
					};
					break;
				case "id":
					values[ definition.column ] = {
						value     : val( given ),
						cfsqltype : "cf_sql_bigint",
						null      : val( given ) <= 0
					};
					break;
				case "datetime":
					values[ definition.column ] = {
						value     : given,
						cfsqltype : "cf_sql_timestamp",
						null      : !len( given )
					};
					break;
				case "int":
					values[ definition.column ] = {
						value     : val( given ),
						cfsqltype : "cf_sql_integer",
						null      : !len( given )
					};
					break;
				case "money":
					values[ definition.column ] = {
						value     : toString( given ),
						cfsqltype : "cf_sql_decimal",
						scale     : 4,
						null      : !len( given )
					};
					break;
				default:
					// Explicit `null`: qb binds an empty string as NULL anyway,
					// and saying so keeps that from being a surprise.
					values[ definition.column ] = {
						value     : given,
						cfsqltype : "cf_sql_varchar",
						null      : !len( given )
					};
			}
		}

		return values;
	}

	/**
	 * A row as the API shows it: camelCase keys, NULLs as empty strings,
	 * dates as `yyyy-mm-dd`, and numbers as ints (ACF would serialise `2.0`).
	 */
	struct function toRecord( required struct row ){
		var record = {
			"id"        : javacast( "long", arguments.row.id ),
			"version"   : javacast( "int", arguments.row.version ),
			"createdAt" : dateTimeFormat( arguments.row.created_at, "iso" ),
			"updatedAt" : dateTimeFormat( arguments.row.updated_at, "iso" )
		};

		for ( var definition in variables.FIELDS ) {
			var raw = structKeyExists( arguments.row, definition.column ) ? arguments.row[ definition.column ] : "";

			if ( isNull( raw ) ) {
				raw = "";
			}

			switch ( definition.type ) {
				case "bool":
					record[ definition.key ] = isBoolean( raw ) && raw;
					break;
				case "date":
					record[ definition.key ] = len( raw ) ? dateFormat( raw, "yyyy-mm-dd" ) : "";
					break;
				case "id":
					record[ definition.key ] = len( raw ) ? javacast( "long", raw ) : "";
					break;
				case "datetime":
					record[ definition.key ] = len( raw ) ? dateTimeFormat( raw, "iso" ) : "";
					break;
				case "int":
					record[ definition.key ] = len( raw ) ? javacast( "int", raw ) : "";
					break;
				case "money":
					record[ definition.key ] = len( raw ) ? moneyText( raw ) : "";
					break;
				default:
					record[ definition.key ] = raw;
			}
		}

		return record;
	}

	/** A DECIMAL as text with two places, rounded half-up: "1234.50". */
	private string function moneyText( required any raw ){
		return createObject( "java", "java.math.BigDecimal" )
			.init( javacast( "string", toString( arguments.raw ) ) )
			.setScale( javacast( "int", 2 ), createObject( "java", "java.math.RoundingMode" ).HALF_UP )
			.toPlainString();
	}

}
