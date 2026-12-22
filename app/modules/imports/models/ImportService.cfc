/**
 * An import from upload to undo.
 *
 *     upload ──> preview ──(decide, again and again)──> running ──> imported ──> undone
 *                   │                                      │
 *                   └── discard (the row is deleted)       └── failed: back to preview, nothing saved
 *
 * **All or nothing.** One transaction saves every record, so a failure
 * part-way leaves the firm as it was.
 *
 * **In the background.** A few thousand rows take longer than a proxy waits
 * for an answer, so the save runs in a thread and the screen asks how it went.
 *
 * **Undo is for a wrong file, not for tidying.** It deletes what the import
 * made, clients and matters included, which nothing else in LegalCMS does. So
 * it is refused once any of it has been changed or used: from then on those
 * records are the firm's, and a wrong one is corrected by hand.
 *
 * A preview holds the firm's whole client list, restricted matters included,
 * so only the person who uploaded it can open it. It is emptied once imported.
 */
component singleton {

	property name="imports"        inject="DataImportRepository@imports";
	property name="lookups"        inject="ImportLookupRepository@imports";
	property name="planner"        inject="ImportPlanner@imports";
	property name="template"       inject="ImportTemplate@imports";
	property name="uploadPolicy"   inject="UploadPolicy@documents";
	property name="contactService" inject="ContactService@clients";
	property name="clientService"  inject="ClientService@clients";
	property name="matterService"  inject="MatterService@matters";
	property name="matters"        inject="MatterRepository@matters";
	property name="customFields"   inject="CustomFieldRepository@matters";
	property name="setupService"   inject="SetupService@setup";
	property name="changeLog"      inject="ChangeLogService@core";
	property name="log"            inject="logbox:logger:{this}";

	// Longer than the thread is given, so a run older than this has died.
	variables.THREAD_SECONDS = 3000;
	variables.STALE_MINUTES  = 60;

	/* ------------------------------------------------------------- the file */

	/** The blank spreadsheet, listing this firm's matter types and staff. */
	binary function blankTemplate( required numeric firmId ){
		return variables.template.blank(
			variables.lookups.matterTypes( arguments.firmId ).map( ( type ) => type.names[ 1 ] ),
			variables.lookups.staff( arguments.firmId ).map( ( person ) => person.names[ 1 ] )
		);
	}

	/**
	 * Read a filled template and preview it. Replaces this person's earlier
	 * preview, and keeps what they decided about rows that have not changed.
	 *
	 * @user   `{ id, name }`
	 * @staged { path, clientFile }
	 * @throws DataImports.InvalidFile, Documents.InvalidFile
	 */
	struct function upload( required numeric firmId, required struct user, required struct staged, numeric tokenId = 0 ){
		if ( variables.uploadPolicy.check( arguments.staged.path, arguments.staged.clientFile ) != "xlsx" ) {
			throw( type = "DataImports.InvalidFile", message = "Upload the template as an Excel workbook (.xlsx).", extendedInfo = "file" );
		}

		variables.imports.releaseStale( arguments.firmId, staleBefore() );

		var read      = variables.template.readFile( arguments.staged.path );
		var earlier   = variables.imports.previewsOf( arguments.firmId, arguments.user.id );
		var decisions = earlier.isEmpty() ? {} : carriedOver( contentOf( arguments.firmId, earlier[ 1 ].id ), read );
		var importId  = 0;

		transaction {
			for ( var old in earlier ) {
				variables.imports.deletePreview( arguments.firmId, old.id );
				record( arguments.firmId, arguments.user, arguments.tokenId, "delete", "data_import", old.id, { "id" : old.id, "status" : "preview" }, {} );
			}

			importId = variables.imports.insert( arguments.firmId, arguments.user, arguments.staged.clientFile, serializeJSON( read ), serializeJSON( decisions ) );
		}

		return get( arguments.firmId, arguments.user, importId );
	}

	/* ---------------------------------------------------------------- reads */

	array function list( required numeric firmId, required struct user ){
		var found = [];

		for ( var row in variables.imports.listFor( arguments.firmId, arguments.user.id ) ) {
			found.append( present( row ) );
		}

		return found;
	}

	/** One import, with its rows while it is being decided on; {} when there is none this person may see. */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var row = findFor( arguments.firmId, arguments.user, arguments.id );

		if ( row.isEmpty() ) {
			return {};
		}

		var shown = present( row );

		if ( shown.status == "preview" ) {
			var content = contentOf( arguments.firmId, shown.id );
			var planned = planOf( arguments.firmId, arguments.user, content );

			shown[ "counts" ]  = planned.counts;
			shown[ "ready" ]   = planned.ready;
			shown[ "people" ]  = planned.people.map( ( line ) => withoutWork( line ) );
			shown[ "matters" ] = planned.matters.map( ( line ) => withoutWork( line ) );
			shown[ "notes" ]   = notesAbout( arguments.firmId, content, planned );
		}

		return shown;
	}

	/* ------------------------------------------------------------- deciding */

	/**
	 * Save what the person chose for some rows, and preview again.
	 *
	 * @input people and matters: { "14" : { choice : "skip"|"same"|"different"|"", match } }.
	 *        Rows not named keep what they had; "" takes a choice back.
	 * @throws DataImports.NotFound, DataImports.InvalidDecision, DataImports.InUse
	 */
	struct function decide( required numeric firmId, required struct user, required numeric id, required struct input, numeric tokenId = 0 ){
		variables.imports.releaseStale( arguments.firmId, staleBefore() );
		requireMine( arguments.firmId, arguments.user, arguments.id );

		transaction {
			requirePreview( variables.imports.lock( arguments.firmId, arguments.id ) );

			var content = contentOf( arguments.firmId, arguments.id );
			var before  = duplicate( content.decisions );

			for ( var sheet in [ "people", "matters" ] ) {
				if ( !structKeyExists( arguments.input, sheet ) ) {
					continue;
				}

				if ( !isStruct( arguments.input[ sheet ] ) ) {
					throw( type = "DataImports.InvalidDecision", message = "Decisions must be sent as { row : { choice, match } }.", extendedInfo = sheet );
				}

				var kept  = structKeyExists( content.decisions, sheet ) ? content.decisions[ sheet ] : {};
				var known = {};

				for ( var row in content.rows[ sheet ] ) {
					known[ toString( row.row ) ] = true;
				}

				for ( var rowNo in arguments.input[ sheet ] ) {
					var decision = cleanDecision( arguments.input[ sheet ][ rowNo ], sheet );

					if ( !structKeyExists( known, rowNo ) ) {
						throw( type = "DataImports.InvalidDecision", message = "There is no row #left( rowNo, 10 )# in the file.", extendedInfo = sheet );
					}

					if ( len( decision.choice ) ) {
						kept[ rowNo ] = decision;
					} else {
						structDelete( kept, rowNo );
					}
				}

				content.decisions[ sheet ] = kept;
			}

			variables.imports.change(
				arguments.firmId,
				arguments.id,
				{ "decisions_json" : { value : serializeJSON( content.decisions ), cfsqltype : "cf_sql_longvarchar" } }
			);
			record( arguments.firmId, arguments.user, arguments.tokenId, "update", "data_import", arguments.id, { "decisions" : before }, { "decisions" : content.decisions } );
		}

		return get( arguments.firmId, arguments.user, arguments.id );
	}

	/** Throw a preview away. @throws DataImports.NotFound, DataImports.InUse */
	function discard( required numeric firmId, required struct user, required numeric id ){
		variables.imports.releaseStale( arguments.firmId, staleBefore() );
		requireMine( arguments.firmId, arguments.user, arguments.id );

		transaction {
			requirePreview( variables.imports.lock( arguments.firmId, arguments.id ) );
			variables.imports.deletePreview( arguments.firmId, arguments.id );
		}

		return this;
	}

	/* ------------------------------------------------------------ importing */

	/**
	 * Start saving. Returns at once; `get` says when it is done.
	 *
	 * @confirmed The person says the firm already acts on every matter in the
	 *            file. Needed when there are matters: none gets a conflict check.
	 * @throws DataImports.NotFound, DataImports.InvalidImport, DataImports.InUse
	 */
	struct function start( required numeric firmId, required struct user, required numeric id, required boolean confirmed, numeric tokenId = 0 ){
		variables.imports.releaseStale( arguments.firmId, staleBefore() );
		requireMine( arguments.firmId, arguments.user, arguments.id );

		var planned = planOf( arguments.firmId, arguments.user, contentOf( arguments.firmId, arguments.id ) );

		if ( !planned.ready ) {
			throw( type = "DataImports.InvalidImport", message = notReadyReason( planned.counts ) );
		}

		if ( planned.counts.matters > 0 && !arguments.confirmed ) {
			throw( type = "DataImports.InvalidImport", message = "Confirm that the firm already acts on these matters.", extendedInfo = "confirmActing" );
		}

		var runKey = createUUID();

		// Before the lock as well: a run in progress keeps the firm's row until it ends.
		refuseIfRunning( arguments.firmId );

		transaction {
			variables.imports.lockFirm( arguments.firmId );
			requirePreview( variables.imports.lock( arguments.firmId, arguments.id ) );

			refuseIfRunning( arguments.firmId );

			variables.imports.change(
				arguments.firmId,
				arguments.id,
				{
					"status"           : "running",
					"run_key"          : runKey,
					"error"            : { value : "", cfsqltype : "cf_sql_varchar", null : true },
					"confirmed_acting" : { value : arguments.confirmed ? 1 : 0, cfsqltype : "cf_sql_tinyint" }
				}
			);
			record( arguments.firmId, arguments.user, arguments.tokenId, "update", "data_import", arguments.id, { "status" : "preview" }, { "status" : "running", "confirmedActing" : arguments.confirmed } );
		}

		cfthread(
			name     = "data-import-#arguments.id#-#runKey#",
			action   = "run",
			firmId   = arguments.firmId,
			importId = arguments.id,
			userId   = arguments.user.id,
			userName = arguments.user.name,
			tokenId  = arguments.tokenId,
			runKey   = runKey
		) {
			cfsetting( requestTimeout = variables.THREAD_SECONDS );
			run( attributes.firmId, { "id" : attributes.userId, "name" : attributes.userName }, attributes.importId, attributes.runKey, attributes.tokenId );
		}

		return get( arguments.firmId, arguments.user, arguments.id );
	}

	/** Save everything, or nothing. Called only from start()'s thread; public so the thread can reach it. */
	function run( required numeric firmId, required struct user, required numeric importId, required string runKey, required numeric tokenId ){
		try {
			// Taken before the long transaction, which would otherwise make everyone
			// else in the firm wait for a number until it ends.
			var spare = spareNumbers( arguments.firmId, arguments.user, arguments.importId, arguments.runKey );

			transaction {
				var held = variables.imports.lock( arguments.firmId, arguments.importId );

				// Another run took over after this one was given up for dead.
				if ( held.isEmpty() || held.status != "running" || held.run_key != arguments.runKey ) {
					return;
				}

				// Planned again: someone may have added a contact since the preview.
				var planned = planOf( arguments.firmId, arguments.user, contentOf( arguments.firmId, arguments.importId ) );

				if ( !planned.ready ) {
					throw( type = "DataImports.InvalidImport", message = "The firm's records changed since the preview. #notReadyReason( planned.counts )#" );
				}

				if ( planned.counts.matters > 0 && !held.confirmed_acting ) {
					throw( type = "DataImports.InvalidImport", message = "Confirm that the firm already acts on these matters." );
				}

				save( arguments.firmId, arguments.user, arguments.importId, planned, spare, arguments.tokenId );

				var baseline = variables.lookups.referencesTo( arguments.firmId, arguments.importId );

				variables.imports.change(
					arguments.firmId,
					arguments.importId,
					{
						"status"         : "imported",
						"counts_json"    : { value : serializeJSON( planned.counts ), cfsqltype : "cf_sql_longvarchar" },
						"baseline_json"  : { value : serializeJSON( baseline ), cfsqltype : "cf_sql_longvarchar" },
						"rows_json"      : { value : "", cfsqltype : "cf_sql_longvarchar", null : true },
						"decisions_json" : { value : "", cfsqltype : "cf_sql_longvarchar", null : true },
						"imported_at"    : { value : now(), cfsqltype : "cf_sql_timestamp" }
					}
				);

				record( arguments.firmId, arguments.user, arguments.tokenId, "update", "data_import", arguments.importId, { "status" : "running" }, { "status" : "imported", "counts" : planned.counts, "confirmedActing" : held.confirmed_acting ? true : false } );
			}
		} catch ( any e ) {
			log.error( "Import [#arguments.importId#] of firm [#arguments.firmId#] failed: #e.message# #e.detail#", e );

			// What our own services refuse is worth reading; anything else may name a table.
			var isOurs = reFindNoCase( "^(DataImports|Contacts|Clients|Matters|Records)\.", e.type ) > 0;

			var reason = "Nothing was saved. " & ( isOurs ? e.message : "The import stopped on an unexpected error. Try again, or ask for help." );

			variables.imports.stopRun( arguments.firmId, arguments.importId, arguments.runKey, reason );
			record( arguments.firmId, arguments.user, arguments.tokenId, "update", "data_import", arguments.importId, { "status" : "running" }, { "status" : "preview", "error" : reason } );
		}
	}

	/* ----------------------------------------------------------------- undo */

	/**
	 * Delete everything an import made, if nobody has touched any of it since.
	 *
	 * @throws DataImports.NotFound, DataImports.InUse
	 */
	struct function undo( required numeric firmId, required struct user, required numeric id, numeric tokenId = 0 ){
		if ( findFor( arguments.firmId, arguments.user, arguments.id ).isEmpty() ) {
			throw( type = "DataImports.NotFound", message = "No such import." );
		}

		transaction {
			var held = variables.imports.lock( arguments.firmId, arguments.id );

			if ( held.isEmpty() || held.status != "imported" ) {
				throw( type = "DataImports.InUse", message = "Only a finished import can be undone." );
			}

			var changed   = variables.lookups.lockAndCountChanged( arguments.firmId, arguments.id );
			var matterIds = variables.lookups.recordsOf( arguments.firmId, arguments.id, "matter" ).map( ( r ) => r.record_id );

			if ( variables.matters.visibleIds( arguments.firmId, arguments.user.id, matterIds ).len() < matterIds.len() ) {
				throw( type = "DataImports.InUse", message = "This import cannot be undone by you." );
			}

			var why = reasonsInUse( arguments.firmId, arguments.id, changed );

			if ( why.len() ) {
				throw( type = "DataImports.InUse", message = "This import can no longer be undone, because its records are in use: #why.toList( '; ' )#. Correct what is wrong by hand." );
			}

			for ( var type in [ "matter", "client", "contact" ] ) {
				for ( var made in variables.lookups.recordsOf( arguments.firmId, arguments.id, type ) ) {
					// What it held is in the entry its creation left in this log: it has not changed since.
					record( arguments.firmId, arguments.user, arguments.tokenId, "delete", type, made.record_id, { "id" : made.record_id, "importId" : arguments.id }, {} );
				}
			}

			variables.lookups.deleteRecords( arguments.firmId, arguments.id );
			variables.imports.change(
				arguments.firmId,
				arguments.id,
				{
					"status"            : "undone",
					"undone_at"         : { value : now(), cfsqltype : "cf_sql_timestamp" },
					"undone_by_user_id" : arguments.user.id,
					"undone_by_name"    : left( arguments.user.name, 150 )
				}
			);
			record( arguments.firmId, arguments.user, arguments.tokenId, "update", "data_import", arguments.id, { "status" : "imported" }, { "status" : "undone" } );
		}

		return get( arguments.firmId, arguments.user, arguments.id );
	}

	/** What stands in the way of an undo, in words; [] when nothing does. */
	private array function reasonsInUse( required numeric firmId, required numeric id, required struct changed ){
		var reasons = [];

		for ( var type in [ "contact", "client", "matter" ] ) {
			if ( arguments.changed[ type ] > 0 ) {
				reasons.append( "#arguments.changed[ type ]# #type##arguments.changed[ type ] == 1 ? ' has' : 's have'# been changed or deleted" );
			}
		}

		var row      = variables.imports.findForFirm( arguments.firmId, arguments.id );
		var baseline = deserializeJSON( row.baseline_json );
		var links    = variables.lookups.referencesTo( arguments.firmId, arguments.id );
		var used     = [];

		for ( var name in links ) {
			var before = structKeyExists( baseline, name ) ? baseline[ name ] : 0;

			if ( links[ name ] != before ) {
				var shown = replace( listFirst( name, "." ), "_", " ", "all" );

				if ( !used.find( shown ) ) {
					used.append( shown );
				}
			}
		}

		if ( used.len() ) {
			used.sort( "textnocase" );
			reasons.append( "something was added since (#used.toList( ', ' )#)" );
		}

		return reasons;
	}

	/* --------------------------------------------------------------- saving */

	private function save( required numeric firmId, required struct user, required numeric importId, required struct planned, required struct spare, required numeric tokenId ){
		var contactIds = {};
		var clientIds  = {};

		for ( var line in arguments.planned.people ) {
			if ( line.outcome == "create" ) {
				var contact = variables.contactService.create( arguments.firmId, line.work.contact );

				contactIds[ line.work.key ] = contact.id;
				note( arguments.firmId, arguments.user, arguments.importId, arguments.tokenId, "contact", contact, line.row );
			}
		}

		for ( var line in arguments.planned.people ) {
			if ( [ "create", "use" ].find( line.outcome ) && structKeyExists( line.work, "client" ) ) {
				var input = duplicate( line.work.client );

				input[ "contactId" ]    = idIn( contactIds, line.work.key );
				input[ "clientNumber" ] = numberFor( input.clientNumber, arguments.spare.client );

				var made = variables.clientService.bringOver( arguments.firmId, input );

				clientIds[ line.work.key ] = made.id;
				note( arguments.firmId, arguments.user, arguments.importId, arguments.tokenId, "client", made, line.row );
			}
		}

		for ( var line in arguments.planned.matters ) {
			if ( line.outcome != "create" ) {
				continue;
			}

			var input = duplicate( line.work );

			input[ "matterNumber" ] = numberFor( input.matterNumber, arguments.spare.matter );
			input[ "clientIds" ]    = [];
			input[ "otherSideIds" ] = [];

			for ( var key in line.work.clientKeys ) {
				if ( !structKeyExists( clientIds, key ) ) {
					// A client the firm already had.
					clientIds[ key ] = variables.clientService.idForContact( arguments.firmId, idIn( contactIds, key ) );
				}
				input.clientIds.append( clientIds[ key ] );
			}

			for ( var key in line.work.otherSideKeys ) {
				input.otherSideIds.append( idIn( contactIds, key ) );
			}

			note( arguments.firmId, arguments.user, arguments.importId, arguments.tokenId, "matter", variables.matterService.bringOver( arguments.firmId, arguments.user, input ), line.row );
		}
	}

	/** The row's own number, or the next one set aside. Left blank, the service takes one itself. */
	private string function numberFor( required string given, required any spare ){
		if ( len( arguments.given ) || arguments.spare.isEmpty() ) {
			return arguments.given;
		}

		// A Java queue, so taking from it here takes from the caller's too.
		return arguments.spare.poll();
	}

	/**
	 * Move the firm's counters past the numbers in the file, and set aside one
	 * for each record without its own. If the import then fails they are skipped.
	 *
	 * @return { client, matter }, each a queue
	 */
	private struct function spareNumbers( required numeric firmId, required struct user, required numeric importId, required string runKey ){
		var spare = {
			"client" : createObject( "java", "java.util.LinkedList" ).init(),
			"matter" : createObject( "java", "java.util.LinkedList" ).init()
		};
		var row   = variables.imports.findForFirm( arguments.firmId, arguments.importId );

		if ( row.isEmpty() || row.status != "running" || row.run_key != arguments.runKey ) {
			return spare;
		}

		var planned = planOf( arguments.firmId, arguments.user, contentOf( arguments.firmId, arguments.importId ) );

		if ( !planned.ready ) {
			return spare;
		}

		var numbers = givenNumbers( planned );
		var blanks  = {
			"client" : planned.counts.clients - numbers.client.len(),
			"matter" : planned.counts.matters - numbers.matter.len()
		};

		for ( var kind in blanks ) {
			for ( var number in variables.setupService.reserveNumbers( arguments.firmId, kind, numbers[ kind ], blanks[ kind ] ) ) {
				spare[ kind ].add( javacast( "string", number ) );
			}
		}

		return spare;
	}

	/** "row:14" is a contact this import made; "contact:9" one the firm had. */
	private numeric function idIn( required struct contactIds, required string key ){
		return structKeyExists( arguments.contactIds, arguments.key ) ? arguments.contactIds[ arguments.key ] : val( listLast( arguments.key, ":" ) );
	}

	private function note( required numeric firmId, required struct user, required numeric importId, required numeric tokenId, required string type, required struct made, required numeric sourceRow ){
		variables.imports.addRecord( arguments.firmId, arguments.importId, arguments.type, arguments.made.id, arguments.made.version, arguments.sourceRow );
		record( arguments.firmId, arguments.user, arguments.tokenId, "create", arguments.type, arguments.made.id, {}, arguments.made );
	}

	/** Strict, and inside the transaction: a record and its log entry are saved together. */
	private function record( required numeric firmId, required struct user, required numeric tokenId, required string action, required string type, required numeric id, required struct before, required struct after ){
		variables.changeLog.record(
			firmId       = arguments.firmId,
			action       = arguments.action,
			resourceType = arguments.type,
			resourceId   = arguments.id,
			userId       = arguments.user.id,
			tokenId      = arguments.tokenId,
			before       = arguments.before,
			after        = arguments.after,
			strict       = true
		);
	}

	/* ------------------------------------------------------------ internals */

	private struct function planOf( required numeric firmId, required struct user, required struct content ){
		// Fourteen hours on from UTC: the latest day it already is anywhere.
		return variables.planner.plan(
			arguments.content.rows,
			arguments.content.decisions,
			variables.lookups.load( arguments.firmId, arguments.user.id ),
			dateFormat( dateAdd( "h", 14, now() ), "yyyy-mm-dd" )
		);
	}

	private struct function contentOf( required numeric firmId, required numeric id ){
		var stored = variables.imports.contentOf( arguments.firmId, arguments.id );

		if ( !len( stored.rows ) ) {
			throw( type = "DataImports.InUse", message = "This import is finished." );
		}

		// A datasource without `clob` in .cfconfig.json hands back the first 64,000 characters and no warning.
		if ( !isJSON( stored.rows ) ) {
			throw( type = "DataImports.Unreadable", message = "The rows of import [#arguments.id#] did not come back whole. Is `clob` on for the datasource?" );
		}

		return { "rows" : deserializeJSON( stored.rows ), "decisions" : isJSON( stored.decisions ) ? deserializeJSON( stored.decisions ) : {} };
	}

	/** The row if this person may see it: their own, or anyone's once it is done. */
	private struct function findFor( required numeric firmId, required struct user, required numeric id ){
		var row = variables.imports.findForFirm( arguments.firmId, arguments.id );

		if ( row.isEmpty() ) {
			return {};
		}

		var isMine = val( row.created_by_user_id ?: 0 ) == arguments.user.id;

		return isMine || [ "imported", "undone" ].find( row.status ) ? row : {};
	}

	private function requireMine( required numeric firmId, required struct user, required numeric id ){
		var row = findFor( arguments.firmId, arguments.user, arguments.id );

		if ( row.isEmpty() || val( row.created_by_user_id ?: 0 ) != arguments.user.id ) {
			throw( type = "DataImports.NotFound", message = "No such import." );
		}

		requirePreview( row );
	}

	private function requirePreview( required struct row ){
		if ( arguments.row.isEmpty() ) {
			throw( type = "DataImports.NotFound", message = "No such import." );
		}

		if ( statusOf( arguments.row ) != "preview" ) {
			throw(
				type    = "DataImports.InUse",
				message = arguments.row.status == "running" ? "This import is being saved." : "This import is finished."
			);
		}
	}

	/** A run whose server died saved nothing, so it is a preview again. */
	private string function statusOf( required struct row ){
		return arguments.row.status == "running" && dateCompare( arguments.row.updated_at, staleBefore() ) < 0 ? "preview" : arguments.row.status;
	}

	private function refuseIfRunning( required numeric firmId ){
		if ( variables.imports.hasRunning( arguments.firmId, staleBefore() ) ) {
			throw( type = "DataImports.InUse", message = "Another import is being saved. Wait for it to finish, then check this one again." );
		}
	}

	private date function staleBefore(){
		return dateAdd( "n", -variables.STALE_MINUTES, now() );
	}

	private struct function cleanDecision( required any given, required string sheet ){
		if ( !isStruct( arguments.given ) ) {
			throw( type = "DataImports.InvalidDecision", message = "Decisions must be sent as { row : { choice, match } }.", extendedInfo = arguments.sheet );
		}

		var choice = structKeyExists( arguments.given, "choice" ) && isSimpleValue( arguments.given.choice ) ? lCase( arguments.given.choice ) : "?";
		var match  = structKeyExists( arguments.given, "match" ) && isSimpleValue( arguments.given.match ) ? arguments.given.match : "";

		// Matters have no "same": the one that is here stays as it is, so leaving the row out says it.
		var allowed = arguments.sheet == "people" ? [ "", "skip", "same", "different" ] : [ "", "skip", "different" ];

		if ( !allowed.find( choice ) || ( choice == "same" && !reFind( "^(contact|row):[0-9]{1,18}$", match ) ) ) {
			throw( type = "DataImports.InvalidDecision", message = "That is not one of the choices.", extendedInfo = arguments.sheet );
		}

		return { "choice" : choice, "match" : choice == "same" ? match : "" };
	}

	/**
	 * Decisions of an earlier preview, for the rows the new file still has
	 * word for word. Rows move when a file is corrected, so they are matched on
	 * what they say. A row that is there twice is left for the person.
	 */
	private struct function carriedOver( required struct earlier, required struct read ){
		var carried = { "people" : {}, "matters" : {} };
		var moved   = {};

		for ( var sheet in [ "people", "matters" ] ) {
			var before = rowsByContent( arguments.earlier.rows[ sheet ] );
			var after  = rowsByContent( arguments.read[ sheet ] );
			var chosen = structKeyExists( arguments.earlier.decisions, sheet ) ? arguments.earlier.decisions[ sheet ] : {};

			for ( var text in before ) {
				if ( before[ text ] > 0 && structKeyExists( after, text ) && after[ text ] > 0 ) {
					if ( sheet == "people" ) {
						moved[ "row:#before[ text ]#" ] = "row:#after[ text ]#";
					}

					if ( structKeyExists( chosen, toString( before[ text ] ) ) ) {
						carried[ sheet ][ toString( after[ text ] ) ] = chosen[ toString( before[ text ] ) ];
					}
				}
			}
		}

		for ( var rowNo in structKeyArray( carried.people ) ) {
			var decision = carried.people[ rowNo ];

			if ( left( decision.match, 4 ) == "row:" ) {
				if ( structKeyExists( moved, decision.match ) ) {
					decision.match = moved[ decision.match ];
				} else {
					structDelete( carried.people, rowNo );
				}
			}
		}

		return carried;
	}

	/** hash of a row's values -> its number, or 0 when two rows say the same */
	private struct function rowsByContent( required array rows ){
		var found = {};

		for ( var row in arguments.rows ) {
			var keys = structKeyArray( row.values ).sort( "textnocase" );
			var said = "";

			for ( var key in keys ) {
				said &= key & "=" & row.values[ key ] & chr( 10 );
			}

			var text = hash( said, "SHA-256" );

			found[ text ] = structKeyExists( found, text ) ? 0 : row.row;
		}

		return found;
	}

	private struct function givenNumbers( required struct planned ){
		var numbers = { "client" : [], "matter" : [] };

		for ( var line in arguments.planned.people ) {
			if ( [ "create", "use" ].find( line.outcome ) && structKeyExists( line.work, "client" ) && len( line.work.client.clientNumber ) ) {
				numbers.client.append( line.work.client.clientNumber );
			}
		}

		for ( var line in arguments.planned.matters ) {
			if ( line.outcome == "create" && len( line.work.matterNumber ) ) {
				numbers.matter.append( line.work.matterNumber );
			}
		}

		return numbers;
	}

	/** Things about the whole import worth knowing before it is saved. */
	private array function notesAbout( required numeric firmId, required struct content, required struct planned ){
		var notes   = duplicate( arguments.content.rows.notes );
		var numbers = givenNumbers( arguments.planned );
		var blanks  = {};

		if ( arguments.planned.counts.clients > 0 ) {
			notes.append( "Clients without a number, and new ones after this, are numbered from #variables.setupService.nextAfter( arguments.firmId, 'client', numbers.client )#." );
		}

		if ( arguments.planned.counts.matters > 0 ) {
			notes.append( "Matters without a number, and new ones after this, are numbered from #variables.setupService.nextAfter( arguments.firmId, 'matter', numbers.matter )#." );
		}

		for ( var line in arguments.planned.matters ) {
			if ( line.outcome == "create" && !structKeyExists( blanks, "type#line.work.matterTypeId#" ) ) {
				blanks[ "type#line.work.matterTypeId#" ] = variables.customFields
					.forMatterType( arguments.firmId, line.work.matterTypeId )
					.filter( ( field ) => field.isRequired )
					.map( ( field ) => field.label );
			}
		}

		var labels = {};

		for ( var type in blanks ) {
			for ( var label in blanks[ type ] ) {
				labels[ label ] = true;
			}
		}

		if ( !labels.isEmpty() ) {
			notes.append( "Fields your firm requires are not in the template and will be empty on the imported matters: #structKeyArray( labels ).sort( 'textnocase' ).toList( ', ' )#." );
		}

		return notes;
	}

	private string function notReadyReason( required struct counts ){
		if ( arguments.counts.problems > 0 ) {
			return "Some rows still have mistakes. Correct them in the file and upload it again, or leave those rows out.";
		}

		if ( arguments.counts.undecided > 0 ) {
			return "Some rows look like records that are already here. Say for each whether it is the same.";
		}

		return "There is nothing to import: every row is left out or already here.";
	}

	private struct function withoutWork( required struct line ){
		var shown = duplicate( arguments.line );

		structDelete( shown, "work" );
		shown[ "row" ] = javacast( "int", shown.row );

		return shown;
	}

	private struct function present( required struct row ){
		return {
			"id"           : javacast( "long", arguments.row.id ),
			"status"       : statusOf( arguments.row ),
			"originalName" : arguments.row.original_name,
			"counts"       : isJSON( arguments.row.counts_json ?: "" ) ? deserializeJSON( arguments.row.counts_json ) : {},
			"error"        : arguments.row.error ?: "",
			"createdBy"    : arguments.row.created_by_name,
			"createdAt"    : isoOf( arguments.row.created_at ),
			"importedAt"   : isoOf( arguments.row.imported_at ?: "" ),
			"undoneAt"     : isoOf( arguments.row.undone_at ?: "" ),
			"undoneBy"     : arguments.row.undone_by_name ?: ""
		};
	}

	private string function isoOf( required any given ){
		return isDate( arguments.given ) ? dateTimeFormat( arguments.given, "iso" ) : "";
	}

}
