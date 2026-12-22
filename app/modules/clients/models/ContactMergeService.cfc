/**
 * Merging a contact recorded twice (plan A04.8). One contact is kept and the
 * other goes: everything that pointed at it points at the kept one, and its
 * details fill the kept one's gaps. There is no undo, so the change log and
 * `contact_merges` keep what it said.
 *
 * What the kept contact already says always wins. Names never disappear: every
 * name the other went by becomes an alias, because a conflict search has to
 * find the person under any of them.
 *
 * A merge is refused, never guessed at, when the two look like two people,
 * and when it would have to change something that may not change (an issued
 * bill, trust money, a matter under a legal hold). The refusals name no
 * matter: whoever is merging may be walled off from it.
 */
component singleton {

	property name="contactService" inject="ContactService@clients";
	property name="contacts"       inject="ContactRepository@clients";
	property name="clientRecords"  inject="ClientRepository@clients";
	property name="names"          inject="ContactNameRepository@clients";
	property name="merges"         inject="ContactMergeRepository@clients";

	variables.MAX_PAIRS = 100;
	variables.ERROR     = "ContactMerge.InvalidMerge";

	/**
	 * Contacts that may have been recorded twice.
	 *
	 * @return `{ pairs : [ { reason, contacts : [ a, b ] } ], more }`
	 */
	struct function likelyDuplicates( required numeric firmId ){
		var found = variables.merges.likelyPairs( arguments.firmId, variables.MAX_PAIRS + 1 );
		var more  = found.len() > variables.MAX_PAIRS;
		var pairs = [];

		if ( more ) {
			found = found.slice( 1, variables.MAX_PAIRS );
		}

		for ( var pair in found ) {
			pairs.append( {
				"reason"   : pair.reason,
				"contacts" : [ variables.contactService.get( arguments.firmId, pair.lowId ), variables.contactService.get( arguments.firmId, pair.highId ) ]
			} );
		}

		return { "pairs" : pairs, "more" : more };
	}

	/**
	 * What merging would do, without doing it.
	 *
	 * @return `{ keep, gone, result, refusals : [ "why not" ] }`; `result` is
	 *         the kept contact's fields, names and lists as they would be
	 * @throws ContactMerge.NotFound, ContactMerge.InvalidMerge
	 */
	struct function plan( required numeric firmId, required numeric keepId, required numeric goneId ){
		var keep = variables.contactService.get( arguments.firmId, arguments.keepId );
		var gone = variables.contactService.get( arguments.firmId, arguments.goneId );

		if ( keep.isEmpty() || gone.isEmpty() ) {
			throw( type = "ContactMerge.NotFound", message = "No such contact." );
		}

		if ( keep.id == gone.id ) {
			throw( type = variables.ERROR, message = "Choose two different contacts.", extendedInfo = "goneId" );
		}

		if ( keep.kind != gone.kind ) {
			return { "keep" : keep, "gone" : gone, "result" : {}, "refusals" : [ "One is a person and the other is an organisation." ] };
		}

		var result = combined( keep, gone );

		return {
			"keep"     : keep,
			"gone"     : gone,
			"result"   : result,
			"refusals" : refusals( arguments.firmId, keep, gone, result )
		};
	}

	/**
	 * @input keepId, goneId, and optionally keepVersion and goneVersion, the
	 *        versions the person compared
	 * @user  `{ id, name }`
	 * @audit see ApiHandler.auditor()
	 *
	 * @return the kept contact
	 * @throws ContactMerge.NotFound, ContactMerge.InvalidMerge, Persistence.Stale
	 */
	struct function merge( required numeric firmId, required struct user, required struct input, required any audit ){
		var keepId = idFrom( arguments.input, "keepId" );
		var goneId = idFrom( arguments.input, "goneId" );
		var after  = {};

		transaction {
			// Before anything is read: the first plain read fixes what the rest
			// of the transaction can see.
			variables.merges.lock( arguments.firmId, [ keepId, goneId ] );

			var planned = plan( arguments.firmId, keepId, goneId );

			refuseIfStale( arguments.input, "keepVersion", planned.keep );
			refuseIfStale( arguments.input, "goneVersion", planned.gone );

			if ( planned.refusals.len() ) {
				throw( type = variables.ERROR, message = planned.refusals.toList( " " ) );
			}

			var clientsMerged = mergeClients( arguments.firmId, planned.keep, planned.gone, arguments.audit );

			variables.merges.dropRepeats( arguments.firmId, goneId, keepId );

			var moved = variables.merges.move( arguments.firmId, "contact", goneId, keepId );

			structAppend( moved, clientsMerged.moved );
			variables.contactService.update( arguments.firmId, keepId, planned.keep.version, planned.result );

			for ( var formerName in planned.gone.previousNames ) {
				variables.names.addPrevious( arguments.firmId, keepId, formerName );
			}

			remove( arguments.firmId, "contact", variables.contacts, goneId );
			variables.merges.record( arguments.firmId, keepId, planned.gone, clientsMerged.retiredNumber, arguments.user );

			after = variables.contactService.get( arguments.firmId, keepId );
			arguments.audit( "merge", "contact", keepId, planned.keep, after );
			arguments.audit( "delete", "contact", goneId, planned.gone, {} );
			// Which records now name the kept contact. A type of its own, not
			// registered with ChangeLogAccess: the ids can be of hidden matters.
			arguments.audit( "merge", "contact_merge", keepId, {}, { "name" : after.displayName, "mergedContactId" : goneId, "moved" : moved } );
		}

		return after;
	}

	/* -------------------------------------------------------------- internals */

	/** The kept contact as it would be: its own answers, with the other's in the gaps. In the shape ContactService.update takes. */
	private struct function combined( required struct keep, required struct gone ){
		var kind   = arguments.keep.kind;
		var detail = duplicate( arguments.keep[ kind ] );
		var other  = arguments.gone[ kind ];

		for ( var field in detail ) {
			// "Known as" changes what the contact is called on screen, so it is
			// not filled in; the name itself is kept as an alias below.
			if ( field != "preferredName" && !len( detail[ field ] ) && structKeyExists( other, field ) ) {
				detail[ field ] = other[ field ];
			}
		}

		var result = {
			"kind"      : kind,
			"status"    : arguments.keep.status == "active" || arguments.gone.status == "active" ? "active" : "archived",
			"notes"     : joinedNotes( arguments.keep.notes, arguments.gone.notes, arguments.gone.displayName ),
			"addresses" : joinedList( arguments.keep.addresses, arguments.gone.addresses, [ "kind", "line1", "line2", "suburb", "state", "postcode", "country" ] ),
			"emails"    : joinedList( arguments.keep.emails, arguments.gone.emails, [ "email" ] ),
			"phones"    : joinedList( arguments.keep.phones, arguments.gone.phones, [ "number" ], "[^a-z0-9+]" ),
			"aliases"   : joinedAliases( arguments.keep, arguments.gone, detail )
		};

		result[ kind ] = detail;

		return result;
	}

	private array function joinedAliases( required struct keep, required struct gone, required struct detail ){
		var aliases = duplicate( arguments.keep.aliases );
		var offered = [ arguments.gone.displayName ];
		var known   = [ arguments.keep.displayName ];

		if ( arguments.gone.kind == "individual" ) {
			offered.append( trim( arguments.gone.individual.givenNames & " " & arguments.gone.individual.familyName ) );
			known.append( trim( arguments.detail.givenNames & " " & arguments.detail.familyName ) );
		} else {
			offered.append( arguments.gone.organisation.tradingName );
			known.append( arguments.detail.tradingName );
		}

		offered.append( arguments.gone.aliases, true );

		for ( var name in offered ) {
			if ( len( name ) && !known.findNoCase( name ) && !aliases.findNoCase( name ) ) {
				aliases.append( name );
			}
		}

		return aliases;
	}

	/**
	 * Both lists, the kept contact's first, without the entries that say the same thing.
	 *
	 * @ignoring A pattern for what makes no difference. Spaces and capitals only
	 *           by default: "1/23" is not "123", and "j.smith@" is not "jsmith@".
	 */
	private array function joinedList( required array mine, required array theirs, required array fields, string ignoring = "\s+" ){
		var joined = [];
		var seen   = [];
		var noise  = arguments.ignoring;

		for ( var entry in duplicate( arguments.mine ).append( duplicate( arguments.theirs ), true ) ) {
			var same = arguments.fields.map( ( field ) => reReplaceNoCase( trim( entry[ field ] ), noise, noise == "\s+" ? " " : "", "all" ) ).toList( "|" );

			if ( seen.findNoCase( same ) ) {
				continue;
			}

			seen.append( same );
			// One primary: the kept contact's, or the other's when it had none.
			entry[ "isPrimary" ] = entry.isPrimary && !joined.some( ( earlier ) => earlier.isPrimary );
			joined.append( entry );
		}

		return joined;
	}

	private string function joinedNotes( required string mine, required string theirs, required string theirName ){
		if ( !len( trim( arguments.theirs ) ) || trim( arguments.theirs ) == trim( arguments.mine ) ) {
			return arguments.mine;
		}

		return trim( arguments.mine & chr( 10 ) & chr( 10 ) & "From the merged contact #arguments.theirName#: " & arguments.theirs );
	}

	private array function refusals( required numeric firmId, required struct keep, required struct gone, required struct result ){
		var found   = [];
		var compare = arguments.keep.kind == "individual"
			? { "dateOfBirth" : "dates of birth", "dateOfDeath" : "dates of death" }
			: { "abn" : "ABNs", "acn" : "ACNs" };

		for ( var field in compare ) {
			var mine   = arguments.keep[ arguments.keep.kind ][ field ];
			var theirs = arguments.gone[ arguments.gone.kind ][ field ];

			if ( len( mine ) && len( theirs ) && mine != theirs ) {
				found.append( "Their #compare[ field ]# differ, so they may be two. If one is a mistake, correct it first." );
			}
		}

		var goneId = arguments.gone.id;

		if ( arguments.keep.relationships.some( ( link ) => link.contactId == goneId || link.relatedContactId == goneId ) ) {
			found.append( "They are recorded as related to each other. If that is a mistake, remove the relationship first." );
		}

		// Says no more than this, and so does the next: the matter may be
		// hidden from whoever is asking.
		if ( variables.contacts.isOnHeldMatter( arguments.firmId, goneId ) ) {
			found.append( "#arguments.gone.displayName# is part of records that must be kept as they are." );
		}

		var bothClients = !arguments.keep.client.isEmpty() && !arguments.gone.client.isEmpty();

		if ( variables.merges.wouldCollide( arguments.firmId, "contact", goneId, arguments.keep.id )
			|| ( bothClients && variables.merges.wouldCollide( arguments.firmId, "client", arguments.gone.client.id, arguments.keep.client.id ) )
			|| variables.merges.areOpposed( arguments.firmId, goneId, arguments.keep.id )
		) {
			found.append( "Both are named on the same matter, engagement or court proceeding. Take one of them off it first." );
		}

		if ( variables.merges.repeatsDiffer( arguments.firmId, goneId, arguments.keep.id ) ) {
			found.append( "Both have the same relationship or authority with the same contact, but with different details. Remove the one that is wrong first." );
		}

		if ( bothClients && variables.merges.hasFixedRecords( arguments.firmId, arguments.gone.client.id ) ) {
			found.append(
				variables.merges.hasFixedRecords( arguments.firmId, arguments.keep.client.id )
					? "Both have bills, payments or trust money under their own client number, and those cannot be changed."
					: "#arguments.gone.displayName# has bills, payments or trust money under client number #arguments.gone.client.clientNumber#, and those cannot be changed. Keep that contact and merge the other into it instead."
			);
		}

		for ( var problem in variables.contactService.problemsWith( arguments.result ) ) {
			found.append( "Together they would have a problem with #problem.field#: #problem.message#" );
		}

		return found;
	}

	/**
	 * Leave the kept contact with one client record: its own, or the other's.
	 *
	 * @return `{ retiredNumber, moved }`: the client number that went, or "", and
	 *         the records moved, as `ContactMergeRepository.move()` gives them
	 */
	private struct function mergeClients( required numeric firmId, required struct keep, required struct gone, required any audit ){
		if ( arguments.gone.client.isEmpty() ) {
			return { "retiredNumber" : "", "moved" : {} };
		}

		var theirs = variables.clientRecords.findInFirm( arguments.firmId, arguments.gone.client.id );

		// Its bills and trust money name the client, not the contact, so the
		// client record moves whole and none of them change.
		if ( arguments.keep.client.isEmpty() ) {
			var changed = variables.clientRecords.updateInFirm( arguments.firmId, theirs.id, theirs.version, { "contactId" : arguments.keep.id } );

			arguments.audit( "update", "client", theirs.id, theirs, changed );

			return { "retiredNumber" : "", "moved" : {} };
		}

		var mine   = variables.clientRecords.findInFirm( arguments.firmId, arguments.keep.client.id );
		var active = mine.status == "active" || theirs.status == "active";
		var notes  = joinedNotes( mine.notes, theirs.notes, "client number " & theirs.clientNumber );

		var moved  = variables.merges.move( arguments.firmId, "client", theirs.id, mine.id );

		var after = variables.clientRecords.updateInFirm(
			arguments.firmId,
			mine.id,
			mine.version,
			{
				"status"   : active ? "active" : "former",
				"openedOn" : compare( mine.openedOn, theirs.openedOn ) <= 0 ? mine.openedOn : theirs.openedOn,
				"closedOn" : active ? "" : ( compare( mine.closedOn, theirs.closedOn ) >= 0 ? mine.closedOn : theirs.closedOn ),
				"notes"    : notes
			}
		);

		remove( arguments.firmId, "client", variables.clientRecords, theirs.id );
		arguments.audit( "merge", "client", mine.id, mine, after );
		arguments.audit( "delete", "client", theirs.id, theirs, {} );

		return { "retiredNumber" : theirs.clientNumber, "moved" : moved };
	}

	/** Delete a record nothing points at any more. A cascade would take what still does with it. */
	private function remove( required numeric firmId, required string type, required any repository, required numeric id ){
		var left = variables.merges.stillPointingAt( arguments.firmId, arguments.type, arguments.id );

		if ( left.len() ) {
			throw( type = "ContactMerge.Unregistered", message = "Not merged: #left.toList( ', ' )# still point at the #arguments.type#. Register them with ContactMergeRegistry." );
		}

		arguments.repository.deleteInFirm( arguments.firmId, arguments.id );
	}

	private numeric function idFrom( required struct input, required string field ){
		var given = structKeyExists( arguments.input, arguments.field ) ? arguments.input[ arguments.field ] : "";

		if ( !isSimpleValue( given ) || !reFind( "^[0-9]{1,18}$", given ) ) {
			throw( type = variables.ERROR, message = "Choose a contact.", extendedInfo = arguments.field );
		}

		return val( given );
	}

	private function refuseIfStale( required struct input, required string field, required struct contact ){
		if ( structKeyExists( arguments.input, arguments.field )
			&& ( !isSimpleValue( arguments.input[ arguments.field ] ) || val( arguments.input[ arguments.field ] ) != arguments.contact.version )
		) {
			throw( type = "ContactMerge.Stale", message = "#arguments.contact.displayName# has been changed since you compared them. Look again before merging." );
		}
	}

}
