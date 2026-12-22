/**
 * Reminder emails (A07): the reminders that show on screen in Tasks and
 * Deadlines are also emailed, once, to the people they are for.
 *
 * The scheduler calls `run()` every hour. For each active firm, once it is
 * past the sending hour in the firm's own time zone, each registered source
 * (see ReminderRegistry) lists what is due that day and for whom. Each person
 * gets one email with all of theirs that have not been emailed before.
 *
 * Who is sent what:
 *   - the source decides who a reminder is for, and leaves out anyone the
 *     matter's ethical wall hides it from;
 *   - Core then leaves out anyone whose login is not active, who lacks the
 *     source's permission, has no email address, or turned reminder emails
 *     off in their profile.
 *
 * Once: each reminder has a key that names its date, and a delivery row per
 * person per key. A send that fails is tried again on the next run, up to
 * five times. A person who turns emails off is sent nothing, and turning them
 * back on sends what is due from then, not a backlog.
 */
component singleton {

	property name="registry"      inject="ReminderRegistry@core";
	property name="deliveries"    inject="NotificationDeliveryRepository@core";
	property name="preferences"   inject="NotificationPreferenceRepository@core";
	property name="firmRecords"   inject="FirmRepository@core";
	property name="domains"       inject="FirmDomainRepository@core";
	property name="userRecords"   inject="UserRepository@core";
	property name="authorization" inject="AuthorizationService@core";
	property name="mail"          inject="MailService@core";
	property name="settings"      inject="coldbox:moduleSettings:core";
	property name="log"           inject="logbox:logger:{this}";

	variables.CHANNEL = "email";

	/**
	 * Send every firm's due reminders.
	 *
	 * @asOf the moment to run as; the local day and hour come from it per firm
	 * @return how many emails were sent
	 */
	numeric function run( date asOf = now() ){
		if ( !variables.mail.isConfigured() && mailEnvironment() != "development" ) {
			// Not an error: a server without SMTP shows reminders on screen only.
			return 0;
		}

		var sent = 0;

		for ( var firm in variables.firmRecords.findAll() ) {
			if ( !firm.isActive() ) {
				continue;
			}

			var zone = len( firm.getTimezone() ) ? firm.getTimezone() : "UTC";

			if ( val( dateTimeFormat( arguments.asOf, "H", zone ) ) < sendFromHour() ) {
				continue;
			}

			try {
				sent += sendForFirm( firm, dateTimeFormat( arguments.asOf, "yyyy-mm-dd", zone ) );
			} catch ( any e ) {
				// One firm's bad row must not stop every other firm's reminders.
				variables.log.error( "Reminder emails for firm [#firm.getId()#] stopped: #e.message#" );
			}
		}

		return sent;
	}

	/**
	 * Send one firm's reminders due on a local day.
	 *
	 * @firm  core.models.tenancy.Firm
	 * @today `yyyy-mm-dd` in the firm's time zone
	 * @return how many emails were sent
	 */
	numeric function sendForFirm( required any firm, required string today ){
		var firmId = arguments.firm.getId();
		var muted  = variables.preferences.usersWithEmailRemindersOff( firmId );
		var people = {};
		var users  = {};

		// Gather by person: { userId : { "Tasks" : [ items ], ... } }
		var sources = variables.registry.getSources();

		for ( var name in sources ) {
			var source = sources[ name ];

			for ( var item in source.dueFor( firmId, arguments.today ) ) {
				for ( var userId in item.userIds ) {
					var key = toString( userId );

					if ( muted.find( userId ) ) {
						continue;
					}

					if ( !structKeyExists( users, key ) ) {
						users[ key ] = recipient( firmId, userId );
					}

					if ( users[ key ].isEmpty() || !mayReceive( source, users[ key ].user, firmId ) ) {
						continue;
					}

					variables.deliveries.ensure( firmId, userId, variables.CHANNEL, item.key, name );

					if ( !structKeyExists( people, key ) ) {
						people[ key ] = [:];
					}

					if ( !structKeyExists( people[ key ], name ) ) {
						people[ key ][ name ] = { "heading" : source.heading(), "items" : [] };
					}

					people[ key ][ name ].items.append( item );
				}
			}
		}

		var linkBase = linkBaseFor( firmId );
		var sent     = 0;

		for ( var personKey in people ) {
			if ( sendToPerson( arguments.firm, users[ personKey ].user, people[ personKey ], linkBase ) ) {
				sent++;
			}
		}

		return sent;
	}

	/**
	 * What is due for one person now, from the sources the dashboard lists.
	 * The same people the emails go to, whether or not they turned those off.
	 *
	 * @firm core.models.tenancy.Firm
	 * @return [ { source, heading, title, when, context, path, overdue } ]
	 */
	array function dashboardFor( required any firm, required any user ){
		var firmId  = arguments.firm.getId();
		var userId  = arguments.user.getId();
		var zone    = len( arguments.firm.getTimezone() ) ? arguments.firm.getTimezone() : "UTC";
		var today   = dateTimeFormat( now(), "yyyy-mm-dd", zone );
		var sources = variables.registry.getDashboardSources();
		var found   = [];

		for ( var name in sources ) {
			var source = sources[ name ];

			if ( !mayReceive( source, arguments.user, firmId ) ) {
				continue;
			}

			for ( var item in source.dueFor( firmId, today ) ) {
				if ( item.userIds.find( userId ) ) {
					found.append( {
						"source"  : name,
						"heading" : source.heading(),
						"title"   : item.title,
						"when"    : item.when,
						"context" : item.context,
						"path"    : item.path,
						"overdue" : item.overdue
					} );
				}
			}
		}

		return found;
	}

	/* ----------------------------------------------------------- internals */

	private boolean function mayReceive( required any source, required any user, required numeric firmId ){
		return !len( arguments.source.permission() )
			|| variables.authorization.can( arguments.user, arguments.source.permission(), arguments.firmId );
	}

	/**
	 * Claim this person's unsent reminders and email them together.
	 *
	 * @return true when an email went
	 */
	private boolean function sendToPerson( required any firm, required any user, required struct sections, required string linkBase ){
		var firmId = arguments.firm.getId();
		var keys   = [];

		for ( var name in arguments.sections ) {
			for ( var item in arguments.sections[ name ].items ) {
				keys.append( item.key );
			}
		}

		var claimed = variables.deliveries.claim( firmId, arguments.user.getId(), variables.CHANNEL, keys );

		if ( claimed.isEmpty() ) {
			return false;
		}

		var wanted = [];

		for ( var id in claimed ) {
			wanted.append( claimed[ id ] );
		}

		var ids = structKeyArray( claimed ).map( ( id ) => val( id ) );

		try {
			var message = compose( arguments.firm, arguments.user, arguments.sections, wanted, arguments.linkBase );

			variables.mail.send( to = arguments.user.getEmail(), subject = message.subject, body = message.body );
		} catch ( any e ) {
			variables.deliveries.markFailed( firmId, ids, e.message );
			variables.log.error( "Reminder email to user [#arguments.user.getId()#] of firm [#firmId#] failed: #e.message#" );

			return false;
		}

		variables.deliveries.markSent( firmId, ids );

		return true;
	}

	/** The subject and plain-text body, listing only the reminders claimed. */
	private struct function compose(
		required any firm,
		required any user,
		required struct sections,
		required array wanted,
		required string linkBase
	){
		var keysWanted = arguments.wanted;
		var nl    = chr( 10 );
		var count = 0;
		var body  = "Hello #arguments.user.getName()#," & nl & nl
			& "These reminders are due at #arguments.firm.getName()#:" & nl;

		for ( var name in arguments.sections ) {
			var section = arguments.sections[ name ];
			var shown   = section.items.filter( ( item ) => keysWanted.find( item.key ) > 0 );

			if ( shown.isEmpty() ) {
				continue;
			}

			body &= nl & section.heading & nl;

			for ( var item in shown ) {
				count++;
				body &= nl & "- " & item.title & nl & "  " & item.when & nl;

				if ( len( item.context ) ) {
					body &= "  " & item.context & nl;
				}

				if ( len( arguments.linkBase ) && len( item.path ) ) {
					body &= "  " & arguments.linkBase & item.path & nl;
				}
			}
		}

		body &= nl & "You get these emails because reminder emails are on in your profile."
			& ( len( arguments.linkBase ) ? " To turn them off: #arguments.linkBase#/profile" : "" ) & nl;

		var noun = count == 1 ? "reminder" : "reminders";

		return {
			"subject" : "#count# #noun# due at #arguments.firm.getName()#",
			"body"    : body
		};
	}

	/** `{ user }` for an active user of this firm with an email address, else {}. */
	private struct function recipient( required numeric firmId, required numeric userId ){
		var found = variables.userRecords.findById( arguments.userId );

		if ( isNull( found ) || found.getFirmId() != arguments.firmId || !found.isActive() || !len( trim( found.getEmail() ) ) ) {
			return {};
		}

		return { "user" : found };
	}

	/** The firm's primary address, as links in emails use; "" when it has none. */
	private string function linkBaseFor( required numeric firmId ){
		var primary = variables.domains.findPrimaryForFirm( arguments.firmId );

		if ( isNull( primary ) || !primary.getIsActive() ) {
			return "";
		}

		var scheme = mailSetting( "linkScheme" );

		if ( !listFind( "http,https", scheme ) ) {
			scheme = "https";
		}

		return scheme & "://" & primary.getDomain();
	}

	private numeric function sendFromHour(){
		var reminders = structKeyExists( variables.settings, "reminders" ) ? variables.settings.reminders : {};
		var hour      = structKeyExists( reminders, "sendFromHour" ) ? val( reminders.sendFromHour ) : 7;

		return hour >= 0 && hour <= 23 ? hour : 7;
	}

	private string function mailEnvironment(){
		return mailSetting( "environment" );
	}

	private string function mailSetting( required string name ){
		var mailSettings = structKeyExists( variables.settings, "mail" ) ? variables.settings.mail : {};

		return structKeyExists( mailSettings, arguments.name ) ? trim( mailSettings[ arguments.name ] ) : "";
	}

}
