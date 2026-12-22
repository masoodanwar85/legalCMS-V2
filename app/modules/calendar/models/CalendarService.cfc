/**
 * The calendar (plan module B07): the firm's own events, and one view of
 * events, legal deadlines and hearings between two days.
 *
 * Every date is shown as it was set, in its own time zone: a deadline in
 * Perth stays 5pm Perth time on a Sydney screen.
 */
component singleton {

	property name="events"    inject="CalendarEventRepository@calendar";
	property name="feed"      inject="CalendarFeedRepository@calendar";
	property name="deadlines" inject="DeadlineRepository@calendar";
	property name="links"     inject="CourtLinkRepository@calendar";
	property name="access"    inject="CourtAccess@calendar";
	property name="dates"     inject="LegalDates@calendar";
	property name="walls"     inject="MatterAccessService@matters";
	property name="holds"     inject="LegalHoldService@matters";
	property name="reader"    inject="ValueReader@clients";

	variables.ERROR = "Calendar.InvalidEvent";
	variables.KINDS = [ "appointment", "meeting", "conference", "other" ];

	/** Longest span the calendar answers for at once. */
	variables.MAX_DAYS = 92;

	/**
	 * Events, deadlines and hearings between two days, in date order.
	 *
	 * @input from, to (`yyyy-mm-dd`; default today and four weeks on),
	 *        matterId, mine (only the user's own), unassigned (only open
	 *        deadlines and listed hearings with nobody on them, on matters the
	 *        user is responsible for, or for an owner with no responsible
	 *        lawyer; events are left out), kinds (event, deadline,
	 *        hearing; comma-separated)
	 */
	array function between( required numeric firmId, required struct user, required struct input ){
		var given   = arguments.input;
		var fromDay = reader.readDate( reader.valueOf( given, "from" ), "from", variables.ERROR );
		var toDay   = reader.readDate( reader.valueOf( given, "to" ), "to", variables.ERROR );

		if ( !len( fromDay ) ) {
			fromDay = variables.dates.today();
		}

		if ( !len( toDay ) ) {
			toDay = dateFormat( dateAdd( "d", 28, fromDay ), "yyyy-mm-dd" );
		}

		if ( compare( toDay, fromDay ) < 0 ) {
			throw( type = variables.ERROR, message = "The end must not be before the start.", extendedInfo = "to" );
		}

		if ( dateDiff( "d", fromDay, toDay ) > variables.MAX_DAYS ) {
			throw( type = variables.ERROR, message = "Show at most #variables.MAX_DAYS# days at a time.", extendedInfo = "to" );
		}

		var matterId = reader.readId( reader.valueOf( given, "matterId" ), "matterId", variables.ERROR );

		if ( matterId > 0 ) {
			variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );
		}

		var mine     = reader.valueOf( given, "mine", false );
		var mineUser = isBoolean( mine ) && mine ? val( arguments.user.id ) : 0;
		var gaps     = reader.valueOf( given, "unassigned", false );
		var gapsUser = isBoolean( gaps ) && gaps ? val( arguments.user.id ) : 0;
		var wanted   = cleanKinds( reader.valueOf( given, "kinds", "" ), arguments.user );
		var viewer   = val( arguments.user.id );
		var items    = [];

		if ( listFindNoCase( wanted, "event" ) && gapsUser == 0 ) {
			for ( var row in variables.feed.events( arguments.firmId, viewer, fromDay, toDay, matterId, mineUser ) ) {
				items.append( {
					"type"         : "event",
					"id"           : javacast( "long", row.id ),
					"title"        : row.title,
					"kind"         : row.kind,
					"date"         : dateFormat( row.starts_on, "yyyy-mm-dd" ),
					"time"         : textOf( row, "starts_time" ),
					"endDate"      : len( textOf( row, "ends_on" ) ) ? dateFormat( row.ends_on, "yyyy-mm-dd" ) : "",
					"endTime"      : textOf( row, "ends_time" ),
					"timezone"     : row.timezone,
					"location"     : textOf( row, "location" ),
					"status"       : "",
					"matterId"     : len( textOf( row, "matter_id" ) ) ? javacast( "long", row.matter_id ) : "",
					"matterNumber" : textOf( row, "matter_number" ),
					"proceedingId" : "",
					"detail"       : textOf( row, "matter_title" )
				} );
			}
		}

		if ( listFindNoCase( wanted, "deadline" ) ) {
			var filters = { from : fromDay, to : toDay, status : "", notVacated : true };

			if ( matterId > 0 ) {
				filters[ "matterId" ] = matterId;
			}

			if ( mineUser > 0 ) {
				filters[ "responsibleUserId" ] = mineUser;
			}

			if ( gapsUser > 0 ) {
				filters[ "unassignedForUserId" ] = gapsUser;
				filters[ "status" ]              = "open";
			}

			for ( var deadline in variables.deadlines.search( arguments.firmId, viewer, filters, variables.dates.today(), 1000, 0 ) ) {
				if ( deadline.status == "vacated" ) {
					continue;
				}

				items.append( {
					"type"         : "deadline",
					"id"           : deadline.id,
					"title"        : deadline.title,
					"kind"         : deadline.kind,
					"date"         : deadline.dueOn,
					"time"         : deadline.dueTime,
					"endDate"      : "",
					"endTime"      : "",
					"timezone"     : deadline.timezone,
					"location"     : "",
					"status"       : len( deadline.verifiedAt ) ? deadline.status : ( deadline.status == "open" ? "unverified" : deadline.status ),
					"matterId"     : deadline.matterId,
					"matterNumber" : deadline.matterNumber,
					"proceedingId" : deadline.proceedingId,
					"detail"       : deadline.matterTitle
				} );
			}
		}

		if ( listFindNoCase( wanted, "hearing" ) ) {
			for ( var listing in variables.feed.hearings( arguments.firmId, viewer, fromDay, toDay, matterId, mineUser, gapsUser ) ) {
				items.append( {
					"type"         : "hearing",
					"id"           : javacast( "long", listing.id ),
					"title"        : listing.proceeding_title,
					"kind"         : listing.kind,
					"date"         : dateFormat( listing.listed_on, "yyyy-mm-dd" ),
					"time"         : textOf( listing, "listed_time" ),
					"endDate"      : "",
					"endTime"      : "",
					"timezone"     : listing.timezone,
					"location"     : textOf( listing, "location" ),
					"status"       : listing.status,
					"matterId"     : "",
					"matterNumber" : "",
					"proceedingId" : javacast( "long", listing.proceeding_id ),
					"detail"       : trim( listing.court_name & " " & textOf( listing, "file_number" ) )
				} );
			}
		}

		// By day, then time; an item with no time comes first in its day, as a diary shows it.
		items.sort( ( a, b ) => compare( a.date & ( len( a.time ) ? a.time : "00:00" ) & a.type, b.date & ( len( b.time ) ? b.time : "00:00" ) & b.type ) );

		return items;
	}

	/* ------------------------------------------------------------ events */

	/** The event, if it is the firm's own or its matter is visible; else {}. */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var found = arguments.id > 0 ? variables.events.findInFirm( arguments.firmId, arguments.id ) : {};

		if ( found.isEmpty() || ( len( found.matterId ) && !variables.walls.canSee( arguments.firmId, arguments.user, found.matterId ) ) ) {
			return {};
		}

		return found;
	}

	/**
	 * @input title, startsOn, and optionally kind, matterId, staffId,
	 *        description, location, startsTime, endsOn, endsTime, timezone
	 */
	struct function create( required numeric firmId, required struct user, required struct input ){
		var data = cleanEvent( arguments.firmId, arguments.user, arguments.input, true, 0 );

		return variables.events.insert( arguments.firmId, data );
	}

	struct function update( required numeric firmId, required struct user, required numeric id, required numeric version, required struct input ){
		var found = get( arguments.firmId, arguments.user, arguments.id );

		if ( found.isEmpty() ) {
			throw( type = "Calendar.NotFound", message = "No such event." );
		}

		var data = cleanEvent( arguments.firmId, arguments.user, arguments.input, false, val( found.matterId ) );

		// Moved to another matter: whoever it is with must be able to see that one too.
		if (
			structKeyExists( data, "matterId" ) && data.matterId > 0 && data.matterId != val( found.matterId )
			&& !structKeyExists( data, "staffId" ) && len( found.staffId )
			&& !variables.access.staffMayWorkOn( arguments.firmId, found.staffId, data.matterId )
		) {
			throw( type = variables.ERROR, message = "The staff member on this event cannot see that matter.", extendedInfo = "staffId" );
		}

		// Check the span with whatever is not being changed.
		var merged = duplicate( found );

		merged.append( data );
		checkSpan( merged );

		var after = {};

		transaction {
			// Moving an event off a held matter would be a way to remove it.
			if ( structKeyExists( data, "matterId" ) && val( data.matterId ) != val( found.matterId ) && val( found.matterId ) > 0 ) {
				variables.holds.requireNotHeld( arguments.firmId, [ found.matterId ] );
			}

			after = variables.events.updateInFirm( arguments.firmId, found.id, arguments.version, data );
		}

		return after;
	}

	function remove( required numeric firmId, required struct user, required numeric id ){
		var found = get( arguments.firmId, arguments.user, arguments.id );

		if ( !found.isEmpty() ) {
			transaction {
				variables.holds.requireNotHeld( arguments.firmId, val( found.matterId ) > 0 ? [ found.matterId ] : [] );
				variables.events.deleteInFirm( arguments.firmId, found.id );
			}
		}

		return this;
	}

	/* --------------------------------------------------------- internals */

	private struct function cleanEvent(
		required numeric firmId,
		required struct user,
		required struct input,
		required boolean isCreate,
		required numeric currentMatterId
	){
		var given    = arguments.input;
		var data     = {};
		var matterId = arguments.currentMatterId;

		if ( arguments.isCreate || structKeyExists( given, "title" ) ) {
			data[ "title" ] = reader.readText( reader.valueOf( given, "title" ), "title", 255, variables.ERROR, true );
		}

		if ( arguments.isCreate || structKeyExists( given, "kind" ) ) {
			data[ "kind" ] = reader.readChoice( reader.valueOf( given, "kind", "appointment" ), variables.KINDS, "kind", variables.ERROR );
		}

		if ( arguments.isCreate || structKeyExists( given, "startsOn" ) ) {
			data[ "startsOn" ] = reader.readDate( reader.valueOf( given, "startsOn" ), "startsOn", variables.ERROR, true );
		}

		if ( arguments.isCreate || structKeyExists( given, "timezone" ) ) {
			data[ "timezone" ] = variables.dates.readZone( reader.valueOf( given, "timezone" ), "timezone", variables.ERROR );
		}

		if ( structKeyExists( given, "endsOn" ) ) {
			data[ "endsOn" ] = reader.readDate( given.endsOn, "endsOn", variables.ERROR );
		}

		for ( var key in [ "startsTime", "endsTime" ] ) {
			if ( structKeyExists( given, key ) ) {
				data[ key ] = variables.dates.readTime( given[ key ], key, variables.ERROR );
			}
		}

		for ( var field in [ { key : "location", max : 255 }, { key : "description", max : 20000 } ] ) {
			if ( structKeyExists( given, field.key ) ) {
				data[ field.key ] = reader.readText( given[ field.key ], field.key, field.max, variables.ERROR );
			}
		}

		if ( structKeyExists( given, "matterId" ) ) {
			matterId = reader.readId( given.matterId, "matterId", variables.ERROR );

			if ( matterId > 0 ) {
				variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );
			}

			data[ "matterId" ] = matterId;
		}

		if ( structKeyExists( given, "staffId" ) ) {
			var staffId = reader.readId( given.staffId, "staffId", variables.ERROR );

			if ( staffId > 0 ) {
				var member = variables.links.staffMember( arguments.firmId, staffId );
				var usable = matterId > 0
					? variables.access.staffMayWorkOn( arguments.firmId, staffId, matterId )
					: !member.isEmpty() && member.status == "active";

				if ( !usable ) {
					throw( type = variables.ERROR, message = "Choose an active staff member who can see this matter.", extendedInfo = "staffId" );
				}
			}

			data[ "staffId" ] = staffId;
		}

		if ( arguments.isCreate ) {
			checkSpan( data );
		}

		return data;
	}

	/**
	 * The kinds asked for (all by default), each checked; hearings only for a
	 * user the handler marked with `proceedingsView`.
	 */
	private string function cleanKinds( required any given, required struct user ){
		var allowed = [ "event", "deadline" ];

		if ( structKeyExists( arguments.user, "proceedingsView" ) && isBoolean( arguments.user.proceedingsView ) && arguments.user.proceedingsView ) {
			allowed.append( "hearing" );
		}

		if ( !isSimpleValue( arguments.given ) ) {
			throw( type = variables.ERROR, message = "Choose from event, deadline and hearing.", extendedInfo = "kinds" );
		}

		if ( !len( trim( arguments.given ) ) ) {
			return allowed.toList();
		}

		var kept = [];

		for ( var kind in listToArray( arguments.given ) ) {
			var cleaned = reader.readChoice( trim( kind ), [ "event", "deadline", "hearing" ], "kinds", variables.ERROR );

			if ( allowed.find( cleaned ) && !kept.find( cleaned ) ) {
				kept.append( cleaned );
			}
		}

		return kept.toList();
	}

	/** An event must not end before it starts. */
	private function checkSpan( required struct event ){
		var startsOn   = structKeyExists( arguments.event, "startsOn" ) ? arguments.event.startsOn : "";
		var endsOn     = structKeyExists( arguments.event, "endsOn" ) ? arguments.event.endsOn : "";
		var startsTime = structKeyExists( arguments.event, "startsTime" ) ? arguments.event.startsTime : "";
		var endsTime   = structKeyExists( arguments.event, "endsTime" ) ? arguments.event.endsTime : "";
		var lastDay    = len( endsOn ) ? endsOn : startsOn;

		if ( len( endsOn ) && compare( endsOn, startsOn ) < 0 ) {
			throw( type = variables.ERROR, message = "It must not end before it starts.", extendedInfo = "endsOn" );
		}

		if ( lastDay == startsOn && len( startsTime ) && len( endsTime ) && compare( endsTime, startsTime ) < 0 ) {
			throw( type = variables.ERROR, message = "It must not end before it starts.", extendedInfo = "endsTime" );
		}
	}

	private string function textOf( required struct row, required string column ){
		var raw = structKeyExists( arguments.row, arguments.column ) ? arguments.row[ arguments.column ] : "";

		if ( isNull( raw ) ) {
			return "";
		}

		return raw;
	}

}
