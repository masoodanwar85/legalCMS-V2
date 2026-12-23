<cfsetting showdebugoutput="false" requesttimeout="1800">
<cfcontent type="text/plain">
<cfscript>
/**
 * Fill the two demo firms with sample records, so every screen has something
 * on it. Run DemoFirms.cfm first: it makes the firms and their owners.
 *
 * ## Running it
 *
 * Kept out of the webroot on purpose. Copy it in, run it, delete it:
 *
 *     cp resources/database/seeds/DemoData.cfm public/__demodata.cfm
 *     curl http://127.0.0.1:8600/__demodata.cfm
 *     rm public/__demodata.cfm
 *
 * It takes a minute or two. Local development only: the people it adds share
 * a password that is written in this repository.
 *
 * ## How it works
 *
 * The records are made through this server's own REST API, each step signed in
 * as the demo person who would do it. So permissions, validation, numbering,
 * second-person approvals, balanced postings and the change log are the real
 * ones. The tokens are revoked at the end. What no API can make is in
 * demo/Direct.cfm, with the reason for each.
 *
 * Safe to run twice: each record made is noted under `demo.seed_ledger` in the
 * firm's settings, and a noted record is never made again. A run that stops
 * part way carries on from there. Nothing already in the firm is changed.
 * That includes an owner's choice about reminder emails: an owner who has never
 * chosen is switched off here, but one who switched them on keeps them. The one
 * exception: demo roles from before the communication record are given its
 * permissions, once.
 *
 * shortcut: a server that dies between making a record and noting it leaves one
 * record the next run does not know about, which it then makes twice or is refused.
 * Load the demo firms afresh if that happens; look records up first if it matters.
 *
 * Every person, business, address and reference is made up. Dates are counted
 * from the day it first runs.
 */

// A forwarded request came through a proxy, which may itself be on 127.0.0.1.
if ( !listFindNoCase( "127.0.0.1,::1,0:0:0:0:0:0:0:1", cgi.remote_addr ) || len( cgi.http_x_forwarded_for & cgi.http_x_real_ip & cgi.http_forwarded & cgi.http_via ) ) {
	writeOutput( "Refused: run this from the server itself, over 127.0.0.1." & chr( 10 ) );
	abort;
}

wb       = application.wirebox;
PASSWORD = "demo-password-123";
LEDGER   = "demo.seed_ledger";
REAL_DAY = dateTimeFormat( now(), "yyyy-mm-dd", "Australia/Sydney" );
TODAY    = REAL_DAY; // beginFirm() puts this back to the day the firm's first run started
SAMPLE   = "Sample only, not legal advice.";

// Resources whose table is not simply their name with underscores.
TABLES = { "offices" : "firm_offices", "trust-payments" : "trust_payment_requests", "timers" : "timer_sessions", "matter-closures" : "closure_requests" };

function say( required string line ){
	writeOutput( arguments.line & chr( 10 ) );
}

/* ---------- dates ---------- */

string function d( required numeric days ){
	return dateFormat( dateAdd( "d", arguments.days, parseDateTime( TODAY ) ), "yyyy-mm-dd" );
}

/** As d(), moved off a weekend: back for a past day, on for a coming one. */
string function wd( required numeric days ){
	var day = dateAdd( "d", arguments.days, parseDateTime( TODAY ) );
	while ( listFind( "1,7", dayOfWeek( day ) ) ) {
		day = dateAdd( "d", arguments.days > 0 ? 1 : -1, day );
	}
	return dateFormat( day, "yyyy-mm-dd" );
}

/** A day of an earlier month: monthDay( 1, 12 ) is the 12th of last month. */
string function monthDay( required numeric monthsAgo, required numeric day ){
	return dateFormat( dateAdd( "m", -arguments.monthsAgo, parseDateTime( left( TODAY, 8 ) & "01" ) ), "yyyy-mm-" ) & numberFormat( arguments.day, "00" );
}

/** Days after the real today, for the few steps that refuse a date before it. */
string function fromNow( required numeric days ){
	return dateFormat( dateAdd( "d", arguments.days, parseDateTime( REAL_DAY ) ), "yyyy-mm-dd" );
}

string function monthEnd( required numeric monthsAgo ){
	return monthDay( arguments.monthsAgo, daysInMonth( parseDateTime( monthDay( arguments.monthsAgo, 1 ) ) ) );
}

/** That many days into this month, but never later than today. */
string function thisMonth( required numeric day ){
	return left( TODAY, 8 ) & numberFormat( min( arguments.day, val( right( TODAY, 2 ) ) ), "00" );
}

/* ---------- who and what has been made ---------- */

