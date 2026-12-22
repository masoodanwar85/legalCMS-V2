/**
 * Works out what an import would do: for each row, whether it becomes a new
 * record, uses one that is already there, is left out, or cannot go in yet
 * and why. It changes nothing.
 *
 * The preview and the import itself both run this, so what the person
 * approved and what is saved come from the same rules.
 *
 *     outcome   create   a new contact (and client) or matter
 *               use      the same person as a contact here, or as an earlier row
 *               skip     left out
 *               decide   looks like someone else: the person has to say
 *               problem  something in the row has to be corrected
 *
 * **Nothing is merged on its own.** A likeness (name, email, phone, ABN) is
 * shown and a person chooses. Choosing "same" uses the record that is there as
 * it is: the row's own details are not copied over it. Only its client number
 * and dates are used, when that record is not a client yet.
 */
component singleton {

	property name="contactService" inject="ContactService@clients";
	property name="clientService"  inject="ClientService@clients";

	variables.CLIENT_WORDS = { "yes" : "active", "y" : "active", "current" : "active", "active" : "active", "former" : "former", "no" : "none", "n" : "none" };
	variables.YES_WORDS    = [ "yes", "y", "true" ];
	variables.NO_WORDS     = [ "no", "n", "false" ];

	/**
	 * @rows      ImportTemplate.readFile()'s `people` and `matters`
	 * @decisions { people : { "14" : { choice : skip|same|different, match } }, matters : { ... } }
	 * @existing  ImportLookupRepository.load(): what the firm already has
	 * @today     yyyy-mm-dd: the latest day a date may be
	 *
	 * @return { people : [ row ], matters : [ row ], counts, ready }
	 *         A row: { row, name, outcome, choice, match, matches, problems, notes }
	 *         and, for the importer only, `work`: what to save.
	 */
	struct function plan( required struct rows, required struct decisions, required struct existing, required string today ){
		var state = {
			"existing"      : arguments.existing,
			"today"         : arguments.today,
			"entities"      : {},
			"index"         : { "name" : {}, "email" : {}, "phone" : {}, "abn" : {} },
			"clientNumbers" : {},
			"matterNumbers" : {},
			"matterTitles"  : {}
		};
		var people  = [];
		var matters = [];

		for ( var row in arguments.rows.people ) {
			people.append( planPerson( state, row, decisionFor( arguments.decisions, "people", row.row ) ) );
		}

		for ( var row in arguments.rows.matters ) {
			matters.append( planMatter( state, row, decisionFor( arguments.decisions, "matters", row.row ) ) );
		}

		var counts = countUp( people, matters );

		return {
			"people"  : people,
			"matters" : matters,
			"counts"  : counts,
			"ready"   : counts.problems == 0 && counts.undecided == 0 && counts.contacts + counts.clients + counts.matters > 0
		};
	}

	/* --------------------------------------------------------------- people */

	private struct function planPerson( required struct state, required struct source, required struct decision ){
		var values = arguments.source.values;
		var kind   = kindOf( values.kind );
		var input  = contactInput( kind, values );
		var line   = {
			"row"      : arguments.source.row,
			"name"     : nameOf( kind, values ),
			"outcome"  : "",
			"choice"   : arguments.decision.choice,
			"match"    : arguments.decision.match,
			"matches"  : [],
			"problems" : [],
			"notes"    : [],
			"work"     : {}
		};

		if ( arguments.decision.choice == "skip" ) {
			line.outcome = "skip";
			// Remembered by name, so a matter for them can say why it has no client.
			remember( arguments.state, "row:#line.row#", { "name" : line.name, "skipped" : true, "undecided" : false, "row" : line.row }, namesIn( kind, values ) );

			return line;
		}

		line.matches = matchesFor( arguments.state, kind, values );

		var chosen = arguments.decision.match;
		var target = line.matches.filter( ( m ) => m.key == chosen && m.canUse );
		var isSame = arguments.decision.choice == "same" && target.len() == 1;

		// A choice naming a record that is no longer a match counts for nothing.
		if ( arguments.decision.choice == "same" && !isSame ) {
			line.choice = "";
			line.match  = "";
		}

		var entity = {};

		if ( isSame ) {
			line.outcome = "use";
			entity       = arguments.state.entities[ chosen ];
		} else {
			line.problems = plainProblems( arguments.source.problems, contactService.problemsWith( input ) );
			line.outcome  = line.matches.isEmpty() || line.choice == "different" ? "create" : "decide";
			entity        = {
				"key"           : "row:#line.row#",
				"row"           : line.row,
				"name"          : line.name,
				"kind"          : kind,
				"isArchived"    : false,
				"clientNumber"  : "",
				"clientStatus"  : "",
				"isNewClient"   : false,
				"skipped"       : false,
				"undecided"     : line.outcome == "decide"
			};
			line.work[ "contact" ] = input;
		}

		line.work[ "key" ] = entity.key;
		planClient( arguments.state, line, values, entity );

		// The rest of the row is not used for a record that is here, but what makes it a client is.
		if ( isSame && structKeyExists( line.work, "client" ) ) {
			line.problems.append(
				plainProblems( arguments.source.problems.filter( ( p ) => [ "client", "clientNumber", "clientSince", "clientUntil" ].find( p.field ) > 0 ), [] ),
				true
			);
		}

		if ( line.problems.len() ) {
			line.outcome = "problem";
		}

		if ( isSame ) {
			indexNames( arguments.state, entity.key, namesIn( kind, values ) );
		} else {
			remember( arguments.state, entity.key, entity, namesIn( kind, values ) );
			indexOne( arguments.state, "email", lCase( values.email ), entity.key );
			indexOne( arguments.state, "phone", digitsOf( values.mobile ), entity.key );
			indexOne( arguments.state, "phone", digitsOf( values.phone ), entity.key );
			indexOne( arguments.state, "abn", reReplace( values.abn, "\s", "", "all" ), entity.key );
		}

		return line;
	}

	/** What the row says about being a client, put on the record it is about. */
	private function planClient( required struct state, required struct line, required struct values, required struct entity ){
		var word   = lCase( arguments.values.client );
		var number = arguments.values.clientNumber;
		var status = "none";

		if ( len( word ) ) {
			if ( !structKeyExists( variables.CLIENT_WORDS, word ) ) {
				problem( arguments.line, "Client?: use Yes, Former or No." );
				return;
			}
			status = variables.CLIENT_WORDS[ word ];
		} else if ( len( number ) ) {
			// A client number says it: nobody numbers people who are not clients.
			status = "active";
		}

		if ( status == "none" ) {
			if ( len( number ) ) {
				problem( arguments.line, "Client number: this row says it is not a client. Clear the number, or put Yes or Former under Client?." );
			}
			return;
		}

		var isUsable = !len( number ) || clientService.isUsableNumber( number );

		if ( !isUsable ) {
			problem( arguments.line, "Client number: use up to 40 letters, digits, / - or . only." );
		}

		if ( len( arguments.entity.clientStatus ) ) {
			if ( len( number ) && compareNoCase( number, arguments.entity.clientNumber ) != 0 ) {
				arguments.line.notes.append( "Already a client, with number #arguments.entity.clientNumber#. The number #number# is not kept." );

				// Matters in the file may still use it.
				if ( !structKeyExists( arguments.state.clientNumbers, number ) && !structKeyExists( arguments.state.existing.clientNumbers, number ) ) {
					arguments.state.clientNumbers[ number ] = arguments.entity.key;
				}
			}
			return;
		}

		if ( arguments.entity.isArchived ) {
			problem( arguments.line, "#arguments.entity.name# is archived. Make that contact active first, or say this is a different person." );
			return;
		}

		if ( len( number ) ) {
			// Whoever holds the number may be this very person: the choice says so first.
			if ( waitsOn( arguments.line, holderOf( arguments.state, number ) ) ) {
				arguments.line.notes.append( "Client number #number# is already held by one of the likely matches." );
			} else if ( structKeyExists( arguments.state.existing.clientNumbers, number ) ) {
				problem( arguments.line, "Client number: #number# already belongs to #arguments.state.existing.contacts[ arguments.state.existing.clientNumbers[ number ] ].name#." );
			} else if ( structKeyExists( arguments.state.clientNumbers, number ) ) {
				problem( arguments.line, "Client number: #number# is also on row #arguments.state.entities[ arguments.state.clientNumbers[ number ] ].row#." );
			}
		}

		checkDay( arguments.state, arguments.line, arguments.values.clientSince, "Client since" );
		checkDay( arguments.state, arguments.line, arguments.values.clientUntil, "Client until" );

		if ( status == "former" ) {
			if ( len( arguments.values.clientSince ) && len( arguments.values.clientUntil ) && compare( arguments.values.clientUntil, arguments.values.clientSince ) < 0 ) {
				problem( arguments.line, "Client until: it is before Client since." );
			}
			if ( !len( arguments.values.clientUntil ) ) {
				arguments.line.notes.append( "No ""Client until"" date, so today is recorded." );
			}
			if ( !len( arguments.values.clientSince ) ) {
				arguments.line.notes.append( "No ""Client since"" date, so the day they stopped being one is recorded." );
			}
		} else {
			if ( len( arguments.values.clientUntil ) ) {
				problem( arguments.line, "Client until: only a former client has one. Put Former under Client?, or clear the date." );
			}
			if ( !len( arguments.values.clientSince ) ) {
				arguments.line.notes.append( "No ""Client since"" date, so today is recorded." );
			}
		}

		arguments.entity[ "clientStatus" ] = status;
		arguments.entity[ "clientNumber" ] = number;
		arguments.entity[ "isNewClient" ]  = true;

		if ( len( number ) && !structKeyExists( arguments.state.clientNumbers, number ) ) {
			arguments.state.clientNumbers[ number ] = arguments.entity.key;
		}

		arguments.line.work[ "client" ] = {
			"status"       : status,
			"clientNumber" : number,
			"openedOn"     : arguments.values.clientSince,
			"closedOn"     : arguments.values.clientUntil
		};
	}

	/** The record with this client number, here or on an earlier row; "" when it is free. */
	private string function holderOf( required struct state, required string number ){
		if ( structKeyExists( arguments.state.existing.clientNumbers, arguments.number ) ) {
			return "contact:" & arguments.state.existing.clientNumbers[ arguments.number ];
		}

		return structKeyExists( arguments.state.clientNumbers, arguments.number ) ? arguments.state.clientNumbers[ arguments.number ] : "";
	}

	/** Whether the row is still undecided between this record and a new one. */
	private boolean function waitsOn( required struct line, required string key ){
		return arguments.line.outcome == "decide" && arguments.line.matches.some( ( m ) => m.key == key );
	}

	/**
	 * Everyone this row may be: contacts of the firm and earlier rows, each
	 * once with every reason. Only someone of the same kind can be the same.
	 */
	private array function matchesFor( required struct state, required string kind, required struct values ){
		var reasons = {};
		var order   = [];
		var looks   = [];

		for ( var name in namesIn( arguments.kind, arguments.values ) ) {
			looks.append( { where : "name", text : plainName( name ), why : "same name" } );
		}

		looks.append( { where : "email", text : lCase( arguments.values.email ), why : "same email" } );
		looks.append( { where : "phone", text : digitsOf( arguments.values.mobile ), why : "same phone" } );
		looks.append( { where : "phone", text : digitsOf( arguments.values.phone ), why : "same phone" } );
		looks.append( { where : "abn", text : reReplace( arguments.values.abn, "\s", "", "all" ), why : "same ABN" } );

		for ( var look in looks ) {
			for ( var key in found( arguments.state, look.where, look.text ) ) {
				if ( structKeyExists( arguments.state.entities, key ) && arguments.state.entities[ key ].skipped ) {
					continue;
				}

				if ( !structKeyExists( reasons, key ) ) {
					reasons[ key ] = {};
					order.append( key );
				}

				reasons[ key ][ look.why ] = true;
			}
		}

		var matches = [];

		for ( var key in order ) {
			var other = entityFor( arguments.state, key );

			matches.append( {
				"key"     : key,
				"label"   : other.name & ( other.row > 0 ? " (row #other.row#)" : ( len( other.clientNumber ) ? " (client #other.clientNumber#)" : " (contact)" ) ),
				"reasons" : structKeyArray( reasons[ key ] ).sort( "textnocase" ),
				"canUse"  : other.kind == arguments.kind
			} );
		}

		return matches;
	}

	/* -------------------------------------------------------------- matters */

	private struct function planMatter( required struct state, required struct source, required struct decision ){
		var values = arguments.source.values;
		var line   = {
			"row"      : arguments.source.row,
			"name"     : len( values.title ) ? values.title : "(no title)",
			"number"   : values.matterNumber,
			"outcome"  : "",
			"choice"   : arguments.decision.choice,
			"match"    : "",
			"matches"  : [],
			"problems" : [],
			"notes"    : [],
			"work"     : {}
		};

		if ( arguments.decision.choice == "skip" ) {
			line.outcome = "skip";
			return line;
		}

		line.problems = plainProblems( arguments.source.problems, [] );

		// Said once: a cell that could not be read was already explained.
		var unread = {};

		for ( var entry in arguments.source.problems ) {
			unread[ entry.field ] = true;
		}

		if ( !len( values.title ) && !structKeyExists( unread, "title" ) ) {
			problem( line, "Title: this is required." );
		} else if ( len( values.title ) > 255 ) {
			problem( line, "Title: must be 255 characters or fewer." );
		}

		if ( len( values.description ) > 20000 ) {
			problem( line, "Description: must be 20,000 characters or fewer." );
		}

		if ( !len( values.openedOn ) && !structKeyExists( unread, "openedOn" ) ) {
			problem( line, "Opened on: this is required." );
		}

		checkDay( arguments.state, line, values.openedOn, "Opened on" );
		planMatterNumber( arguments.state, line, values.matterNumber );

		var clients   = [];
		var otherSide = [];

		for ( var given in listToArray( values.clients, ";" ) ) {
			if ( len( trim( given ) ) ) {
				var key = clientNamed( arguments.state, line, trim( given ) );

				if ( len( key ) && !clients.find( key ) ) {
					clients.append( key );
				}
			}
		}

		if ( !len( reReplace( values.clients, "[;\s]", "", "all" ) ) && !structKeyExists( unread, "clients" ) ) {
			problem( line, "Client: this is required." );
		}

		for ( var given in listToArray( values.otherSide, ";" ) ) {
			if ( len( trim( given ) ) ) {
				var key = someoneNamed( arguments.state, line, trim( given ), "Other side" );

				if ( len( key ) && clients.find( key ) ) {
					problem( line, "Other side: ""#trim( given )#"" is also the client." );
				} else if ( len( key ) && !otherSide.find( key ) ) {
					otherSide.append( key );
				}
			}
		}

		var status = lCase( reReplace( values.status, "[\s_]+", " ", "all" ) );

		if ( status == "closed" ) {
			problem( line, "Status: closed matters are not imported. Leave this row out." );
		} else if ( ![ "", "open", "on hold" ].find( status ) ) {
			problem( line, "Status: use Open or On hold." );
		}

		var restricted = lCase( values.restricted );

		if ( len( restricted ) && !variables.YES_WORDS.find( restricted ) && !variables.NO_WORDS.find( restricted ) ) {
			problem( line, "Restricted?: use Yes or No." );
		}

		var typeId  = oneOf( arguments.state.existing.matterTypes, values.matterType, line, "Matter type", "Add it under Setup, Matter types, or clear the cell." );
		var staffId = oneOf( arguments.state.existing.staff, values.responsible, line, "Responsible lawyer", "Add them under Firm, Staff, or clear the cell." );

		// Two matters with the same title for the same client and no number to
		// tell them apart: most likely the same file imported twice.
		if ( clients.len() && len( values.title ) ) {
			var titleKey = clients[ 1 ] & "|" & plainName( values.title );

			if ( structKeyExists( arguments.state.matterTitles, titleKey ) ) {
				line.matches.append( sameMatter( "row:#arguments.state.matterTitles[ titleKey ]#", "Row #arguments.state.matterTitles[ titleKey ]#" ) );
			} else {
				arguments.state.matterTitles[ titleKey ] = line.row;
			}

			if ( structKeyExists( arguments.state.existing.matterTitles, titleKey ) ) {
				line.matches.append( sameMatter( "matter", "Matter #arguments.state.existing.matterTitles[ titleKey ]#" ) );
			}
		}

		line.work = {
			"matterNumber"       : values.matterNumber,
			"title"              : values.title,
			"description"        : values.description,
			"matterTypeId"       : typeId,
			"responsibleStaffId" : staffId,
			"openedOn"           : values.openedOn,
			"status"             : status == "on hold" ? "on_hold" : "open",
			"restricted"         : variables.YES_WORDS.find( restricted ) > 0,
			"clientKeys"         : clients,
			"otherSideKeys"      : otherSide
		};

		if ( line.problems.len() ) {
			line.outcome = "problem";
		} else {
			line.outcome = line.matches.isEmpty() || line.choice == "different" ? "create" : "decide";
		}

		return line;
	}

	private struct function sameMatter( required string key, required string label ){
		return { "key" : arguments.key, "label" : arguments.label, "reasons" : [ "same title and client" ], "canUse" : false };
	}

	private function planMatterNumber( required struct state, required struct line, required string number ){
		if ( !len( arguments.number ) ) {
			return;
		}

		if ( len( arguments.number ) > 30 || !reFind( "^[A-Za-z0-9/\-\.]+$", arguments.number ) ) {
			problem( arguments.line, "Matter number: use up to 30 letters, digits, / - or . only." );
		} else if ( structKeyExists( arguments.state.existing.matterNumbers, arguments.number ) ) {
			problem( arguments.line, "Matter number: #arguments.number# is already used here." );
		} else if ( structKeyExists( arguments.state.matterNumbers, arguments.number ) ) {
			problem( arguments.line, "Matter number: #arguments.number# is also on row #arguments.state.matterNumbers[ arguments.number ]#." );
		} else {
			arguments.state.matterNumbers[ arguments.number ] = arguments.line.row;
		}
	}

	/** The record of a current client, from its number or its name; "" with a problem noted otherwise. */
	private string function clientNamed( required struct state, required struct line, required string given ){
		var key = "";

		if ( structKeyExists( arguments.state.clientNumbers, arguments.given ) ) {
			key = arguments.state.clientNumbers[ arguments.given ];
		} else if ( structKeyExists( arguments.state.existing.clientNumbers, arguments.given ) ) {
			key = "contact:" & arguments.state.existing.clientNumbers[ arguments.given ];
		} else {
			key = someoneNamed( arguments.state, arguments.line, arguments.given, "Client" );
		}

		if ( !len( key ) ) {
			return "";
		}

		var entity = entityFor( arguments.state, key );

		if ( entity.clientStatus == "former" ) {
			problem( arguments.line, "Client: ""#entity.name#"" is a former client. An open matter needs a current one." );
			return "";
		}

		if ( !len( entity.clientStatus ) ) {
			problem( arguments.line, "Client: ""#entity.name#"" is not marked as a client on the first sheet." );
			return "";
		}

		return key;
	}

	/** The one person or organisation with this name; "" with a problem noted otherwise. */
	private string function someoneNamed( required struct state, required struct line, required string given, required string label ){
		var keys    = found( arguments.state, "name", plainName( arguments.given ) );
		var kept    = [];
		var skipped = 0;

		for ( var key in keys ) {
			var entity = entityFor( arguments.state, key );

			if ( entity.skipped ) {
				skipped = entity.row;
			} else {
				kept.append( key );
			}
		}

		if ( kept.len() == 1 ) {
			return kept[ 1 ];
		}

		// Two only until someone says whether the row is the record that is here.
		for ( var key in kept ) {
			if ( arguments.state.entities[ key ].undecided ) {
				return key;
			}
		}

		if ( kept.len() > 1 ) {
			problem(
				arguments.line,
				"#arguments.label#: more than one record is called ""#arguments.given#"". "
					& ( arguments.label == "Client" ? "Use the client number." : "Leave it out here, and add them on the matter afterwards." )
			);
		} else if ( skipped > 0 ) {
			problem( arguments.line, "#arguments.label#: ""#arguments.given#"" is on row #skipped# of the first sheet, which is being left out." );
		} else {
			problem( arguments.line, "#arguments.label#: nobody called ""#arguments.given#"" is on the first sheet or already here." );
		}

		return "";
	}

	/** The id of the choice with this name, or 0 when the cell is empty. */
	private numeric function oneOf( required array choices, required string given, required struct line, required string label, required string remedy ){
		if ( !len( arguments.given ) ) {
			return 0;
		}

		var wanted  = plainName( arguments.given );
		var matched = {};

		for ( var choice in arguments.choices ) {
			for ( var name in choice.names ) {
				if ( plainName( name ) == wanted ) {
					matched[ toString( choice.id ) ] = true;
				}
			}
		}

		if ( structCount( matched ) == 1 ) {
			return val( structKeyList( matched ) );
		}

		problem(
			arguments.line,
			structCount( matched ) > 1
				? "#arguments.label#: ""#arguments.given#"" could be more than one. Pick it from the list in the template."
				: "#arguments.label#: there is no ""#arguments.given#"" here. #arguments.remedy#"
		);

		return 0;
	}

	/* ------------------------------------------------------------- who is who */

	/** Keys filed under this text, from the file and from the firm's own records. */
	private array function found( required struct state, required string where, required string text ){
		var keys = [];

		if ( !len( arguments.text ) || ( arguments.where == "phone" && len( arguments.text ) < 6 ) ) {
			return keys;
		}

		if ( structKeyExists( arguments.state.existing.index[ arguments.where ], arguments.text ) ) {
			for ( var id in arguments.state.existing.index[ arguments.where ][ arguments.text ] ) {
				// Makes the record known, for a row that turns out to be the same.
				keys.append( entityFor( arguments.state, "contact:#id#" ).key );
			}
		}

		if ( structKeyExists( arguments.state.index[ arguments.where ], arguments.text ) ) {
			for ( var key in arguments.state.index[ arguments.where ][ arguments.text ] ) {
				if ( !keys.find( key ) ) {
					keys.append( key );
				}
			}
		}

		return keys;
	}

	private struct function entityFor( required struct state, required string key ){
		if ( !structKeyExists( arguments.state.entities, arguments.key ) ) {
			var contact = arguments.state.existing.contacts[ listLast( arguments.key, ":" ) ];

			arguments.state.entities[ arguments.key ] = {
				"key"          : arguments.key,
				"row"          : 0,
				"name"         : contact.name,
				"kind"         : contact.kind,
				"isArchived"   : contact.status == "archived",
				"clientNumber" : contact.clientNumber,
				"clientStatus" : contact.clientStatus,
				"isNewClient"  : false,
				"skipped"      : false,
				"undecided"    : false
			};
		}

		return arguments.state.entities[ arguments.key ];
	}

	private function remember( required struct state, required string key, required struct entity, required array names ){
		arguments.state.entities[ arguments.key ] = arguments.entity;
		indexNames( arguments.state, arguments.key, arguments.names );
	}

	private function indexNames( required struct state, required string key, required array names ){
		for ( var name in arguments.names ) {
			indexOne( arguments.state, "name", plainName( name ), arguments.key );
		}
	}

	private function indexOne( required struct state, required string where, required string text, required string key ){
		if ( !len( arguments.text ) ) {
			return;
		}

		var group = arguments.state.index[ arguments.where ];
		var keys  = structKeyExists( group, arguments.text ) ? group[ arguments.text ] : [];

		if ( !keys.find( arguments.key ) ) {
			keys.append( arguments.key );
		}

		group[ arguments.text ] = keys;
	}

	/* ------------------------------------------------------------ the values */

	private string function kindOf( required string given ){
		var word = lCase( arguments.given );

		if ( [ "person", "individual" ].find( word ) ) {
			return "individual";
		}

		return [ "organisation", "organization", "company" ].find( word ) ? "organisation" : "";
	}

	/** Every name the row gives them, each of which a match or a matter may use. */
	private array function namesIn( required string kind, required struct values ){
		var names = [];

		if ( arguments.kind == "organisation" ) {
			names = [ arguments.values.legalName, arguments.values.tradingName ];
		} else {
			names = [ trim( arguments.values.givenNames & " " & arguments.values.familyName ) ];

			if ( len( arguments.values.preferredName ) ) {
				names.append( trim( arguments.values.preferredName & " " & arguments.values.familyName ) );
			}
		}

		for ( var alias in listToArray( arguments.values.aliases, ";" ) ) {
			names.append( trim( alias ) );
		}

		return names.filter( ( name ) => len( name ) > 0 );
	}

	private string function nameOf( required string kind, required struct values ){
		var names = namesIn( arguments.kind, arguments.values );

		if ( names.len() ) {
			return names[ 1 ];
		}

		return len( arguments.values.legalName ) ? arguments.values.legalName : "(no name)";
	}

	/** The row as ContactService.create() takes it. */
	private struct function contactInput( required string kind, required struct values ){
		var v     = arguments.values;
		var input = { "kind" : arguments.kind, "notes" : v.notes, "emails" : [], "phones" : [], "addresses" : [], "aliases" : [] };

		if ( arguments.kind == "organisation" ) {
			input[ "organisation" ] = { "legalName" : v.legalName, "tradingName" : v.tradingName, "abn" : v.abn, "acn" : v.acn };

			if ( len( v.organisationType ) ) {
				input.organisation[ "organisationType" ] = v.organisationType;
			}
		} else {
			input[ "individual" ] = {
				"title"         : v.title,
				"givenNames"    : v.givenNames,
				"middleNames"   : v.middleNames,
				"familyName"    : v.familyName,
				"preferredName" : v.preferredName,
				"dateOfBirth"   : v.dateOfBirth,
				"dateOfDeath"   : v.dateOfDeath,
				"occupation"    : v.occupation
			};
		}

		if ( len( v.email ) ) {
			input.emails.append( { "email" : v.email } );
		}

		if ( len( v.mobile ) ) {
			input.phones.append( { "kind" : "mobile", "number" : v.mobile } );
		}

		if ( len( v.phone ) ) {
			input.phones.append( { "kind" : "other", "number" : v.phone } );
		}

		if ( len( v.line1 & v.line2 & v.suburb & v.state & v.postcode ) ) {
			input.addresses.append( {
				"line1"    : v.line1,
				"line2"    : v.line2,
				"suburb"   : v.suburb,
				"state"    : v.state,
				"postcode" : v.postcode,
				"country"  : v.country
			} );
		}

		for ( var alias in listToArray( v.aliases, ";" ) ) {
			if ( len( trim( alias ) ) ) {
				input.aliases.append( trim( alias ) );
			}
		}

		return input;
	}

	/** Without case or repeated spaces, so "SMITH,  Jane" typed twice is one name. */
	string function plainName( required string name ){
		return lCase( trim( reReplace( arguments.name, "\s+", " ", "all" ) ) );
	}

	/** A phone number's digits, with +61 as 0, so both ways of writing it match. */
	string function digitsOf( required string number ){
		var digits = reReplace( arguments.number, "[^0-9]", "", "all" );

		return left( digits, 2 ) == "61" && len( digits ) == 11 ? "0" & mid( digits, 3, 9 ) : digits;
	}

	private function checkDay( required struct state, required struct line, required string day, required string label ){
		if ( len( arguments.day ) && compare( arguments.day, arguments.state.today ) > 0 ) {
			problem( arguments.line, "#arguments.label#: that date is in the future." );
		}
	}

	/* ---------------------------------------------------------------- shared */

	private function problem( required struct line, required string message ){
		arguments.line.problems.append( arguments.message );
	}

	/**
	 * The messages of both lists. A field whose cell could not be read is
	 * empty by now, so what the service says about it is left out.
	 */
	private array function plainProblems( required array fromCells, required array fromService ){
		var messages = [];
		var fields   = {};

		for ( var entry in arguments.fromCells ) {
			messages.append( entry.message );
			fields[ entry.field ] = true;
		}

		for ( var entry in arguments.fromService ) {
			if ( entry.field == "kind" ) {
				messages.append( "Type: use Person or Organisation." );
			} else if ( entry.field == "addresses" && find( "line1 is required", entry.message ) ) {
				messages.append( "Address: add the street or PO box, or empty the other address columns." );
			} else if ( !structKeyExists( fields, entry.field ) ) {
				messages.append( structKeyExists( variables.FIELD_LABELS, entry.field ) ? "#variables.FIELD_LABELS[ entry.field ]#: #entry.message#" : entry.message );
			}
		}

		return messages;
	}

	variables.FIELD_LABELS = {
		"title"            : "Title",
		"givenNames"       : "Given name",
		"middleNames"      : "Middle names",
		"familyName"       : "Family name",
		"preferredName"    : "Preferred name",
		"dateOfBirth"      : "Date of birth",
		"dateOfDeath"      : "Date of death",
		"occupation"       : "Occupation",
		"legalName"        : "Organisation name",
		"tradingName"      : "Trading name",
		"organisationType" : "Organisation type",
		"abn"              : "ABN",
		"acn"              : "ACN",
		"notes"            : "Notes",
		"aliases"          : "Other names"
	};

	private struct function decisionFor( required struct decisions, required string sheet, required numeric row ){
		var blank = { "choice" : "", "match" : "" };

		if ( !structKeyExists( arguments.decisions, arguments.sheet ) || !structKeyExists( arguments.decisions[ arguments.sheet ], toString( arguments.row ) ) ) {
			return blank;
		}

		return arguments.decisions[ arguments.sheet ][ toString( arguments.row ) ];
	}

	private struct function countUp( required array people, required array matters ){
		var counts = { "contacts" : 0, "clients" : 0, "formerClients" : 0, "matters" : 0, "existing" : 0, "skipped" : 0, "problems" : 0, "undecided" : 0 };

		for ( var line in arguments.people ) {
			if ( line.outcome == "create" ) {
				counts.contacts++;
			} else if ( line.outcome == "use" ) {
				counts.existing++;
			}

			if ( [ "create", "use" ].find( line.outcome ) && structKeyExists( line.work, "client" ) ) {
				counts.clients++;

				if ( line.work.client.status == "former" ) {
					counts.formerClients++;
				}
			}
		}

		for ( var line in arguments.matters ) {
			if ( line.outcome == "create" ) {
				counts.matters++;
			}
		}

		for ( var group in [ arguments.people, arguments.matters ] ) {
			for ( var line in group ) {
				if ( line.outcome == "skip" ) {
					counts.skipped++;
				} else if ( line.outcome == "problem" ) {
					counts.problems++;
				} else if ( line.outcome == "decide" ) {
					counts.undecided++;
				}
			}
		}

		for ( var name in counts ) {
			counts[ name ] = javacast( "int", counts[ name ] );
		}

		return counts;
	}

}
