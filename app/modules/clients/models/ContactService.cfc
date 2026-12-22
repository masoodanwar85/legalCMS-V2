/**
 * Contacts: every person and organisation the firm deals with (plan A04).
 *
 * A contact is an individual or an organisation, fixed when it is created.
 * Its display and sort names are built here from the detail fields, so a list
 * always reads the same way. When a name changes, the old one is kept as a
 * former name: a conflict search years later must still find "Jane Smith"
 * after she becomes "Jane Citizen".
 *
 * Two people are two contacts, always. Spouses making mirror wills are linked
 * with a `spouse` relationship, never merged into one record.
 *
 * Addresses, emails, phones and aliases are sent with the contact and replace
 * its lists when present. The contact row is written on every change, so its
 * version catches a stale edit of any of them.
 */
component singleton {

	property name="contacts"      inject="ContactRepository@clients";
	property name="details"       inject="ContactDetailRepository@clients";
	property name="addresses"     inject="ContactAddressRepository@clients";
	property name="emails"        inject="ContactEmailRepository@clients";
	property name="phones"        inject="ContactPhoneRepository@clients";
	property name="names"         inject="ContactNameRepository@clients";
	property name="relationships" inject="ContactRelationshipRepository@clients";
	property name="clientRecords" inject="ClientRepository@clients";
	property name="merges"        inject="ContactMergeRepository@clients";

	variables.KIND_LIST   = [ "individual", "organisation" ];
	variables.STATUS_LIST = [ "active", "archived" ];
	variables.ORG_TYPES   = [ "company", "trust", "partnership", "association", "government", "other" ];

	variables.DETAIL_RULES = {
		"individual" : {
			"title"         : { max : 30 },
			"givenNames"    : { max : 150 },
			"middleNames"   : { max : 150 },
			"familyName"    : { max : 150 },
			"preferredName" : { max : 100 },
			"dateOfBirth"   : { date : true },
			"dateOfDeath"   : { date : true },
			"occupation"    : { max : 150 }
		},
		"organisation" : {
			"legalName"        : { max : 300 },
			"tradingName"      : { max : 300 },
			"organisationType" : { oneOf : "ORG_TYPES" },
			"abn"              : { abn : true },
			"acn"              : { acn : true }
		}
	};

	// What each list accepts. `kinds` are the allowed values of `kind`.
	variables.LIST_RULES = {
		"addresses" : {
			label  : "Address",
			kinds  : [ "postal", "residential", "business", "other" ],
			fields : {
				"line1"    : { max : 255, required : true },
				"line2"    : { max : 255 },
				"suburb"   : { max : 100 },
				"state"    : { max : 50 },
				"postcode" : { max : 10 },
				"country"  : { max : 100 }
			}
		},
		"emails" : {
			label  : "Email",
			kinds  : [ "work", "personal", "other" ],
			fields : { "email" : { max : 191, required : true, email : true } }
		},
		"phones" : {
			label  : "Phone",
			kinds  : [ "mobile", "work", "home", "fax", "other" ],
			fields : { "number" : { max : 50, required : true, phone : true } }
		}
	};

	variables.MAX_LIST_ROWS = 20;

	/* ---------------------------------------------------------------- reads */

	numeric function count( required numeric firmId, struct filters = {} ){
		return variables.contacts.countSearch( arguments.firmId, cleanFilters( arguments.filters ) );
	}

	/**
	 * A page of contacts, each with its primary email and phone and, if it is
	 * a client, its client number.
	 *
	 * @filters q, kind, status
	 */
	array function list(
		required numeric firmId,
		struct filters = {},
		numeric limit  = 25,
		numeric offset = 0
	){
		var page = variables.contacts.search(
			arguments.firmId,
			cleanFilters( arguments.filters ),
			arguments.limit,
			arguments.offset
		);
		var ids         = page.map( ( c ) => c.id );
		var emailsFound = variables.emails.listFor( arguments.firmId, ids );
		var phonesFound = variables.phones.listFor( arguments.firmId, ids );
		var clientsFound = variables.clientRecords.forContacts( arguments.firmId, ids );

		for ( var i = 1; i <= page.len(); i++ ) {
			var key    = toString( page[ i ].id );
			var record = page[ i ];

			record[ "primaryEmail" ] = structKeyExists( emailsFound, key ) ? emailsFound[ key ][ 1 ].email : "";
			record[ "primaryPhone" ] = structKeyExists( phonesFound, key ) ? phonesFound[ key ][ 1 ].number : "";
			record[ "client" ]       = valueOf( clientsFound, key, {} );
			page[ i ]                = record;
		}

		return page;
	}

	/**
	 * One contact with its details, lists, names, relationships and client
	 * record, or an empty struct when this firm has none with that id.
	 */
	struct function get( required numeric firmId, required numeric id ){
		var record = variables.contacts.findInFirm( arguments.firmId, arguments.id );

		if ( record.isEmpty() ) {
			return {};
		}

		var key       = toString( record.id );
		var ids       = [ record.id ];
		var found     = variables.details.detailsFor( arguments.firmId, record.kind, ids );
		var listed    = {
			"addresses" : variables.addresses.listFor( arguments.firmId, ids ),
			"emails"    : variables.emails.listFor( arguments.firmId, ids ),
			"phones"    : variables.phones.listFor( arguments.firmId, ids )
		};
		var nameSets  = variables.names.namesFor( arguments.firmId, ids );
		var clientRow = variables.clientRecords.forContacts( arguments.firmId, ids );

		record[ record.kind ] = valueOf( found, key, {} );

		for ( var listName in listed ) {
			record[ listName ] = valueOf( listed[ listName ], key, [] );
		}

		record[ "aliases" ]       = structKeyExists( nameSets, key ) ? nameSets[ key ].aliases : [];
		record[ "previousNames" ] = structKeyExists( nameSets, key ) ? nameSets[ key ].previous : [];
		record[ "relationships" ] = variables.relationships.listForContact( arguments.firmId, record.id );
		record[ "client" ]        = valueOf( clientRow, key, {} );
		record[ "mergedFrom" ]    = variables.merges.mergedInto( arguments.firmId, record.id );

		return record;
	}

	/* --------------------------------------------------------------- writes */

	/**
	 * @input kind ("individual" or "organisation"), the detail struct named
	 *        after the kind, and optionally status, notes, addresses, emails,
	 *        phones, aliases.
	 *
	 * @throws Contacts.InvalidContact (field in extendedInfo)
	 */
	struct function create( required numeric firmId, required struct input ){
		var kind = cleanKind( arguments.input );
		var detail = cleanDetail( kind, arguments.input, {} );
		var data   = cleanCommon( arguments.input );
		var lists  = cleanLists( arguments.input );
		var aliases = cleanAliases( arguments.input );
		var naming = namesOf( kind, detail );

		data[ "kind" ]        = kind;
		data[ "displayName" ] = naming.display;
		data[ "sortName" ]    = naming.sort;

		if ( !structKeyExists( data, "status" ) ) {
			data[ "status" ] = "active";
		}

		var created = {};

		transaction {
			created = variables.contacts.insert( arguments.firmId, data );
			variables.details.save( arguments.firmId, created.id, kind, detail, true );
			saveLists( arguments.firmId, created.id, lists, aliases );
		}

		return get( arguments.firmId, created.id );
	}

	/**
	 * Everything `create` would refuse in this input, without saving it: all
	 * of it at once, where `create` stops at the first. For an import's preview.
	 *
	 * @return [ { field, message } ], empty when it would be accepted
	 */
	array function problemsWith( required struct input ){
		var trial = duplicate( arguments.input );
		var found = [];
		var seen  = {};

		// Each refusal names its field. Take that field out and try again,
		// until nothing is refused or the same field is refused twice (a
		// missing name cannot be taken out).
		for ( var attempt = 1; attempt <= 30; attempt++ ) {
			try {
				var kind = cleanKind( trial );

				cleanDetail( kind, trial, {} );
				cleanCommon( trial );
				cleanLists( trial );
				cleanAliases( trial );

				return found;
			} catch ( "Contacts.InvalidContact" e ) {
				var field = e.extendedInfo;

				if ( structKeyExists( seen, field ) ) {
					return found;
				}

				seen[ field ] = true;
				found.append( { "field" : field, "message" : e.message } );
				structDelete( trial, field );

				for ( var part in variables.KIND_LIST ) {
					if ( structKeyExists( trial, part ) ) {
						structDelete( trial[ part ], field );
					}
				}
			}
		}

		return found;
	}

	/**
	 * Only what is sent changes: detail fields merge into the current ones,
	 * and a list that is sent replaces the current list.
	 *
	 * @throws Contacts.NotFound, Contacts.InvalidContact, Persistence.Stale
	 */
	struct function update(
		required numeric firmId,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = get( arguments.firmId, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Contacts.NotFound", message = "No such contact." );
		}

		if ( structKeyExists( arguments.input, "kind" ) && arguments.input.kind != current.kind ) {
			invalid( "kind", "A contact cannot change between individual and organisation. Create a new contact instead." );
		}

		var detail  = cleanDetail( current.kind, arguments.input, current[ current.kind ] );
		var data    = cleanCommon( arguments.input );
		var lists   = cleanLists( arguments.input );
		var aliases = cleanAliases( arguments.input );
		var naming  = namesOf( current.kind, detail );

		data[ "displayName" ] = naming.display;
		data[ "sortName" ]    = naming.sort;

		transaction {
			// Always written, so the version moves even when only a list
			// changed, and a stale edit of a list is caught too.
			variables.contacts.updateInFirm( arguments.firmId, arguments.id, arguments.version, data );
			variables.details.save( arguments.firmId, arguments.id, current.kind, detail, false );

			if ( naming.display != current.displayName ) {
				variables.names.addPrevious( arguments.firmId, arguments.id, current.displayName );
			}

			saveLists( arguments.firmId, arguments.id, lists, aliases );
		}

		return get( arguments.firmId, arguments.id );
	}

	/**
	 * Delete a contact who is not and never was a client. Relationships,
	 * names and lists go with it.
	 *
	 * @throws Contacts.NotFound
	 * @throws Contacts.RecordInUse when it has a client record or is named on a held matter (archive it instead)
	 */
	function delete( required numeric firmId, required numeric id ){
		var current = variables.contacts.findInFirm( arguments.firmId, arguments.id );

		if ( current.isEmpty() ) {
			throw( type = "Contacts.NotFound", message = "No such contact." );
		}

		var clientRow = variables.clientRecords.forContacts( arguments.firmId, [ current.id ] );

		if ( !clientRow.isEmpty() ) {
			throw(
				type    = "Contacts.RecordInUse",
				message = "This contact is or was a client, and is kept for conflict checks. Archive it instead."
			);
		}

		// Says no more than this: the matter may be hidden from whoever is asking.
		if ( variables.contacts.isOnHeldMatter( arguments.firmId, current.id ) ) {
			throw(
				type    = "Contacts.RecordInUse",
				message = "This contact is part of records that must be kept. Archive it instead."
			);
		}

		variables.contacts.deleteInFirm( arguments.firmId, arguments.id );

		return this;
	}

	/* ----------------------------------------------------- relationships */

	array function listRelationships( required numeric firmId, required numeric contactId ){
		return variables.relationships.listForContact( arguments.firmId, arguments.contactId );
	}

	struct function getRelationship( required numeric firmId, required numeric id ){
		return variables.relationships.findInFirm( arguments.firmId, arguments.id );
	}

	/**
	 * @input contactId, relatedContactId, relationship, and description
	 *        (required when the relationship is `other`).
	 *
	 * @throws Contacts.InvalidRelationship (field in extendedInfo)
	 * @throws Contacts.RelationshipExists
	 */
	struct function createRelationship( required numeric firmId, required struct input ){
		var contactId = relationshipContact( arguments.firmId, arguments.input, "contactId" );
		var relatedId = relationshipContact( arguments.firmId, arguments.input, "relatedContactId" );

		if ( contactId == relatedId ) {
			invalidRelationship( "relatedContactId", "A contact cannot be related to itself." );
		}

		var allowed = [
			"spouse", "domestic_partner", "parent", "child", "sibling", "relative",
			"director", "secretary", "shareholder", "partner", "employee",
			"trustee", "attorney", "guardian", "executor", "other"
		];
		var relationship = isSimpleValue( arguments.input.relationship ?: "" ) ? trim( arguments.input.relationship ?: "" ) : "";

		if ( !allowed.findNoCase( relationship ) ) {
			invalidRelationship( "relationship", "Choose one of: #allowed.toList( ', ' )#." );
		}

		relationship = lCase( relationship );

		var description = isSimpleValue( arguments.input.description ?: "" ) ? trim( arguments.input.description ?: "" ) : "";

		if ( len( description ) > 255 ) {
			invalidRelationship( "description", "Must be 255 characters or fewer." );
		}

		if ( relationship == "other" && !len( description ) ) {
			invalidRelationship( "description", "Say what the relationship is." );
		}

		// Spouses and siblings read the same both ways: B-spouse-A repeats A-spouse-B.
		var symmetric = [ "spouse", "domestic_partner", "sibling", "relative" ];

		if ( variables.relationships.exists( arguments.firmId, contactId, relatedId, relationship )
			|| (
				symmetric.findNoCase( relationship )
				&& variables.relationships.exists( arguments.firmId, relatedId, contactId, relationship )
			)
		) {
			throw( type = "Contacts.RelationshipExists", message = "That relationship is already recorded." );
		}

		return variables.relationships.insert(
			arguments.firmId,
			{
				contactId        : contactId,
				relatedContactId : relatedId,
				relationship     : relationship,
				description      : description
			}
		);
	}

	/**
	 * @throws Contacts.NotFound
	 */
	function deleteRelationship( required numeric firmId, required numeric id ){
		if ( variables.relationships.findInFirm( arguments.firmId, arguments.id ).isEmpty() ) {
			throw( type = "Contacts.NotFound", message = "No such relationship." );
		}

		variables.relationships.deleteInFirm( arguments.firmId, arguments.id );

		return this;
	}

	/* --------------------------------------------------- number checks */

	/**
	 * An Australian Business Number: 11 digits whose weighted sum, after
	 * taking 1 from the first digit, divides by 89 (the ATO's published check).
	 */
	boolean function isValidAbn( required string digits ){
		if ( !reFind( "^[0-9]{11}$", arguments.digits ) ) {
			return false;
		}

		var weights = [ 10, 1, 3, 5, 7, 9, 11, 13, 15, 17, 19 ];
		var total   = 0;

		for ( var position = 1; position <= 11; position++ ) {
			var digit = val( mid( arguments.digits, position, 1 ) );

			if ( position == 1 ) {
				digit = digit - 1;
			}

			total += digit * weights[ position ];
		}

		return total mod 89 == 0;
	}

	/**
	 * An Australian Company Number: 9 digits, the last a check digit over the
	 * first eight (ASIC's published check).
	 */
	boolean function isValidAcn( required string digits ){
		if ( !reFind( "^[0-9]{9}$", arguments.digits ) ) {
			return false;
		}

		var weights = [ 8, 7, 6, 5, 4, 3, 2, 1 ];
		var total   = 0;

		for ( var position = 1; position <= 8; position++ ) {
			total += val( mid( arguments.digits, position, 1 ) ) * weights[ position ];
		}

		return ( 10 - ( total mod 10 ) ) mod 10 == val( mid( arguments.digits, 9, 1 ) );
	}

	/* ----------------------------------------------------------- internals */

	private struct function cleanFilters( required struct filters ){
		var cleaned = { "q" : "", "kind" : "", "status" : "" };

		for ( var name in cleaned ) {
			if ( structKeyExists( arguments.filters, name ) && isSimpleValue( arguments.filters[ name ] ) ) {
				cleaned[ name ] = trim( arguments.filters[ name ] );
			}
		}

		// An unknown kind or status filters to nothing rather than to everything.
		if ( len( cleaned.kind ) && !variables.KIND_LIST.findNoCase( cleaned.kind ) ) {
			cleaned.kind = "none";
		}

		if ( len( cleaned.status ) && !variables.STATUS_LIST.findNoCase( cleaned.status ) ) {
			cleaned.status = "none";
		}

		cleaned.q = left( cleaned.q, 100 );

		return cleaned;
	}

	private string function cleanKind( required struct input ){
		var given = arguments.input.kind ?: "";

		if ( !isSimpleValue( given ) || !variables.KIND_LIST.findNoCase( trim( given ) ) ) {
			invalid( "kind", "Choose individual or organisation." );
		}

		return lCase( trim( given ) );
	}

	/**
	 * The kind's detail fields: the current values with what was sent laid
	 * over them, checked. Every key of the kind is present in the result.
	 */
	private struct function cleanDetail( required string kind, required struct input, required struct current ){
		var rules   = variables.DETAIL_RULES[ arguments.kind ];
		var sent    = valueOf( arguments.input, arguments.kind, {} );
		var merged  = {};

		if ( !isStruct( sent ) ) {
			invalid( arguments.kind, "Must be an object of #arguments.kind# details." );
		}

		for ( var key in variables.details.keysFor( arguments.kind ) ) {
			merged[ key ] = valueOf( arguments.current, key, "" );
		}

		for ( var field in rules ) {
			if ( !structKeyExists( sent, field ) ) {
				continue;
			}

			var given = sent[ field ];
			var rule  = rules[ field ];

			if ( isNull( given ) ) {
				given = "";
			}

			if ( !isSimpleValue( given ) ) {
				invalid( field, "Must be text." );
			}

			var text = trim( given );

			if ( rule.date ?: false ) {
				text = cleanDate( text, field );
			} else if ( rule.abn ?: false ) {
				text = reReplace( text, "\s", "", "all" );
				if ( len( text ) && !isValidAbn( text ) ) {
					invalid( field, "That is not a valid ABN. Check the 11 digits." );
				}
			} else if ( rule.acn ?: false ) {
				text = reReplace( text, "\s", "", "all" );
				if ( len( text ) && !isValidAcn( text ) ) {
					invalid( field, "That is not a valid ACN. Check the 9 digits." );
				}
			} else if ( structKeyExists( rule, "oneOf" ) ) {
				var choices = variables[ rule.oneOf ];
				if ( !choices.findNoCase( text ) ) {
					invalid( field, "Choose one of: #choices.toList( ', ' )#." );
				}
				text = lCase( text );
			} else if ( len( text ) > rule.max ) {
				invalid( field, "Must be #rule.max# characters or fewer." );
			}

			merged[ field ] = text;
		}

		if ( arguments.kind == "individual" ) {
			if ( !len( merged.givenNames ) && !len( merged.familyName ) ) {
				invalid( "familyName", "Give a family name, a given name, or both." );
			}

			if ( len( merged.dateOfBirth ) && len( merged.dateOfDeath ) && compare( merged.dateOfDeath, merged.dateOfBirth ) < 0 ) {
				invalid( "dateOfDeath", "Cannot be before the date of birth." );
			}
		} else {
			if ( !len( merged.legalName ) ) {
				invalid( "legalName", "This field is required." );
			}

			if ( !len( merged.organisationType ) ) {
				merged[ "organisationType" ] = "company";
			}
		}

		return merged;
	}

	private struct function cleanCommon( required struct input ){
		var data = {};

		if ( structKeyExists( arguments.input, "status" ) ) {
			var status = isSimpleValue( arguments.input.status ) ? lCase( trim( arguments.input.status ) ) : "";

			if ( !variables.STATUS_LIST.find( status ) ) {
				invalid( "status", "Choose active or archived." );
			}

			data[ "status" ] = status;
		}

		if ( structKeyExists( arguments.input, "notes" ) ) {
			if ( !isSimpleValue( arguments.input.notes ) ) {
				invalid( "notes", "Must be text." );
			}

			if ( len( arguments.input.notes ) > 5000 ) {
				invalid( "notes", "Must be 5000 characters or fewer." );
			}

			data[ "notes" ] = trim( arguments.input.notes );
		}

		return data;
	}

	/**
	 * The lists that were sent, checked: list name -> rows. A list not sent is
	 * absent, and is left as it is.
	 */
	private struct function cleanLists( required struct input ){
		var cleaned = {};

		for ( var listName in variables.LIST_RULES ) {
			if ( !structKeyExists( arguments.input, listName ) ) {
				continue;
			}

			var spec = variables.LIST_RULES[ listName ];
			var sent = arguments.input[ listName ];

			if ( !isArray( sent ) ) {
				invalid( listName, "Must be a list." );
			}

			if ( sent.len() > variables.MAX_LIST_ROWS ) {
				invalid( listName, "At most #variables.MAX_LIST_ROWS# entries." );
			}

			var rows        = [];
			var primaryUsed = false;

			for ( var n = 1; n <= sent.len(); n++ ) {
				var entry  = sent[ n ];
				var prefix = "#spec.label# #n#: ";

				if ( !isStruct( entry ) ) {
					invalid( listName, prefix & "must be an object." );
				}

				var row  = { "kind" : spec.kinds[ 1 ], "isPrimary" : false };
				var kindGiven = entry.kind ?: "";

				if ( len( kindGiven ) ) {
					if ( !isSimpleValue( kindGiven ) || !spec.kinds.findNoCase( kindGiven ) ) {
						invalid( listName, prefix & "type must be one of #spec.kinds.toList( ', ' )#." );
					}
					row[ "kind" ] = lCase( kindGiven );
				}

				for ( var fieldName in spec.fields ) {
					var fieldRule = spec.fields[ fieldName ];
					var value     = valueOf( entry, fieldName, "" );

					if ( !isSimpleValue( value ) ) {
						invalid( listName, prefix & "#fieldName# must be text." );
					}

					value = trim( value );

					if ( ( fieldRule.required ?: false ) && !len( value ) ) {
						invalid( listName, prefix & "#fieldName# is required." );
					}

					if ( len( value ) > fieldRule.max ) {
						invalid( listName, prefix & "#fieldName# must be #fieldRule.max# characters or fewer." );
					}

					if ( ( fieldRule.email ?: false ) && len( value ) && !isValid( "email", value ) ) {
						invalid( listName, prefix & "[#value#] is not a usable email address." );
					}

					if ( ( fieldRule.phone ?: false ) && len( value ) && !reFind( "^\+?[0-9 ()\-]{6,}$", value ) ) {
						invalid( listName, prefix & "use digits, spaces, brackets, - and a leading + only." );
					}

					row[ fieldName ] = value;
				}

				if ( listName == "addresses" && !len( row.country ) ) {
					row[ "country" ] = "Australia";
				}

				var wantsPrimary = entry.isPrimary ?: false;

				if ( isSimpleValue( wantsPrimary ) && isBoolean( wantsPrimary ) && wantsPrimary ) {
					if ( primaryUsed ) {
						invalid( listName, "Only one entry can be the primary one." );
					}
					primaryUsed      = true;
					row[ "isPrimary" ] = true;
				}

				rows.append( row );
			}

			// Something is always primary when there is anything at all.
			if ( !primaryUsed && rows.len() ) {
				rows[ 1 ][ "isPrimary" ] = true;
			}

			cleaned[ listName ] = rows;
		}

		return cleaned;
	}

	/**
	 * The aliases that were sent: `{ sent : boolean, names : [] }`. When
	 * `aliases` is absent, `sent` is false and the current ones are kept.
	 */
	private struct function cleanAliases( required struct input ){
		if ( !structKeyExists( arguments.input, "aliases" ) ) {
			return { sent : false, names : [] };
		}

		if ( !isArray( arguments.input.aliases ) ) {
			invalid( "aliases", "Must be a list of names." );
		}

		var kept = [];

		for ( var alias in arguments.input.aliases ) {
			if ( !isSimpleValue( alias ) || len( trim( alias ) ) > 300 ) {
				invalid( "aliases", "Each alias must be text of 300 characters or fewer." );
			}

			if ( len( trim( alias ) ) && !kept.findNoCase( trim( alias ) ) ) {
				kept.append( trim( alias ) );
			}
		}

		if ( kept.len() > variables.MAX_LIST_ROWS ) {
			invalid( "aliases", "At most #variables.MAX_LIST_ROWS# aliases." );
		}

		return { sent : true, names : kept };
	}

	private function saveLists(
		required numeric firmId,
		required numeric contactId,
		required struct lists,
		required struct aliases
	){
		if ( structKeyExists( arguments.lists, "addresses" ) ) {
			variables.addresses.replaceFor( arguments.firmId, arguments.contactId, arguments.lists.addresses );
		}

		if ( structKeyExists( arguments.lists, "emails" ) ) {
			variables.emails.replaceFor( arguments.firmId, arguments.contactId, arguments.lists.emails );
		}

		if ( structKeyExists( arguments.lists, "phones" ) ) {
			variables.phones.replaceFor( arguments.firmId, arguments.contactId, arguments.lists.phones );
		}

		if ( arguments.aliases.sent ) {
			variables.names.replaceAliases( arguments.firmId, arguments.contactId, arguments.aliases.names );
		}
	}

	/**
	 * How a contact is shown and sorted.
	 *
	 *     individual   display "Jane Citizen" (preferred name if any, else given names)
	 *                  sort    "Citizen, Jane Mary"
	 *     organisation display and sort: the legal name
	 */
	private struct function namesOf( required string kind, required struct detail ){
		if ( arguments.kind == "organisation" ) {
			return { display : arguments.detail.legalName, sort : arguments.detail.legalName };
		}

		var shownFirst = len( arguments.detail.preferredName ) ? arguments.detail.preferredName : arguments.detail.givenNames;
		var display    = trim( shownFirst & " " & arguments.detail.familyName );
		var sortable   = len( arguments.detail.familyName )
			? arguments.detail.familyName & ( len( arguments.detail.givenNames ) ? ", " & arguments.detail.givenNames : "" )
			: arguments.detail.givenNames;

		return { display : left( display, 300 ), sort : left( sortable, 300 ) };
	}

	private numeric function relationshipContact( required numeric firmId, required struct input, required string field ){
		var given = valueOf( arguments.input, arguments.field, "" );

		// Another firm's id reads as "no such", the same as one that never existed.
		if ( !isSimpleValue( given )
			|| !reFind( "^[0-9]+$", given )
			|| variables.contacts.findInFirm( arguments.firmId, val( given ) ).isEmpty()
		) {
			invalidRelationship( arguments.field, "Choose a contact of this firm." );
		}

		return val( given );
	}

	private string function cleanDate( required string text, required string field ){
		if ( !len( arguments.text ) ) {
			return "";
		}

		// Shape first: `isDate()` alone accepts "1/2/26", which reads as a
		// different day in Sydney than in New York.
		if ( !reFind( "^\d{4}-\d{2}-\d{2}$", arguments.text ) ) {
			invalid( arguments.field, "Must be a date (yyyy-mm-dd)." );
		}

		var parts   = listToArray( arguments.text, "-" );
		var monthNo = val( parts[ 2 ] );
		var dayNo   = val( parts[ 3 ] );

		if ( monthNo < 1 || monthNo > 12 || dayNo < 1 || dayNo > daysInMonth( createDate( val( parts[ 1 ] ), monthNo, 1 ) ) ) {
			invalid( arguments.field, "That date does not exist." );
		}

		return arguments.text;
	}

	/**
	 * `s[ key ]`, or the fallback when the key is missing or null. A bracket
	 * lookup of a missing key raises on Adobe even with `?:` after it.
	 */
	private any function valueOf( required struct source, required string key, required any fallback ){
		if ( !structKeyExists( arguments.source, arguments.key ) ) {
			return arguments.fallback;
		}

		var found = arguments.source[ arguments.key ];

		return isNull( found ) ? arguments.fallback : found;
	}

	private function invalid( required string field, required string message ){
		throw( type = "Contacts.InvalidContact", message = arguments.message, extendedInfo = arguments.field );
	}

	private function invalidRelationship( required string field, required string message ){
		throw( type = "Contacts.InvalidRelationship", message = arguments.message, extendedInfo = arguments.field );
	}

}