function beginFirm( required string slug ){
	var firm = wb.getInstance( "FirmRepository@core" ).findBySlug( arguments.slug );
	if ( isNull( firm ) ) {
		throw( type = "Demo.NoFirm", message = "No firm called [#arguments.slug#]. Run DemoFirms.cfm first." );
	}
	var owner = wb.getInstance( "UserService@core" ).getUserByEmailForFirm( "owner@#arguments.slug#.localhost", firm.getId() );
	if ( isNull( owner ) ) {
		throw( type = "Demo.NoFirm", message = "[#arguments.slug#] has no demo owner. Run DemoFirms.cfm first." );
	}
	wb.getInstance( "TenantContext@core" ).setCurrentTenant( firm );
	seed = {
		firm    : firm,
		firmId  : firm.getId(),
		host    : "#arguments.slug#.localhost",
		made    : deserializeJSON( wb.getInstance( "FirmSettingsRepository@core" ).getValue( firm.getId(), LEDGER, "{}" ) ),
		users   : { "owner" : owner.getId() },
		tokens  : {},
		added   : 0
	};
	if ( !has( "started" ) ) {
		note( "started", replace( REAL_DAY, "-", "", "all" ) );
	}
	TODAY = reReplace( numberFormat( idOf( "started" ), "0" ), "^(\d{4})(\d\d)(\d\d)$", "\1-\2-\3" );
}

function note( required string key, required any id ){
	seed.made[ arguments.key ] = val( arguments.id );
	seed.added++;
	wb.getInstance( "FirmSettingsRepository@core" ).put( seed.firmId, LEDGER, serializeJSON( seed.made ) );
}

boolean function has( required string key ){
	return structKeyExists( seed.made, arguments.key );
}

numeric function idOf( required string key ){
	if ( !has( arguments.key ) ) {
		throw( type = "Demo.Unknown", message = "Nothing has been made under [#arguments.key#]." );
	}
	return seed.made[ arguments.key ];
}

/** Switch reminder emails off for a person who has never chosen for themselves. */
function muteReminders( required string who, required numeric userId ){
	if ( has( "quiet." & arguments.who ) ) {
		return;
	}
	if ( !queryExecute(
		"SELECT id FROM notification_preferences WHERE firm_id = :firmId AND user_id = :userId",
		{ firmId : { value : seed.firmId, cfsqltype : "cf_sql_bigint" }, userId : { value : arguments.userId, cfsqltype : "cf_sql_bigint" } }
	).recordCount ) {
		api( arguments.who, "PUT", "profile/notifications", { "emailReminders" : false }, "quiet." & arguments.who );
	}
	note( "quiet." & arguments.who, 0 );
}

function endFirm(){
	var tokens = wb.getInstance( "ApiTokenService@core" );
	for ( var who in seed.tokens ) {
		tokens.revoke( seed.tokens[ who ].id, seed.firmId );
	}
	seed.tokens = {};
	wb.getInstance( "TenantContext@core" ).clear();
}

string function tokenFor( required string who ){
	if ( !structKeyExists( seed.tokens, arguments.who ) ) {
		var userId = structKeyExists( seed.users, arguments.who ) ? seed.users[ arguments.who ] : idOf( "user." & arguments.who );
		var token  = wb.getInstance( "ApiTokenService@core" ).issue(
			firmId    = seed.firmId,
			userId    = userId,
			name      = "Demo data",
			expiresAt = dateAdd( "h", 1, now() )
		);
		seed.tokens[ arguments.who ] = { id : token.getId(), plain : token.getPlainToken() };
	}
	return seed.tokens[ arguments.who ].plain;
}

/* ---------- the API ---------- */

/** One API call as one demo person. Throws, naming the step, unless it worked. */
any function api( required string who, required string verb, required string path, struct body = {}, string key = "", string file = "" ){
	var reply = {};
	cfhttp( url = "http://127.0.0.1:#cgi.server_port#/api/v1/#arguments.path#", method = arguments.verb, result = "reply", timeout = 120, multipart = len( arguments.file ) > 0 ) {
		cfhttpparam( type = "header", name = "Host", value = seed.host );
		cfhttpparam( type = "header", name = "Authorization", value = "Bearer " & tokenFor( arguments.who ) );
		if ( len( arguments.key ) ) {
			cfhttpparam( type = "header", name = "Idempotency-Key", value = "demo-" & arguments.key );
		}
		if ( len( arguments.file ) ) {
			for ( var field in arguments.body ) {
				cfhttpparam( type = "formfield", name = field, value = arguments.body[ field ] );
			}
			cfhttpparam( type = "file", name = "file", file = arguments.file );
		} else if ( arguments.verb != "GET" ) {
			cfhttpparam( type = "header", name = "Content-Type", value = "application/json" );
			cfhttpparam( type = "body", value = serializeJSON( arguments.body ) );
		}
	}
	if ( left( reply.statusCode, 1 ) != "2" ) {
		throw(
			type    = "Demo.Refused",
			message = "#arguments.key# (#arguments.verb# #arguments.path# as #arguments.who#): #reply.statusCode# #left( reply.fileContent, 600 )#"
		);
	}
	return isJSON( reply.fileContent ) ? deserializeJSON( reply.fileContent ).data : {};
}

