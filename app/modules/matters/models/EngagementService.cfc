/**
 * Engagements (plan B03): what the firm was engaged to do on one or more
 * matters, what it was not, and each client's acceptance of it.
 *
 * - **Accepted text never changes.** Once one client has accepted, the scope,
 *   exclusions and matters are fixed. A new scope is a new engagement that
 *   names the one it replaces; the old one becomes superseded when every
 *   client has accepted the new one, and both are kept.
 * - **Each client accepts for themselves.** Two spouses are two acceptances.
 *   Someone accepting for a client is recorded by name, with the authority
 *   they relied on.
 * - **Nobody is asked to accept another client's work.** The matters of one
 *   engagement must be for the same clients: one of them has every client.
 * - **Seen only by those who can see all its matters**, as a proceeding is.
 *
 * What an engagement must say, when one is needed, and what acceptance is
 * enough have not been verified for this product. Nothing here blocks work
 * for want of one, or says that one is adequate.
 */
component singleton {

	property name="engagements" inject="EngagementRepository@matters";
	property name="acceptances" inject="EngagementAcceptanceRepository@matters";
	property name="matters"     inject="MatterRepository@matters";
	property name="parts"       inject="MatterPartsRepository@matters";
	property name="timeline"    inject="MatterEventRepository@matters";
	property name="walls"       inject="MatterAccessService@matters";
	property name="clock"       inject="MatterClock@matters";
	property name="reader"      inject="ValueReader@clients";

	variables.ERROR            = "Matters.InvalidEngagement";
	variables.METHODS          = [ "signed", "electronic_signature", "email", "in_person", "phone", "other" ];
	variables.MAX_MATTER_COUNT = 50;

	/* ---------------------------------------------------------------- reads */

	/** The engagements covering a matter, newest first. */
	array function list( required numeric firmId, required struct user, required numeric matterId ){
		variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		var found = [];

		for ( var id in variables.engagements.idsForMatter( arguments.firmId, arguments.matterId ) ) {
			var shown = get( arguments.firmId, arguments.user, id );

			if ( !shown.isEmpty() ) {
				found.append( shown );
			}
		}

		return found;
	}

	/**
	 * The engagement with its matters, acceptances and the clients still to
	 * accept. Its `status` is draft, partly_accepted or accepted while it is
	 * current, worked out from the acceptances, so a client added to the
	 * matter later shows as not having accepted.
	 *
	 * @return {} when there is none or one of its matters is hidden from the user
	 */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var record = arguments.id > 0 ? variables.engagements.findInFirm( arguments.firmId, arguments.id ) : {};

		if ( record.isEmpty() ) {
			return {};
		}

		var matterIds = variables.engagements.matterIdsOf( arguments.firmId, record.id );

		if ( !seesAll( arguments.firmId, arguments.user, matterIds ) ) {
			return {};
		}

		// The id alone would say that an engagement covering a hidden matter exists.
		if (
			val( record.replacesEngagementId ) > 0
			&& !seesAll( arguments.firmId, arguments.user, variables.engagements.matterIdsOf( arguments.firmId, record.replacesEngagementId ) )
		) {
			record.replacesEngagementId = "";
		}

		var headlines = variables.matters.headlines( arguments.firmId, matterIds );

		record[ "matters" ] = [];

		for ( var matterId in matterIds ) {
			record.matters.append( headlines[ toString( matterId ) ] );
		}

		record[ "acceptances" ] = variables.acceptances.listForFirm( arguments.firmId, 0, 0, { "engagement_id" : record.id } );
		record[ "outstanding" ] = outstandingFor( arguments.firmId, matterIds, record.acceptances );

		if ( record.status == "current" ) {
			record.status = record.acceptances.isEmpty() ? "draft" : ( record.outstanding.isEmpty() ? "accepted" : "partly_accepted" );
		}

		return record;
	}

	/* --------------------------------------------------------------- writes */

	/** @input matterIds, title, scope, exclusions?, replacesEngagementId? */
	struct function create( required numeric firmId, required struct user, required struct input ){
		var data      = cleanFields( arguments.input, true );
		var matterIds = readMatters( arguments.firmId, arguments.user, reader.valueOf( arguments.input, "matterIds", [] ) );
		var replaces  = reader.readId( reader.valueOf( arguments.input, "replacesEngagementId" ), "replacesEngagementId", variables.ERROR );

		if ( replaces > 0 ) {
			var old = get( arguments.firmId, arguments.user, replaces );

			if ( old.isEmpty() || !old.matters.some( ( m ) => matterIds.find( m.id ) > 0 ) ) {
				invalid( "replacesEngagementId", "Choose an engagement of the same matter." );
			}

			if ( [ "superseded", "ended" ].find( old.status ) ) {
				invalid( "replacesEngagementId", "That engagement is already #old.status#." );
			}

			data[ "replacesEngagementId" ] = replaces;
		}

		data[ "status" ]          = "current";
		data[ "createdByUserId" ] = val( arguments.user.id );
		data[ "createdByName" ]   = left( arguments.user.name, 150 );

		var newId = 0;

		requireCovers( arguments.firmId, replaces, matterIds );

		transaction {
			requireStillOpen( arguments.firmId, matterIds );
			newId = variables.engagements.insert( arguments.firmId, data ).id;
			variables.engagements.setMatters( arguments.firmId, newId, matterIds );
			note( arguments.firmId, arguments.user, matterIds, "drafted", data.title );
		}

		return get( arguments.firmId, arguments.user, newId );
	}

	/** Change a draft. @input any of matterIds, title, scope, exclusions */
	struct function update(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current   = requireVisible( arguments.firmId, arguments.user, arguments.id );
		var data      = cleanFields( arguments.input, false );
		var matterIds = structKeyExists( arguments.input, "matterIds" )
			? readMatters( arguments.firmId, arguments.user, arguments.input.matterIds )
			: [];

		transaction {
			// Read again under the lock: nobody may accept the old text while it changes.
			variables.engagements.lockStatus( arguments.firmId, current.id );

			if ( get( arguments.firmId, arguments.user, current.id ).status != "draft" ) {
				invalid( "scope", "This engagement has been accepted or has finished, so it cannot change. Make a new one that replaces it." );
			}

			variables.engagements.updateInFirm( arguments.firmId, current.id, arguments.version, data );

			if ( !matterIds.isEmpty() ) {
				requireCovers(
					arguments.firmId,
					val( variables.engagements.findInFirm( arguments.firmId, current.id ).replacesEngagementId ),
					matterIds
				);
				requireStillOpen( arguments.firmId, matterIds );
				variables.engagements.setMatters( arguments.firmId, current.id, matterIds );
			}
		}

		return get( arguments.firmId, arguments.user, current.id );
	}

	/**
	 * Record that one client accepted.
	 *
	 * @version The engagement as the person recording it read it: an edit since
	 *          then means the client accepted something else.
	 * @input   clientId, acceptedOn, acceptanceMethod, acceptedByName?, authorityNote?, evidenceNote?
	 */
	struct function accept(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current  = requireVisible( arguments.firmId, arguments.user, arguments.id );
		var error    = variables.ERROR;
		var clientId = reader.readId( reader.valueOf( arguments.input, "clientId" ), "clientId", error );
		var data     = {
			"engagementId"     : current.id,
			"clientId"         : clientId,
			"acceptedOn"       : variables.clock.readPastDay( reader.valueOf( arguments.input, "acceptedOn" ), "acceptedOn", error ),
			"acceptanceMethod" : reader.readChoice( reader.valueOf( arguments.input, "acceptanceMethod" ), variables.METHODS, "acceptanceMethod", error ),
			"acceptedByName"   : reader.readText( reader.valueOf( arguments.input, "acceptedByName" ), "acceptedByName", 255, error ),
			"authorityNote"    : reader.readText( reader.valueOf( arguments.input, "authorityNote" ), "authorityNote", 1000, error ),
			"evidenceNote"     : reader.readText( reader.valueOf( arguments.input, "evidenceNote" ), "evidenceNote", 1000, error ),
			"recordedByUserId" : val( arguments.user.id ),
			"recordedByName"   : left( arguments.user.name, 150 )
		};

		transaction {
			var status = variables.engagements.lockStatus( arguments.firmId, current.id );
			var fresh  = get( arguments.firmId, arguments.user, current.id );

			if ( fresh.isEmpty() || fresh.version != arguments.version ) {
				throw( type = "Persistence.Stale", message = "Someone else changed this since you opened it. Reload it and check it again." );
			}

			if ( status != "current" ) {
				invalid( "clientId", "This engagement is #status#." );
			}

			var accepting = fresh.outstanding.filter( ( c ) => c.clientId == clientId );

			if ( accepting.isEmpty() ) {
				invalid( "clientId", "Choose a client of the matter who has not accepted yet." );
			}

			data[ "clientName" ] = left( accepting[ 1 ].name, 255 );
			variables.acceptances.insert( arguments.firmId, data );

			var matterIds = fresh.matters.map( ( m ) => m.id );

			note( arguments.firmId, arguments.user, matterIds, "accepted", "#data.clientName#: #fresh.title#" );
			supersedeReplaced( arguments.firmId, arguments.user, current.id );
		}

		return get( arguments.firmId, arguments.user, current.id );
	}

	/** Finish an engagement that is no longer in force, or a draft that went nowhere. @input reason, endedOn? */
	struct function end(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = requireVisible( arguments.firmId, arguments.user, arguments.id );
		var reason  = reader.readText( reader.valueOf( arguments.input, "reason" ), "reason", 1000, variables.ERROR, true );
		var endedOn = reader.valueOf( arguments.input, "endedOn" );

		endedOn = isSimpleValue( endedOn ) && !len( trim( endedOn ) )
			? variables.clock.today()
			: variables.clock.readPastDay( endedOn, "endedOn", variables.ERROR );

		transaction {
			var status = variables.engagements.lockStatus( arguments.firmId, current.id );

			if ( status != "current" ) {
				invalid( "reason", "This engagement is already #status#." );
			}

			variables.engagements.updateInFirm(
				arguments.firmId,
				current.id,
				arguments.version,
				{ "status" : "ended", "endedOn" : endedOn, "endedReason" : reason }
			);
			note( arguments.firmId, arguments.user, current.matters.map( ( m ) => m.id ), "ended", current.title );
		}

		return get( arguments.firmId, arguments.user, current.id );
	}

	/**
	 * A client has left this matter. A replacement that was waiting only for
	 * them is now accepted by everyone, so what it replaces is superseded.
	 * Call inside a `transaction`.
	 */
	function clientRemoved( required numeric firmId, required struct user, required numeric matterId ){
		for ( var id in variables.engagements.idsForMatter( arguments.firmId, arguments.matterId ) ) {
			supersedeReplaced( arguments.firmId, arguments.user, id );
		}
	}

	/** The engagement this one replaces, whoever may see it, for the change log. {} when there is none. */
	struct function replacedBy( required numeric firmId, required numeric id ){
		var replaces = val( variables.engagements.findInFirm( arguments.firmId, arguments.id ).replacesEngagementId );

		return replaces > 0 ? variables.engagements.findInFirm( arguments.firmId, replaces ) : {};
	}

	/* ----------------------------------------------------------- internals */

	/** Once every client has accepted this engagement, the one it replaces is superseded. */
	private function supersedeReplaced( required numeric firmId, required struct user, required numeric id ){
		var record = variables.engagements.findInFirm( arguments.firmId, arguments.id );
		var old    = replacedBy( arguments.firmId, arguments.id );

		if ( record.status != "current" || old.isEmpty() || old.status != "current" ) {
			return;
		}

		var accepted  = variables.acceptances.listForFirm( arguments.firmId, 0, 0, { "engagement_id" : record.id } );
		var matterIds = variables.engagements.matterIdsOf( arguments.firmId, record.id );

		if ( accepted.isEmpty() || !outstandingFor( arguments.firmId, matterIds, accepted ).isEmpty() ) {
			return;
		}

		variables.engagements.supersede( arguments.firmId, old.id );
		note( arguments.firmId, arguments.user, variables.engagements.matterIdsOf( arguments.firmId, old.id ), "superseded", old.title );
	}

	private boolean function seesAll( required numeric firmId, required struct user, required array matterIds ){
		return !arguments.matterIds.isEmpty()
			&& variables.matters.visibleIds( arguments.firmId, val( arguments.user.id ), arguments.matterIds ).len() == arguments.matterIds.len();
	}

	/** A replacement covers every open matter of what it replaces, or one would be left with no engagement in force. */
	private function requireCovers( required numeric firmId, required numeric replaces, required array matterIds ){
		if ( arguments.replaces == 0 ) {
			return;
		}

		for ( var matterId in variables.engagements.matterIdsOf( arguments.firmId, arguments.replaces ) ) {
			if ( !arguments.matterIds.find( matterId ) && variables.matters.findInFirm( arguments.firmId, matterId ).status != "closed" ) {
				invalid( "matterIds", "Cover every open matter of the engagement this one replaces." );
			}
		}
	}

	/** Lock the matters, so none can close before this is saved. In id order, so two people cannot block each other. */
	private function requireStillOpen( required numeric firmId, required array matterIds ){
		for ( var matterId in duplicate( arguments.matterIds ).sort( "numeric" ) ) {
			if ( variables.matters.lockRow( arguments.firmId, matterId ) == "closed" ) {
				invalid( "matterIds", "One of these matters has just been closed." );
			}
		}
	}

	private struct function requireVisible( required numeric firmId, required struct user, required numeric id ){
		var found = get( arguments.firmId, arguments.user, arguments.id );

		if ( found.isEmpty() ) {
			throw( type = "Matters.NotFound", message = "No such engagement." );
		}

		return found;
	}

	private struct function cleanFields( required struct input, required boolean isNew ){
		var data = {};

		for ( var field in [
			{ name : "title", max : 255, mandatory : true },
			{ name : "scope", max : 20000, mandatory : true },
			{ name : "exclusions", max : 20000, mandatory : false }
		] ) {
			if ( arguments.isNew || structKeyExists( arguments.input, field.name ) ) {
				data[ field.name ] = reader.readText(
					reader.valueOf( arguments.input, field.name ),
					field.name,
					field.max,
					variables.ERROR,
					field.mandatory
				);
			}
		}

		return data;
	}

	/** The matter ids sent: each visible and not closed, and all for the same clients. */
	private array function readMatters( required numeric firmId, required struct user, required any given ){
		if ( !isArray( arguments.given ) || arguments.given.isEmpty() || arguments.given.len() > variables.MAX_MATTER_COUNT ) {
			invalid( "matterIds", "Choose at least one matter." );
		}

		var ids        = [];
		var everyone   = {};
		var mostOnOne  = 0;

		for ( var sent in arguments.given ) {
			var matterId = isNull( sent ) ? 0 : reader.readId( sent, "matterIds", variables.ERROR );

			if ( matterId == 0 || !variables.walls.canSee( arguments.firmId, arguments.user, matterId ) ) {
				invalid( "matterIds", "Choose a matter of this firm." );
			}

			var matter = variables.matters.findInFirm( arguments.firmId, matterId );

			if ( matter.status == "closed" ) {
				invalid( "matterIds", "Matter #matter.matterNumber# is closed. Reopen it first." );
			}

			if ( ids.find( matter.id ) ) {
				continue;
			}

			ids.append( matter.id );

			var clientList = variables.parts.clientsFor( arguments.firmId, matter.id );

			mostOnOne = max( mostOnOne, clientList.len() );

			for ( var person in clientList ) {
				everyone[ toString( person.clientId ) ] = true;
			}
		}

		if ( everyone.count() > mostOnOne ) {
			invalid( "matterIds", "These matters are for different clients. Make an engagement for each." );
		}

		return ids;
	}

	/** `{ clientId, name }` of each client of these matters with no acceptance yet. */
	private array function outstandingFor( required numeric firmId, required array matterIds, required array accepted ){
		var settled = {};
		var waiting = [];

		for ( var acceptance in arguments.accepted ) {
			settled[ toString( acceptance.clientId ) ] = true;
		}

		for ( var matterId in arguments.matterIds ) {
			for ( var person in variables.parts.clientsFor( arguments.firmId, matterId ) ) {
				if ( !structKeyExists( settled, toString( person.clientId ) ) ) {
					settled[ toString( person.clientId ) ] = true;
					waiting.append( { "clientId" : person.clientId, "name" : person.name } );
				}
			}
		}

		return waiting;
	}

	/**
	 * A line on each matter's timeline. One that covers several matters is not
	 * named: people kept out of one of them read the timeline of another.
	 */
	private function note( required numeric firmId, required struct user, required array matterIds, required string step, required string about ){
		var summary = "Engagement #arguments.step#" & ( arguments.matterIds.len() == 1 ? ": #arguments.about#" : "" );

		for ( var matterId in arguments.matterIds ) {
			variables.timeline.add( arguments.firmId, matterId, "engagement", summary, "", val( arguments.user.id ), arguments.user.name );
		}
	}

	private function invalid( required string field, required string message ){
		throw( type = variables.ERROR, message = arguments.message, extendedInfo = arguments.field );
	}

}
