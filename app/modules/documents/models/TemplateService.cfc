/**
 * Document automation (plan module B09): templates and clauses with
 * approved text, generation from approved fields only, and a snapshot of
 * every generation so it can be run again and give the same document.
 *
 * - **Text is drafted, then approved, then frozen.** Saving changes the one
 *   draft; approving it retires the version approved before. Only approved
 *   text generates documents. A template that names an unknown field, or a
 *   clause with no approved text, cannot be approved.
 * - **Fields come only from MergeFields**: no query or expression in a
 *   template.
 * - **A generation keeps what it used** (generation_runs): the template
 *   version, each clause version, and every merged value, as JSON with its
 *   hash. `regenerate` fills the same frozen text with the same values and
 *   reports whether the new .docx has the same SHA-256 as the first.
 * - Output is a Word .docx (the original) and a PDF rendition, kept as one
 *   new document version (see DocumentService.storeGenerated and recordGenerated).
 *
 * Users come in as `{ id, name }`.
 */
component singleton {

	property name="templates"        inject="TemplateRepository@documents";
	property name="templateVersions" inject="TemplateVersionRepository@documents";
	property name="clauses"          inject="ClauseRepository@documents";
	property name="clauseVersions"   inject="ClauseVersionRepository@documents";
	property name="runs"             inject="GenerationRunRepository@documents";
	property name="engine"           inject="TemplateEngine@documents";
	property name="fields"           inject="MergeFields@documents";
	property name="docx"             inject="DocxWriter@documents";
	property name="pdf"              inject="PdfWriter@documents";
	property name="documentService"  inject="DocumentService@documents";
	property name="documentVersions" inject="DocumentVersionRepository@documents";
	property name="store"            inject="FileStore@documents";
	property name="walls"            inject="MatterAccessService@matters";
	property name="timeline"         inject="MatterEventRepository@matters";
	property name="reader"           inject="ValueReader@clients";

	variables.ERROR = "Templates.InvalidTemplate";
	variables.STATE = "Templates.InvalidState";
	variables.KINDS = [ "draft", "executed", "received", "correspondence", "evidence", "other" ];

	variables.DOCX_MIME = "application/vnd.openxmlformats-officedocument.wordprocessingml.document";

	/* ========================================================= templates */

	array function listTemplates( required numeric firmId, boolean activeOnly = false ){
		var found = [];

		for ( var template in variables.templates.listForFirm( arguments.firmId ) ) {
			if ( arguments.activeOnly && !template.isActive ) {
				continue;
			}

			var approved = variables.templateVersions.approvedOf( arguments.firmId, template.id );
			var draft    = variables.templateVersions.draftOf( arguments.firmId, template.id );

			template[ "approvedVersionNumber" ] = approved.isEmpty() ? "" : approved.versionNumber;
			template[ "hasDraft" ]              = !draft.isEmpty();
			template[ "sources" ]               = approved.isEmpty() ? [] : sourcesOf( arguments.firmId, approved.body );
			found.append( template );
		}

		return found;
	}

	/** A template with every version, newest first, or {}. */
	struct function getTemplate( required numeric firmId, required numeric id ){
		var found = variables.templates.findInFirm( arguments.firmId, arguments.id );

		if ( found.isEmpty() ) {
			return {};
		}

		found[ "versions" ] = newestFirst( variables.templateVersions.forParent( arguments.firmId, found.id ) );

		var approved = variables.templateVersions.approvedOf( arguments.firmId, found.id );

		found[ "approvedVersionNumber" ] = approved.isEmpty() ? "" : approved.versionNumber;

		return found;
	}

	/** @input name, body, and optionally category, description, documentKind, changeNote */
	struct function createTemplate( required numeric firmId, required struct user, required struct input ){
		var data = cleanTemplate( arguments.input, true );
		var body = readBody( arguments.input, true );
		var note = readChangeNote( arguments.input );

		variables.engine.parse( body, true );

		var made = {};

		transaction {
			data[ "isActive" ] = true;
			made = variables.templates.insert( arguments.firmId, data );
			newDraft( "template", arguments.firmId, arguments.user, made.id, body, note );
		}

		return getTemplate( arguments.firmId, made.id );
	}

	/** @input name, category, description, documentKind, isActive (any of them) */
	struct function updateTemplate( required numeric firmId, required numeric id, required numeric version, required struct input ){
		var found = requireTemplate( arguments.firmId, arguments.id );

		variables.templates.updateInFirm( arguments.firmId, found.id, arguments.version, cleanTemplate( arguments.input, false ) );

		return getTemplate( arguments.firmId, found.id );
	}

	/**
	 * Change the draft's text, or start a draft from the text given.
	 *
	 * @input body, changeNote?, draftVersion? (the draft's version, to refuse a stale save)
	 */
	struct function saveTemplateDraft( required numeric firmId, required struct user, required numeric id, required struct input ){
		var found = requireTemplate( arguments.firmId, arguments.id );
		var body  = readBody( arguments.input, true );

		variables.engine.parse( body, true );
		saveDraft( "template", arguments.firmId, arguments.user, found.id, body, arguments.input );

		return getTemplate( arguments.firmId, found.id );
	}

	/**
	 * Approve the draft. Every clause it names must have approved text.
	 *
	 * @input versionId, version (the draft's)
	 */
	struct function approveTemplate( required numeric firmId, required struct user, required numeric id, required struct input ){
		var found  = requireTemplate( arguments.firmId, arguments.id );
		var draft  = requireDraft( variables.templateVersions, arguments.firmId, found.id, arguments.input, "templateId" );
		var parsed = variables.engine.parse( draft.body, true );

		for ( var key in parsed.clauses ) {
			var clause = variables.clauses.findByKey( arguments.firmId, key );

			if ( clause.isEmpty() || !clause.isActive || variables.clauseVersions.approvedOf( arguments.firmId, clause.id ).isEmpty() ) {
				throw( type = variables.ERROR, message = "The clause ""#key#"" has no approved text yet. Approve it first.", extendedInfo = "body" );
			}
		}

		approveDraft( variables.templateVersions, arguments.firmId, arguments.user, found.id, draft );

		return getTemplate( arguments.firmId, found.id );
	}

	/* =========================================================== clauses */

	array function listClauses( required numeric firmId ){
		var found = [];

		for ( var clause in variables.clauses.listForFirm( arguments.firmId ) ) {
			var approved = variables.clauseVersions.approvedOf( arguments.firmId, clause.id );
			var draft    = variables.clauseVersions.draftOf( arguments.firmId, clause.id );

			clause[ "approvedVersionNumber" ] = approved.isEmpty() ? "" : approved.versionNumber;
			clause[ "hasDraft" ]              = !draft.isEmpty();
			found.append( clause );
		}

		return found;
	}

	struct function getClause( required numeric firmId, required numeric id ){
		var found = variables.clauses.findInFirm( arguments.firmId, arguments.id );

		if ( found.isEmpty() ) {
			return {};
		}

		found[ "versions" ] = newestFirst( variables.clauseVersions.forParent( arguments.firmId, found.id ) );

		var approved = variables.clauseVersions.approvedOf( arguments.firmId, found.id );

		found[ "approvedVersionNumber" ] = approved.isEmpty() ? "" : approved.versionNumber;

		return found;
	}

	/** @input clauseKey, name, body, and optionally category, changeNote */
	struct function createClause( required numeric firmId, required struct user, required struct input ){
		var data = cleanClause( arguments.input, true );
		var body = readBody( arguments.input, true );
		var note = readChangeNote( arguments.input );

		variables.engine.parse( body, false );

		if ( !variables.clauses.findByKey( arguments.firmId, data.clauseKey ).isEmpty() ) {
			throw( type = "Templates.ClauseExists", message = "Another clause already uses that key." );
		}

		var made = {};

		transaction {
			data[ "isActive" ] = true;
			made = variables.clauses.insert( arguments.firmId, data );
			newDraft( "clause", arguments.firmId, arguments.user, made.id, body, note );
		}

		return getClause( arguments.firmId, made.id );
	}

	/** @input name, category, isActive (any of them). The key never changes: templates name it. */
	struct function updateClause( required numeric firmId, required numeric id, required numeric version, required struct input ){
		var found = requireClause( arguments.firmId, arguments.id );

		variables.clauses.updateInFirm( arguments.firmId, found.id, arguments.version, cleanClause( arguments.input, false ) );

		return getClause( arguments.firmId, found.id );
	}

	struct function saveClauseDraft( required numeric firmId, required struct user, required numeric id, required struct input ){
		var found = requireClause( arguments.firmId, arguments.id );
		var body  = readBody( arguments.input, true );

		variables.engine.parse( body, false );
		saveDraft( "clause", arguments.firmId, arguments.user, found.id, body, arguments.input );

		return getClause( arguments.firmId, found.id );
	}

	struct function approveClause( required numeric firmId, required struct user, required numeric id, required struct input ){
		var found = requireClause( arguments.firmId, arguments.id );
		var draft = requireDraft( variables.clauseVersions, arguments.firmId, found.id, arguments.input, "clauseId" );

		variables.engine.parse( draft.body, false );
		approveDraft( variables.clauseVersions, arguments.firmId, arguments.user, found.id, draft );

		return getClause( arguments.firmId, found.id );
	}

	/* ======================================================== generation */

	/** The approved fields, for the template editor. */
	struct function catalogue(){
		return variables.fields.catalogue();
	}

	/**
	 * Generate a document on a matter from a template's approved text.
	 *
	 * @input matterId, and optionally documentId (a new version of that
	 *        document instead of a new document), title, category,
	 *        inputs { name : text }, note
	 * @given the fields another module registered: { source : { reference, values } }.
	 *        `reference` says which record they are from and is kept in the
	 *        snapshot. Only that module may pass it, never a request.
	 * @return { document, run }
	 */
	struct function generate(
		required numeric firmId,
		required struct user,
		required numeric templateId,
		required struct input,
		struct given = {}
	){
		var template = requireTemplate( arguments.firmId, arguments.templateId );

		if ( !template.isActive ) {
			throw( type = variables.STATE, message = "This template is not in use." );
		}

		var approved = variables.templateVersions.approvedOf( arguments.firmId, template.id );

		if ( approved.isEmpty() ) {
			throw( type = variables.STATE, message = "This template has no approved text yet." );
		}

		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", "Templates.InvalidInput" );

		if ( matterId == 0 ) {
			throw( type = "Templates.InvalidInput", message = "This field is required.", extendedInfo = "matterId" );
		}

		variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		for ( var source in sourcesOf( arguments.firmId, approved.body ) ) {
			if ( !structKeyExists( arguments.given, source ) ) {
				throw( type = "Templates.InvalidInput", message = variables.fields.refusalFor( source ), extendedInfo = "templateId" );
			}
		}

		var documentId = reader.readId( reader.valueOf( arguments.input, "documentId" ), "documentId", "Templates.InvalidInput" );
		var details    = {};

		if ( documentId > 0 ) {
			var existing = variables.documentService.requireWritableDocument( arguments.firmId, arguments.user, documentId );

			if ( existing.matterId != matterId ) {
				throw( type = "Templates.InvalidInput", message = "That document belongs to another matter.", extendedInfo = "documentId" );
			}

			details[ "title" ] = existing.title;
		} else {
			var typedTitle    = reader.readText( reader.valueOf( arguments.input, "title" ), "title", 255, "Templates.InvalidInput" );
			var typedCategory = reader.readText( reader.valueOf( arguments.input, "category" ), "category", 100, "Templates.InvalidInput" );
			var described     = {
				"title"    : len( typedTitle ) ? typedTitle : template.name,
				"kind"     : template.documentKind,
				"category" : len( typedCategory ) ? typedCategory : template.category
			};

			details = variables.documentService.cleanNewDocument( arguments.firmId, arguments.user, described, matterId );
		}

		var inputs = reader.valueOf( arguments.input, "inputs", {} );

		if ( isSimpleValue( inputs ) && !len( trim( inputs ) ) ) {
			inputs = {};
		}

		if ( !isStruct( inputs ) ) {
			throw( type = "Templates.InvalidInput", message = "Inputs are name and text pairs.", extendedInfo = "inputs" );
		}

		// The approved text of every clause the template names, frozen by version.
		var parsed      = variables.engine.parse( approved.body, true );
		var clauseUsed  = {};

		for ( var key in parsed.clauses ) {
			var clause  = variables.clauses.findByKey( arguments.firmId, key );
			var current = clause.isEmpty() ? {} : variables.clauseVersions.approvedOf( arguments.firmId, clause.id );

			if ( current.isEmpty() || !clause.isActive ) {
				throw( type = variables.STATE, message = "The clause ""#key#"" has no approved text in use." );
			}

			clauseUsed[ key ] = { "clauseVersionId" : current.id, "bodySha256" : current.bodySha256 };
		}

		var snapshot = {
			"format"             : 1,
			"templateId"         : template.id,
			"templateVersionId"  : approved.id,
			"templateBodySha256" : approved.bodySha256,
			"clauses"            : clauseUsed,
			"values"             : variables.fields.valuesFor( arguments.firmId, arguments.user, matterId, inputs ),
			"title"              : details.title
		};

		for ( var from in arguments.given ) {
			snapshot[ "sources" ][ from ] = arguments.given[ from ].reference;
			structAppend( snapshot.values, arguments.given[ from ].values );
		}

		// Filled from the snapshot as it will be stored, so a regeneration
		// fills exactly what this one did.
		var frozen = serializeJSON( snapshot );

		return produce(
			firmId     = arguments.firmId,
			user       = arguments.user,
			matterId   = matterId,
			documentId = documentId,
			details    = details,
			frozen     = frozen,
			repeatOf   = {},
			note       = reader.readText( reader.valueOf( arguments.input, "note" ), "note", 1000, "Templates.InvalidInput" )
		);
	}

	/**
	 * Run a generation again from its snapshot: the same frozen template and
	 * clause text, the same values. Adds a new version to the same document.
	 *
	 * @return { document, run, reproduced } where `reproduced` says the new
	 *         .docx has the same SHA-256 as the original run's
	 */
	struct function regenerate( required numeric firmId, required struct user, required numeric runId, required struct input ){
		var original = requireRun( arguments.firmId, arguments.user, arguments.runId );
		var madeVersion = variables.documentVersions.findInFirm( arguments.firmId, original.documentVersionId );
		var document    = madeVersion.isEmpty() ? {} : variables.documentService.get( arguments.firmId, arguments.user, madeVersion.documentId );

		if ( document.isEmpty() ) {
			throw( type = "Templates.NotFound", message = "No such generation." );
		}

		variables.documentService.requireWritableDocument( arguments.firmId, arguments.user, document.id );

		var made = produce(
			firmId     = arguments.firmId,
			user       = arguments.user,
			matterId   = original.matterId,
			documentId = document.id,
			details    = { "title" : document.title },
			frozen     = original.snapshot,
			repeatOf   = original,
			note       = reader.readText( reader.valueOf( arguments.input, "note" ), "note", 1000, "Templates.InvalidInput" )
		);

		made[ "reproduced" ] = made.run.outputSha256 == original.outputSha256;

		return made;
	}

	/** A generation run with its snapshot read, or {} when not there or not visible. */
	struct function getRun( required numeric firmId, required struct user, required numeric id ){
		var found = variables.runs.findInFirm( arguments.firmId, arguments.id );

		if ( found.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, found.matterId ) ) {
			return {};
		}

		found[ "snapshot" ] = deserializeJSON( found.snapshot );

		return found;
	}

	/* ----------------------------------------------------------- private */

	/**
	 * Fill a frozen snapshot, write the .docx and the PDF, and keep them as a
	 * new version with a run recording it.
	 */
	private struct function produce(
		required numeric firmId,
		required struct user,
		required numeric matterId,
		required numeric documentId,
		required struct details,
		required string frozen,
		required struct repeatOf,
		required string note
	){
		var snapshot = deserializeJSON( arguments.frozen );
		var template = variables.templateVersions.findInFirm( arguments.firmId, val( snapshot.templateVersionId ) );

		// The frozen text must still be the text that was used.
		if ( template.isEmpty() || template.bodySha256 != snapshot.templateBodySha256 ) {
			throw( type = variables.STATE, message = "The template text this used is no longer on file." );
		}

		var clauseTrees = {};

		for ( var key in snapshot.clauses ) {
			var used   = snapshot.clauses[ key ];
			var clause = variables.clauseVersions.findInFirm( arguments.firmId, val( used.clauseVersionId ) );

			if ( clause.isEmpty() || clause.bodySha256 != used.bodySha256 ) {
				throw( type = variables.STATE, message = "The clause text this used is no longer on file." );
			}

			clauseTrees[ key ] = variables.engine.parse( clause.body, false );
		}

		var text       = variables.engine.render( variables.engine.parse( template.body, true ), snapshot.values, clauseTrees );
		var paragraphs = variables.engine.paragraphs( text );
		var wordBytes  = variables.docx.write( paragraphs );
		var pdfBytes   = variables.pdf.write( paragraphs, snapshot.title );
		var baseName   = fileBaseName( snapshot.title );

		// Stored and scanned before the transaction, so no connection is held
		// open for a scan; removed again if the rows are not written.
		var kept = variables.documentService.storeGenerated( arguments.firmId, [
			{ bytes : wordBytes, extension : "docx", mimeType : variables.DOCX_MIME, role : "original", name : baseName & ".docx" },
			{ bytes : pdfBytes, extension : "pdf", mimeType : "application/pdf", role : "pdf", name : baseName & ".pdf" }
		] );
		var made = {};
		var run  = {};

		try {
			transaction {
				made = variables.documentService.recordGenerated(
					firmId     = arguments.firmId,
					user       = arguments.user,
					matterId   = arguments.matterId,
					documentId = arguments.documentId,
					details    = arguments.details,
					kept       = kept,
					note       = len( arguments.note ) ? arguments.note : ( arguments.repeatOf.isEmpty() ? "Generated" : "Generated again from run #arguments.repeatOf.id#" )
				);

				run = variables.runs.insert( arguments.firmId, {
					"templateVersionId" : template.id,
					"matterId"          : arguments.matterId,
					"documentVersionId" : made.versionId,
					"repeatOfRunId"     : arguments.repeatOf.isEmpty() ? 0 : arguments.repeatOf.id,
					"snapshot"          : arguments.frozen,
					"snapshotSha256"    : lCase( hash( arguments.frozen, "SHA-256", "utf-8" ) ),
					"outputSha256"      : variables.store.hashBytes( wordBytes ),
					"createdByUserId"   : val( arguments.user.id ),
					"createdByName"     : arguments.user.name
				} );

				variables.timeline.add(
					arguments.firmId,
					arguments.matterId,
					"document",
					left( "Generated #snapshot.title# (version #made.versionNumber#)", 255 ),
					"",
					val( arguments.user.id ),
					arguments.user.name
				);
			}
		} catch ( any e ) {
			// The rows rolled back (or never committed); the files go too.
			variables.documentService.discard( arguments.firmId, kept );
			rethrow;
		}

		run[ "snapshot" ] = snapshot;

		return { "document" : variables.documentService.get( arguments.firmId, arguments.user, made.documentId ), "run" : run };
	}

	/** The registered field sources an approved text needs, its clauses' included. */
	private array function sourcesOf( required numeric firmId, required string body ){
		var text = arguments.body;

		for ( var tag in reMatchNoCase( "\{\{\s*clause:[^{}]+\}\}", arguments.body ) ) {
			var clause = variables.clauses.findByKey( arguments.firmId, lCase( trim( replace( listRest( tag, ":" ), "}}", "" ) ) ) );

			if ( !clause.isEmpty() ) {
				var current = variables.clauseVersions.approvedOf( arguments.firmId, clause.id );

				text &= current.isEmpty() ? "" : current.body;
			}
		}

		return variables.fields.sourcesIn( text );
	}

	private struct function requireRun( required numeric firmId, required struct user, required numeric id ){
		var found = variables.runs.findInFirm( arguments.firmId, arguments.id );

		if ( found.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, found.matterId ) ) {
			throw( type = "Templates.NotFound", message = "No such generation." );
		}

		return found;
	}

	private struct function requireTemplate( required numeric firmId, required numeric id ){
		var found = variables.templates.findInFirm( arguments.firmId, arguments.id );

		if ( found.isEmpty() ) {
			throw( type = "Templates.NotFound", message = "No such template." );
		}

		return found;
	}

	private struct function requireClause( required numeric firmId, required numeric id ){
		var found = variables.clauses.findInFirm( arguments.firmId, arguments.id );

		if ( found.isEmpty() ) {
			throw( type = "Templates.NotFound", message = "No such clause." );
		}

		return found;
	}

	/** The draft named in the input, which must be the parent's current draft. */
	private struct function requireDraft(
		required any repository,
		required numeric firmId,
		required numeric parentId,
		required struct input,
		required string parentKey
	){
		var versionId = reader.readId( reader.valueOf( arguments.input, "versionId" ), "versionId", variables.ERROR );
		var draft     = arguments.repository.findInFirm( arguments.firmId, versionId );

		if ( draft.isEmpty() || draft[ arguments.parentKey ] != arguments.parentId ) {
			throw( type = variables.ERROR, message = "That is not a version of this one.", extendedInfo = "versionId" );
		}

		if ( draft.status != "draft" ) {
			throw( type = variables.STATE, message = "Only a draft can be approved; version #draft.versionNumber# is #draft.status#." );
		}

		var sent = reader.valueOf( arguments.input, "version" );

		if ( isNumeric( sent ) && val( sent ) != draft.version ) {
			throw( type = "Persistence.Stale", message = "Someone else changed this since you opened it. Reload it and make your change again." );
		}

		return draft;
	}

	private function approveDraft(
		required any repository,
		required numeric firmId,
		required struct user,
		required numeric parentId,
		required struct draft
	){
		transaction {
			arguments.repository.lockParent( arguments.firmId, arguments.parentId );
			arguments.repository.retireApproved( arguments.firmId, arguments.parentId );
			arguments.repository.approveDraft( arguments.firmId, arguments.draft.id, arguments.draft.version, val( arguments.user.id ), arguments.user.name );
		}
	}

	/** A new draft version of a template or clause. Call inside a transaction. */
	private function newDraft(
		required string kind,
		required numeric firmId,
		required struct user,
		required numeric parentId,
		required string body,
		required string note
	){
		var number = nextNumber( arguments.kind, arguments.firmId, arguments.parentId );
		var data   = {
			"versionNumber"   : number,
			"status"          : "draft",
			"body"            : arguments.body,
			"bodySha256"      : lCase( hash( arguments.body, "SHA-256", "utf-8" ) ),
			"changeNote"      : arguments.note,
			"createdByUserId" : val( arguments.user.id ),
			"createdByName"   : arguments.user.name
		};

		data[ arguments.kind == "template" ? "templateId" : "clauseId" ] = arguments.parentId;

		return versionsOf( arguments.kind ).insert( arguments.firmId, data );
	}

	/** Change the draft in place, or start one. */
	private function saveDraft(
		required string kind,
		required numeric firmId,
		required struct user,
		required numeric parentId,
		required string body,
		required struct input
	){
		var note       = readChangeNote( arguments.input );
		var repository = versionsOf( arguments.kind );

		transaction {
			repository.lockParent( arguments.firmId, arguments.parentId );

			var draft = repository.draftOf( arguments.firmId, arguments.parentId );

			if ( draft.isEmpty() ) {
				newDraft( arguments.kind, arguments.firmId, arguments.user, arguments.parentId, arguments.body, note );
			} else {
				var sent = reader.valueOf( arguments.input, "draftVersion" );

				repository.updateInFirm(
					arguments.firmId,
					draft.id,
					isNumeric( sent ) ? val( sent ) : draft.version,
					{
						"body"            : arguments.body,
						"bodySha256"      : lCase( hash( arguments.body, "SHA-256", "utf-8" ) ),
						"changeNote"      : note,
						"createdByUserId" : val( arguments.user.id ),
						"createdByName"   : arguments.user.name
					}
				);
			}
		}
	}

	/** Take the parent's next version number (row locked for the transaction). */
	private numeric function nextNumber( required string kind, required numeric firmId, required numeric parentId ){
		// A method call straight on a bracketed ternary does not parse in ACF.
		var parents = arguments.kind == "template" ? variables.templates : variables.clauses;
		var next    = parents.takeNextVersionNumber( arguments.firmId, arguments.parentId );

		if ( next == 0 ) {
			throw( type = "Templates.NotFound", message = "No such template or clause." );
		}

		return next;
	}

	private struct function cleanTemplate( required struct input, required boolean isCreate ){
		var data = {};

		if ( arguments.isCreate || structKeyExists( arguments.input, "name" ) ) {
			data[ "name" ] = reader.readText( reader.valueOf( arguments.input, "name" ), "name", 150, variables.ERROR, true );
		}

		for ( var field in [ { key : "category", max : 100 }, { key : "description", max : 1000 } ] ) {
			if ( structKeyExists( arguments.input, field.key ) ) {
				data[ field.key ] = reader.readText( reader.valueOf( arguments.input, field.key ), field.key, field.max, variables.ERROR );
			}
		}

		if ( structKeyExists( arguments.input, "documentKind" ) && len( trim( reader.valueOf( arguments.input, "documentKind" ) ) ) ) {
			data[ "documentKind" ] = reader.readChoice( reader.valueOf( arguments.input, "documentKind" ), variables.KINDS, "documentKind", variables.ERROR );
		} else if ( arguments.isCreate ) {
			data[ "documentKind" ] = "draft";
		}

		if ( !arguments.isCreate && structKeyExists( arguments.input, "isActive" ) ) {
			data[ "isActive" ] = readFlag( arguments.input, "isActive" );
		}

		return data;
	}

	private struct function cleanClause( required struct input, required boolean isCreate ){
		var data = {};

		if ( arguments.isCreate ) {
			var key = lCase( reader.readText( reader.valueOf( arguments.input, "clauseKey" ), "clauseKey", 60, variables.ERROR, true ) );

			if ( !reFind( "^[a-z0-9][a-z0-9-]{0,59}$", key ) ) {
				throw( type = variables.ERROR, message = "Use lower-case letters, digits and hyphens.", extendedInfo = "clauseKey" );
			}

			data[ "clauseKey" ] = key;
		}

		if ( arguments.isCreate || structKeyExists( arguments.input, "name" ) ) {
			data[ "name" ] = reader.readText( reader.valueOf( arguments.input, "name" ), "name", 150, variables.ERROR, true );
		}

		if ( structKeyExists( arguments.input, "category" ) ) {
			data[ "category" ] = reader.readText( reader.valueOf( arguments.input, "category" ), "category", 100, variables.ERROR );
		}

		if ( !arguments.isCreate && structKeyExists( arguments.input, "isActive" ) ) {
			data[ "isActive" ] = readFlag( arguments.input, "isActive" );
		}

		return data;
	}

	private boolean function readFlag( required struct input, required string field ){
		var given = reader.valueOf( arguments.input, arguments.field );

		if ( !isBoolean( given ) ) {
			throw( type = variables.ERROR, message = "Must be true or false.", extendedInfo = arguments.field );
		}

		return given;
	}

	/** A template's or clause's text: at most 200,000 characters. */
	private string function readBody( required struct input, required boolean mandatory ){
		var given = reader.valueOf( arguments.input, "body" );

		if ( !isSimpleValue( given ) ) {
			throw( type = variables.ERROR, message = "Must be text.", extendedInfo = "body" );
		}

		if ( arguments.mandatory && !len( trim( given ) ) ) {
			throw( type = variables.ERROR, message = "This field is required.", extendedInfo = "body" );
		}

		if ( len( given ) > 200000 ) {
			throw( type = variables.ERROR, message = "Must be 200,000 characters or fewer.", extendedInfo = "body" );
		}

		// Line endings are kept as line feeds, so a body hashes the same
		// whichever system it was typed on.
		return replace( given, chr( 13 ) & chr( 10 ), chr( 10 ), "all" );
	}

	private string function readChangeNote( required struct input ){
		return reader.readText( reader.valueOf( arguments.input, "changeNote" ), "changeNote", 1000, variables.ERROR );
	}

	private any function versionsOf( required string kind ){
		return arguments.kind == "template" ? variables.templateVersions : variables.clauseVersions;
	}

	private array function newestFirst( required array oldestFirst ){
		var found = [];

		for ( var i = arguments.oldestFirst.len(); i >= 1; i-- ) {
			found.append( arguments.oldestFirst[ i ] );
		}

		return found;
	}

	/** A download name from a title: letters, digits, spaces and a few marks. */
	private string function fileBaseName( required string title ){
		var name = trim( reReplace( arguments.title, "[^A-Za-z0-9 ._()-]+", " ", "all" ) );

		name = reReplace( name, "\s+", " ", "all" );

		return len( name ) ? left( name, 120 ) : "document";
	}

}
