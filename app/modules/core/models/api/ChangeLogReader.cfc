/**
 * The change log for the person reading it: searched, in the firm's own days,
 * and without what an ethical wall keeps from them (ChangeLogAccess).
 */
component singleton {

	property name="changes" inject="ApiChangeRepository@core";
	property name="access"  inject="ChangeLogAccess@core";

	variables.ERROR = "ChangeLog.InvalidFilter";

	// The first of these a snapshot has is what the entry is called on screen.
	variables.TITLES = [ "title", "displayName", "name", "invoiceNumber", "matterNumber", "transactionNumber", "ledgerNumber", "accountName", "clientNumber", "subject", "description" ];

	/**
	 * @firm    The Firm; `from` and `to` are days in its time zone
	 * @filters userId?, resourceType?, resourceId?, action?, from?, to?
	 *
	 * @return a criteria struct for `count` and `list`
	 * @throws ChangeLog.InvalidFilter
	 */
	struct function criteriaFor( required any firm, required numeric viewerId, required struct filters ){
		var zone = zoneOf( arguments.firm );
		var from = readDay( arguments.filters, "from" );
		var to   = readDay( arguments.filters, "to" );

		if ( len( from ) && len( to ) && from > to ) {
			throw( type = variables.ERROR, message = "The first day must be on or before the last.", extendedInfo = "to" );
		}

		return {
			"firmId"       : arguments.firm.getId(),
			"scope"        : access.scopeFor( arguments.firm.getId(), arguments.viewerId ),
			"userId"       : readId( arguments.filters, "userId" ),
			"resourceType" : readWord( arguments.filters, "resourceType" ),
			"resourceId"   : readId( arguments.filters, "resourceId" ),
			"action"       : readWord( arguments.filters, "action" ),
			"since"        : len( from ) ? startOfDay( from, zone, 0 ) : "",
			"before"       : len( to ) ? startOfDay( to, zone, 1 ) : ""
		};
	}

	numeric function count( required struct criteria ){
		return changes.countMatching( arguments.criteria );
	}

	/** @return entries, newest first, without their snapshots */
	array function list( required struct criteria, required numeric limit, required numeric offset ){
		return changes.search( arguments.criteria, arguments.limit, arguments.offset ).map( ( change ) => summaryOf( change ) );
	}

	/** One entry with its snapshots, or an empty struct when it is not this person's to read. */
	struct function find( required any firm, required numeric viewerId, required numeric id ){
		var criteria = criteriaFor( arguments.firm, arguments.viewerId, {} );

		criteria[ "id" ] = arguments.id;

		var found = changes.search( criteria, 1, 0 );

		if ( found.isEmpty() ) {
			return {};
		}

		var entry = summaryOf( found[ 1 ] );

		entry[ "before" ] = found[ 1 ].snapshot( "before" );
		entry[ "after" ]  = found[ 1 ].snapshot( "after" );

		return entry;
	}

	/** What the firm's log can be narrowed by, and the time zone its days are in. */
	struct function choices( required any firm, required numeric viewerId ){
		return {
			"people"   : changes.peopleIn( arguments.firm.getId() ),
			"types"    : changes.typesIn( arguments.firm.getId() ),
			"timezone" : zoneOf( arguments.firm ),
			"limited"  : access.scopeFor( arguments.firm.getId(), arguments.viewerId ).walled
		};
	}

	/* -------------------------------------------------------------- internals */

	private string function zoneOf( required any firm ){
		return len( arguments.firm.getTimezone() ) ? arguments.firm.getTimezone() : "UTC";
	}

	private struct function summaryOf( required any change ){
		return {
			"id"            : javacast( "long", arguments.change.getId() ),
			"madeAt"        : dateTimeFormat( arguments.change.getCreatedAt(), "iso" ),
			"userId"        : javacast( "long", val( arguments.change.getUserId() ?: 0 ) ),
			"userName"      : arguments.change.getUserName(),
			"tokenName"     : arguments.change.getTokenName(),
			"action"        : arguments.change.getAction(),
			"resourceType"  : arguments.change.getResourceType(),
			"resourceId"    : javacast( "long", val( arguments.change.getResourceId() ?: 0 ) ),
			"title"         : titleOf( arguments.change ),
			"changedFields" : arguments.change.changedFields()
		};
	}

	/** What the record is called now, or was called when it was deleted. */
	private string function titleOf( required any change ){
		for ( var side in [ "after", "before" ] ) {
			var snapshot = arguments.change.snapshot( side );

			for ( var key in variables.TITLES ) {
				if ( structKeyExists( snapshot, key ) && isSimpleValue( snapshot[ key ] ) && len( trim( snapshot[ key ] ) ) ) {
					return left( trim( snapshot[ key ] ), 200 );
				}
			}
		}

		return "";
	}

	/** Midnight in the firm's time zone, as the UTC time the log is kept in. */
	private string function startOfDay( required string day, required string zone, required numeric plusDays ){
		var midnight = createObject( "java", "java.time.LocalDate" )
			.parse( javacast( "string", arguments.day ) )
			.plusDays( javacast( "long", arguments.plusDays ) )
			.atStartOfDay( createObject( "java", "java.time.ZoneId" ).of( arguments.zone ) )
			.withZoneSameInstant( createObject( "java", "java.time.ZoneId" ).of( "UTC" ) );

		return midnight.format( createObject( "java", "java.time.format.DateTimeFormatter" ).ofPattern( "yyyy-MM-dd HH:mm:ss" ) );
	}

	private string function textOf( required struct filters, required string field ){
		var given = structKeyExists( arguments.filters, arguments.field ) ? arguments.filters[ arguments.field ] : "";

		if ( !isSimpleValue( given ) ) {
			throw( type = variables.ERROR, message = "Must be a single value.", extendedInfo = arguments.field );
		}

		return trim( given );
	}

	private string function readDay( required struct filters, required string field ){
		var given = textOf( arguments.filters, arguments.field );

		if ( len( given ) && ( !reFind( "^\d{4}-\d{2}-\d{2}$", given ) || !isValid( "date", given ) ) ) {
			throw( type = variables.ERROR, message = "Must be a real date (yyyy-mm-dd).", extendedInfo = arguments.field );
		}

		return given;
	}

	private numeric function readId( required struct filters, required string field ){
		var given = textOf( arguments.filters, arguments.field );

		if ( len( given ) && !reFind( "^[0-9]{1,18}$", given ) ) {
			throw( type = variables.ERROR, message = "Must be an id.", extendedInfo = arguments.field );
		}

		return val( given );
	}

	private string function readWord( required struct filters, required string field ){
		var given = textOf( arguments.filters, arguments.field );

		if ( len( given ) && !reFind( "^[a-z_]{1,32}$", given ) ) {
			throw( type = variables.ERROR, message = "Must be lower-case letters and underscores.", extendedInfo = arguments.field );
		}

		return given;
	}

}