/** Make a record once, and remember its id under `key`. */
numeric function make( required string key, required string who, required string resource, struct body = {}, string file = "" ){
	if ( !has( arguments.key ) ) {
		var data = api( arguments.who, "POST", arguments.resource, arguments.body, arguments.key, arguments.file );
		// Adding a part of something answers with the whole of it, so there is no one id to keep.
		note( arguments.key, isStruct( data ) && structKeyExists( data, "id" ) ? data.id : 0 );
	}
	return idOf( arguments.key );
}

/** Do something to a record once: `action` is a member action, or "" to edit it. */
function act( required string key, required string who, required string resource, required numeric id, string action = "", struct body = {} ){
	if ( has( arguments.key ) ) {
		return;
	}
	var sent = duplicate( arguments.body );
	sent[ "version" ] = versionOf( arguments.resource, arguments.id );
	api(
		arguments.who,
		len( arguments.action ) ? "POST" : "PATCH",
		arguments.resource & "/" & arguments.id & ( len( arguments.action ) ? "/" & arguments.action : "" ),
		sent,
		arguments.key
	);
	note( arguments.key, arguments.id );
}

numeric function versionOf( required string resource, required numeric id ){
	var table = structKeyExists( TABLES, arguments.resource ) ? TABLES[ arguments.resource ] : replace( arguments.resource, "-", "_", "all" );
	return queryExecute(
		"SELECT version FROM #table# WHERE id = :id AND firm_id = :firmId",
		{ id : { value : arguments.id, cfsqltype : "cf_sql_bigint" }, firmId : { value : seed.firmId, cfsqltype : "cf_sql_bigint" } }
	).version;
}

/* ---------- small files ---------- */

/** Upload a small generated file: `name` ends in pdf, docx, csv, txt or eml. */
numeric function upload( required string key, required string who, required string path, required struct body, required string name, required array lines ){
	if ( has( arguments.key ) ) {
		return idOf( arguments.key );
	}
	var folder = getTempDirectory() & "legalcms-demo-" & createUUID();
	directoryCreate( folder );
	try {
		var target = folder & "/" & arguments.name;
		var text   = duplicate( arguments.lines );
		if ( listFind( "pdf,docx", listLast( arguments.name, "." ) ) ) {
			var paragraphs = [ { "style" : "heading1", "text" : listFirst( arguments.name, "." ) } ];
			text.append( "Sample document made for the demo. Not a real record." );
			for ( var line in text ) {
				paragraphs.append( { "style" : "normal", "text" : line } );
			}
			fileWrite(
				target,
				listLast( arguments.name, "." ) == "pdf"
					? wb.getInstance( "PdfWriter@documents" ).write( paragraphs, listFirst( arguments.name, "." ) )
					: wb.getInstance( "DocxWriter@documents" ).write( paragraphs )
			);
		} else {
			fileWrite( target, text.toList( chr( 10 ) ) & chr( 10 ), "utf-8" );
		}
		return make( arguments.key, arguments.who, arguments.path, arguments.body, target );
	} finally {
		directoryDelete( folder, true );
	}
}

/* ---------- run ---------- */

cflock( name = "legalcms-demo-data", type = "exclusive", timeout = "5" ) {
	for ( slug in [ "demo", "second" ] ) {
		beginFirm( slug );
		try {
			if ( slug == "demo" ) {
				for ( part in [ "People", "Setup", "Contacts", "Matters", "Work", "Court", "Documents", "Communications", "Billing", "Trust", "Estates", "Closing", "Direct" ] ) {
					include "/resources/database/seeds/demo/#part#.cfm";
				}
			} else {
				include "/resources/database/seeds/demo/SecondFirm.cfm";
			}
			say( "#seed.firm.getName()#: #seed.added# steps done, #structCount( seed.made )# in all." );
		} catch ( any e ) {
			say( "#seed.firm.getName()#: stopped after #seed.added# steps. #e.message# #e.detail#" );
			say( "Fix that and run it again: it carries on from here." );
		} finally {
			endFirm();
		}
	}
}
</cfscript>
