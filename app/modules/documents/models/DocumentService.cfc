/**
 * Documents of a matter (plan module B08): private storage, versions that
 * are never changed, a malware check on every file, and approval of one
 * exact version.
 *
 * - **A document is seen only through its matter.** Every read and write
 *   asks `MatterAccessService.requireVisible` first, so a wall hides a
 *   matter's documents as it hides the matter, and another firm's document
 *   is "not found".
 * - **Versions are never edited.** A new upload, a generation or a restore
 *   adds the next number. Restoring version 2 makes version 5 a copy of it,
 *   pointing at the same stored bytes; nothing is overwritten.
 * - **Approval is of exact bytes.** The approver sends the version and the
 *   SHA-256 they reviewed; the stored file is hashed again and both must
 *   match. Approving never covers a later version, and nobody approves a
 *   version they made.
 * - **A file is served only if it passed the scan** (or the environment
 *   allows unscanned files, see FileScanner.mayServe).
 *
 * Users come in as `{ id, name }`.
 */
component singleton {

	property name="documents" inject="DocumentRepository@documents";
	property name="versions"  inject="DocumentVersionRepository@documents";
	property name="files"     inject="VersionFileRepository@documents";
	property name="stored"    inject="StoredFileRepository@documents";
	property name="runs"      inject="GenerationRunRepository@documents";
	property name="store"     inject="FileStore@documents";
	property name="policy"    inject="UploadPolicy@documents";
	property name="scanner"   inject="FileScanner@documents";
	property name="walls"     inject="MatterAccessService@matters";
	property name="timeline"  inject="MatterEventRepository@matters";
	property name="reader"    inject="ValueReader@clients";

	variables.ERROR = "Documents.InvalidDocument";
	variables.STATE = "Documents.InvalidState";

	// Scan results that may be scanned again. Never `infected` or `clean`, and
	// not `pending`, which would be a scan still running.
	variables.WAITING  = [ "not_scanned", "failed" ];

	variables.KINDS    = [ "draft", "executed", "received", "correspondence", "evidence", "other" ];
	variables.STATUSES = [ "active", "final", "archived" ];

	/* ============================================================= reads */

	/** The documents of a matter the user can see, each with its latest version. */
	array function listForMatter( required numeric firmId, required struct user, required numeric matterId ){
		variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		var found = variables.documents.forMatter( arguments.firmId, arguments.matterId );

		for ( var shown in found ) {
			var history = variables.versions.forDocument( arguments.firmId, shown.id );

			shown[ "latestVersion" ]   = history.isEmpty() ? {} : summary( history[ history.len() ] );
			shown[ "approvedVersion" ] = approvedIn( history );
		}

		return found;
	}

	/** One document with every version and its files, or {} when not there or not visible. */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		var found = variables.documents.findInFirm( arguments.firmId, arguments.id );

		if ( found.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, found.matterId ) ) {
			return {};
		}

		var history = variables.versions.forDocument( arguments.firmId, found.id );

		for ( var version in history ) {
			version[ "files" ] = filesOf( arguments.firmId, version.id );

			var run = variables.runs.forDocumentVersion( arguments.firmId, version.id );

			version[ "generationRunId" ] = run.isEmpty() ? "" : run.id;
		}

		var newestFirst = [];

		for ( var i = history.len(); i >= 1; i-- ) {
			newestFirst.append( history[ i ] );
		}

		found[ "versions" ]        = newestFirst;
		found[ "approvedVersion" ] = approvedIn( history );
		found[ "relatedDocument" ] = relatedOf( arguments.firmId, arguments.user, found );

		return found;
	}

	/* ============================================================ writes */

	/**
	 * A new document from an upload, as its version 1.
	 *
	 * @input  matterId, title, and optionally kind, category, description,
	 *         relatedDocumentId, note (about the version)
	 * @upload { path, clientFile }: the staged upload
	 */
	struct function create( required numeric firmId, required struct user, required struct input, required struct upload ){
		var matterId = readRequiredId( arguments.input, "matterId" );

		variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		var data = cleanDocument( arguments.firmId, arguments.user, arguments.input, true, matterId );
		var note = readNote( arguments.input );
		var kept = accept( arguments.firmId, arguments.upload );

		var made = {};

		try {
			transaction {
				data[ "matterId" ]        = matterId;
				data[ "status" ]          = "active";
				data[ "createdByUserId" ] = val( arguments.user.id );
				data[ "createdByName" ]   = arguments.user.name;

				made = variables.documents.insert( arguments.firmId, data );

				addVersion( arguments.firmId, arguments.user, made.id, "upload", note, [ kept ] );
				noteOnTimeline( arguments.firmId, arguments.user, matterId, "Document added: #made.title#" );
			}
		} catch ( any e ) {
			variables.store.remove( arguments.firmId, kept.storageKey );
			rethrow;
		}

		return get( arguments.firmId, arguments.user, made.id );
	}

	/**
	 * A new document whose version 1 is a file another module already holds
	 * (an email's attachment). It points at the same stored bytes, as a
	 * restore does. The caller has checked that the file is on this matter.
	 *
	 * @input title, and optionally kind, category, description, note
	 */
	struct function createFromStored(
		required numeric firmId,
		required struct user,
		required numeric matterId,
		required struct input,
		required numeric storedFileId,
		required string originalName
	){
		variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		var data = cleanDocument( arguments.firmId, arguments.user, arguments.input, true, arguments.matterId );
		var note = readNote( arguments.input );
		var file = variables.stored.findInFirm( arguments.firmId, arguments.storedFileId );

		if ( file.isEmpty() || file.scanStatus == "infected" ) {
			throw( type = "Documents.UnusableFile", message = "That file failed the malware scan and cannot be used." );
		}

		var made = {};

		transaction {
			data[ "matterId" ]        = arguments.matterId;
			data[ "status" ]          = "active";
			data[ "createdByUserId" ] = val( arguments.user.id );
			data[ "createdByName" ]   = arguments.user.name;

			made = variables.documents.insert( arguments.firmId, data );

			var version = variables.versions.insert( arguments.firmId, {
				"documentId"      : made.id,
				"versionNumber"   : variables.documents.takeNextVersionNumber( arguments.firmId, made.id ),
				"source"          : "upload",
				"note"            : note,
				"sha256"          : file.sha256,
				"createdByUserId" : val( arguments.user.id ),
				"createdByName"   : arguments.user.name
			} );

			variables.files.insert( arguments.firmId, {
				"documentVersionId" : version.id,
				"storedFileId"      : file.id,
				"role"              : "original",
				"originalName"      : arguments.originalName
			} );
			noteOnTimeline( arguments.firmId, arguments.user, arguments.matterId, "Document added: #made.title#" );
		}

		return get( arguments.firmId, arguments.user, made.id );
	}

	/** A new version of a document from an upload. @input note? */
	struct function uploadVersion(
		required numeric firmId,
		required struct user,
		required numeric documentId,
		required struct input,
		required struct upload
	){
		var found = requireWritable( arguments.firmId, arguments.user, arguments.documentId );
		var note  = readNote( arguments.input );
		var kept  = accept( arguments.firmId, arguments.upload );

		try {
			transaction {
				var number = addVersion( arguments.firmId, arguments.user, found.id, "upload", note, [ kept ] );

				noteOnTimeline( arguments.firmId, arguments.user, found.matterId, "New version #number# of #found.title#" );
			}
		} catch ( any e ) {
			variables.store.remove( arguments.firmId, kept.storageKey );
			rethrow;
		}

		return get( arguments.firmId, arguments.user, found.id );
	}

	/**
	 * Make an earlier version current again, as a new version that is a copy
	 * of it. The earlier version, and everything since, is kept.
	 *
	 * @input versionId, note?
	 */
	struct function restore( required numeric firmId, required struct user, required numeric documentId, required struct input ){
		var found  = requireWritable( arguments.firmId, arguments.user, arguments.documentId );
		var source = requireVersionOf( arguments.firmId, found.id, readRequiredId( arguments.input, "versionId" ) );
		var note   = readNote( arguments.input );

		if ( source.versionNumber == found.latestVersionNumber ) {
			throw( type = variables.STATE, message = "That is already the latest version.", extendedInfo = "versionId" );
		}

		transaction {
			var number = variables.documents.takeNextVersionNumber( arguments.firmId, found.id );

			var made = variables.versions.insert( arguments.firmId, {
				"documentId"            : found.id,
				"versionNumber"         : number,
				"source"                : "restored",
				"restoredFromVersionId" : source.id,
				"note"                  : len( note ) ? note : "Restored from version #source.versionNumber#",
				"sha256"                : source.sha256,
				"createdByUserId"       : val( arguments.user.id ),
				"createdByName"         : arguments.user.name
			} );

			// The same stored bytes: a restore copies the record, not the file.
			for ( var file in variables.files.forVersion( arguments.firmId, source.id ) ) {
				variables.files.insert( arguments.firmId, {
					"documentVersionId" : made.id,
					"storedFileId"      : file.storedFileId,
					"role"              : file.role,
					"originalName"      : file.originalName
				} );
			}

			noteOnTimeline( arguments.firmId, arguments.user, found.matterId, "Version #source.versionNumber# of #found.title# restored as version #number#" );
		}

		return get( arguments.firmId, arguments.user, found.id );
	}

	/**
	 * Approve one exact version.
	 *
	 * @input versionId, sha256 (of the original the approver reviewed), note?
	 * @throws Documents.InvalidApproval, Documents.ApprovalExists
	 */
	struct function approve( required numeric firmId, required struct user, required numeric documentId, required struct input ){
		var found   = requireDocument( arguments.firmId, arguments.user, arguments.documentId );
		var version = requireVersionOf( arguments.firmId, found.id, readRequiredId( arguments.input, "versionId" ) );
		var given   = lCase( reader.readText( reader.valueOf( arguments.input, "sha256" ), "sha256", 64, "Documents.InvalidApproval", true ) );
		var note    = reader.readText( reader.valueOf( arguments.input, "note" ), "note", 1000, "Documents.InvalidApproval" );

		if ( len( version.approvedAt ) ) {
			throw( type = "Documents.ApprovalExists", message = "Version #version.versionNumber# is already approved." );
		}

		// Nobody approves their own work. A version with no recorded author
		// (its user since removed) cannot be told apart from the approver's own:
		// refused, so this fails closed.
		if ( !len( version.createdByUserId ) || version.createdByUserId == val( arguments.user.id ) ) {
			throw(
				type         = "Documents.InvalidApproval",
				message      = "A version must be approved by someone other than the person who made it.",
				extendedInfo = "versionId"
			);
		}

		// A restore copies bytes forward under the restorer's name, so the
		// same bytes made by the approver in any version also count as theirs.
		for ( var other in variables.versions.forDocument( arguments.firmId, found.id ) ) {
			if ( other.sha256 == version.sha256 && ( !len( other.createdByUserId ) || other.createdByUserId == val( arguments.user.id ) ) ) {
				throw(
					type         = "Documents.InvalidApproval",
					message      = "A version must be approved by someone other than the person who made it.",
					extendedInfo = "versionId"
				);
			}
		}

		if ( given != version.sha256 ) {
			throw(
				type         = "Documents.InvalidApproval",
				message      = "That is not the version on file: it has changed since you reviewed it. Reload it and review it again.",
				extendedInfo = "sha256"
			);
		}

		var original = originalOf( arguments.firmId, version.id );

		if ( original.isEmpty() ) {
			throw( type = "Documents.InvalidApproval", message = "That version has no file to approve.", extendedInfo = "versionId" );
		}

		if ( original.stored.scanStatus == "infected" ) {
			throw( type = "Documents.InvalidApproval", message = "That file failed the malware scan.", extendedInfo = "versionId" );
		}

		// The bytes on disk must still be the bytes recorded.
		var path = variables.store.pathOf( arguments.firmId, original.stored.storageKey );

		if ( !fileExists( path ) || variables.store.hashFile( path ) != version.sha256 ) {
			throw(
				type         = "Documents.InvalidApproval",
				message      = "The stored file does not match its record, so it cannot be approved. Tell your administrator.",
				extendedInfo = "versionId"
			);
		}

		transaction {
			if ( !variables.versions.approve( arguments.firmId, version.id, val( arguments.user.id ), arguments.user.name, version.sha256, note ) ) {
				throw( type = "Documents.ApprovalExists", message = "Version #version.versionNumber# is already approved." );
			}

			noteOnTimeline( arguments.firmId, arguments.user, found.matterId, "Version #version.versionNumber# of #found.title# approved" );
		}

		return get( arguments.firmId, arguments.user, found.id );
	}

	/**
	 * Change a document's details (never its versions).
	 *
	 * @input title, kind, category, description, status, relatedDocumentId (any of them)
	 */
	struct function update(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var found = requireDocument( arguments.firmId, arguments.user, arguments.id );

		variables.documents.updateInFirm(
			arguments.firmId,
			found.id,
			arguments.version,
			cleanDocument( arguments.firmId, arguments.user, arguments.input, false, found.matterId, found.id )
		);

		return get( arguments.firmId, arguments.user, found.id );
	}

	/**
	 * The file behind a download, once the firm, the matter's walls and the
	 * malware scan allow it.
	 *
	 * @return { path, name, mimeType }, or {} when not there or not visible
	 * @throws Documents.UnusableFile when the scan does not allow it
	 */
	struct function openFile( required numeric firmId, required struct user, required numeric fileId ){
		var link = variables.files.findInFirm( arguments.firmId, arguments.fileId );

		if ( link.isEmpty() ) {
			return {};
		}

		var version = variables.versions.findInFirm( arguments.firmId, link.documentVersionId );
		var found   = version.isEmpty() ? {} : variables.documents.findInFirm( arguments.firmId, version.documentId );

		if ( found.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, found.matterId ) ) {
			return {};
		}

		return openStored( arguments.firmId, link.storedFileId, link.originalName );
	}

	/**
	 * A stored file ready to send, once the malware scan allows it. The caller
	 * has already checked that the user may see the record it belongs to.
	 *
	 * @return { path, name, mimeType, extension }, or {} when not there
	 * @throws Documents.UnusableFile when the scan does not allow it
	 */
	struct function openStored( required numeric firmId, required numeric storedFileId, required string name ){
		var file = variables.stored.findInFirm( arguments.firmId, arguments.storedFileId );

		if ( file.isEmpty() ) {
			return {};
		}

		if ( file.scanStatus == "infected" ) {
			throw( type = "Documents.UnusableFile", message = "That file failed the malware scan and cannot be downloaded." );
		}

		if ( !variables.scanner.mayServe( file.scanStatus ) ) {
			throw( type = "Documents.UnusableFile", message = "That file has not passed the malware scan yet, so it cannot be downloaded." );
		}

		var path = variables.store.pathOf( arguments.firmId, file.storageKey );

		if ( !fileExists( path ) ) {
			throw( type = "Documents.UnusableFile", message = "That file is missing from storage. Tell your administrator." );
		}

		return { "path" : path, "name" : arguments.name, "mimeType" : file.mimeType, "extension" : file.extension };
	}

	/* ========================================================== rescans */

	/**
	 * Scan one file again: one stored while the scanner was missing or down.
	 * Only a file still waiting may be rescanned; an infected one never is, so
	 * trying again can never clear it.
	 *
	 * @fileId a version file's id, as for a download
	 * @return { storedFileId, before, after }, each { scanStatus, scanDetail, scannedAt }; {} when not there or not visible
	 * @throws Documents.UnusableFile    for a file that is infected or already clean
	 * @throws Documents.Stale           when another rescan recorded a result first
	 * @throws Documents.UnusableScanner when no scanner is set up
	 */
	struct function rescanFile( required numeric firmId, required struct user, required numeric fileId ){
		var link = variables.files.findInFirm( arguments.firmId, arguments.fileId );

		if ( link.isEmpty() ) {
			return {};
		}

		var version = variables.versions.findInFirm( arguments.firmId, link.documentVersionId );
		var found   = version.isEmpty() ? {} : variables.documents.findInFirm( arguments.firmId, version.documentId );

		if ( found.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, found.matterId ) ) {
			return {};
		}

		var file = variables.stored.findInFirm( arguments.firmId, link.storedFileId );

		if ( file.isEmpty() ) {
			return {};
		}

		if ( file.scanStatus == "infected" ) {
			throw( type = "Documents.UnusableFile", message = "That file failed the malware scan. It is never scanned again." );
		}

		if ( !variables.WAITING.contains( file.scanStatus ) ) {
			throw( type = "Documents.UnusableFile", message = "That file has already passed the malware scan." );
		}

		if ( !variables.scanner.isConfigured() ) {
			throw( type = "Documents.UnusableScanner", message = "No malware scanner is set up on the server, so nothing can be scanned. Tell whoever runs the server." );
		}

		var change = rescanStored( arguments.firmId, file );

		if ( change.isEmpty() ) {
			throw( type = "Documents.Stale", message = "That file was scanned by someone else just now. Reload it to see the result." );
		}

		return change;
	}

	/**
	 * Scan again a batch of the firm's files that are waiting for a scan, in id
	 * order after `afterId`. A batch keeps one request short; the caller asks
	 * again with `nextAfterId` until `done`. A file that fails again is not
	 * picked up again in the same run, because the next batch starts after it.
	 *
	 * @audit  ApiHandler.auditor( prc ): each file's change is logged as it is
	 *         recorded, so a batch cut short leaves no unlogged change
	 * @return { clean, infected, failed, nextAfterId, done }
	 * @throws Documents.UnusableScanner when the scanner is not set up or not answering
	 */
	struct function rescanWaiting( required numeric firmId, required any audit, numeric afterId = 0, numeric limit = 25 ){
		var health = variables.scanner.health();

		if ( health == "not_configured" ) {
			throw( type = "Documents.UnusableScanner", message = "No malware scanner is set up on the server, so nothing can be scanned. Tell whoever runs the server." );
		}

		if ( health != "ok" ) {
			throw( type = "Documents.UnusableScanner", message = "The malware scanner is not answering, so scanning again would fail. Tell whoever runs the server, and try again once it answers." );
		}

		var batch  = variables.stored.waitingForFirm( arguments.firmId, variables.WAITING, arguments.afterId, arguments.limit );
		var result = { "clean" : 0, "infected" : 0, "failed" : 0, "nextAfterId" : arguments.afterId, "done" : batch.len() < arguments.limit };
		var logChange = arguments.audit;

		for ( var file in batch ) {
			var change = rescanStored( arguments.firmId, file );

			result.nextAfterId = file.id;

			if ( change.isEmpty() ) {
				continue;
			}

			logChange( "update", "stored_file", change.storedFileId, change.before, change.after );

			switch ( change.after.scanStatus ) {
				case "clean":    result.clean++;    break;
				case "infected": result.infected++; break;
				default:         result.failed++;
			}
		}

		return result;
	}

	numeric function countWaiting( required numeric firmId ){
		return variables.stored.countWaiting( arguments.firmId, variables.WAITING );
	}

	/**
	 * The firm's stored files a firm export may carry, as `{ path, entry }`
	 * with `entry` the storage key the tables refer to. Only files a download
	 * would serve: an export must not hand out what failed, or skipped, the scan.
	 */
	array function exportableFiles( required numeric firmId ){
		var out = [];

		for ( var file in variables.stored.listForFirm( arguments.firmId ) ) {
			if ( variables.scanner.mayServe( file.scanStatus ) ) {
				out.append( { "path" : variables.store.pathOf( arguments.firmId, file.storageKey ), "entry" : file.storageKey } );
			}
		}

		return out;
	}

	/* =================================================== for generation */

	/**
	 * Store and scan generated files, before any transaction is opened (a
	 * scan can take a while). The caller passes the result to
	 * `recordGenerated`, or to `discard` if it does not.
	 *
	 * @outputs [ { bytes, extension, mimeType, role, name } ], the original first
	 * @throws Documents.UnusableFile when the scan finds something
	 */
	array function storeGenerated( required numeric firmId, required array outputs ){
		var kept = [];

		for ( var output in arguments.outputs ) {
			var put  = variables.store.put( arguments.firmId, output.bytes, output.extension );
			var scan = variables.scanner.scan( variables.store.pathOf( arguments.firmId, put.storageKey ) );

			put[ "extension" ]    = output.extension;
			put[ "mimeType" ]     = output.mimeType;
			put[ "role" ]         = output.role;
			put[ "originalName" ] = output.name;
			put[ "scanStatus" ]   = scan.status;
			put[ "scanDetail" ]   = scan.detail;
			kept.append( put );

			if ( scan.status == "infected" ) {
				discard( arguments.firmId, kept );
				throw( type = "Documents.UnusableFile", message = "The generated file failed the malware scan and was not kept." );
			}
		}

		return kept;
	}

	/**
	 * Record stored generated files as a new version: of `documentId` when
	 * given, otherwise of a new document. Call inside the caller's
	 * transaction; the caller has checked the matter.
	 *
	 * @kept   as returned by `storeGenerated`
	 * @return { documentId, versionId, versionNumber }
	 */
	struct function recordGenerated(
		required numeric firmId,
		required struct user,
		required numeric matterId,
		required numeric documentId,
		required struct details,
		required array kept,
		string note = ""
	){
		var targetId = arguments.documentId;

		if ( targetId == 0 ) {
			var data = duplicate( arguments.details );

			data[ "matterId" ]        = arguments.matterId;
			data[ "status" ]          = "active";
			data[ "createdByUserId" ] = val( arguments.user.id );
			data[ "createdByName" ]   = arguments.user.name;
			targetId = variables.documents.insert( arguments.firmId, data ).id;
		}

		var number  = addVersion( arguments.firmId, arguments.user, targetId, "generated", arguments.note, arguments.kept );
		var history = variables.versions.forDocument( arguments.firmId, targetId );

		return { "documentId" : targetId, "versionId" : history[ history.len() ].id, "versionNumber" : number };
	}

	/** Remove stored files whose rows were never written, or were rolled back. */
	function discard( required numeric firmId, required array kept ){
		for ( var one in arguments.kept ) {
			variables.store.remove( arguments.firmId, one.storageKey );
		}

		return this;
	}

	/** A document the user may add a version to, for generation. */
	struct function requireWritableDocument( required numeric firmId, required struct user, required numeric id ){
		return requireWritable( arguments.firmId, arguments.user, arguments.id );
	}

	/** Clean a new document's details, for generation. */
	struct function cleanNewDocument( required numeric firmId, required struct user, required struct input, required numeric matterId ){
		return cleanDocument( arguments.firmId, arguments.user, arguments.input, true, arguments.matterId );
	}

	/* =========================================================== helpers */

	/**
	 * Check, scan and store a staged upload. The staged file is gone after,
	 * whatever happens.
	 *
	 * @return { storageKey, sha256, sizeBytes, extension, mimeType, role, originalName, scanStatus, scanDetail }
	 */
	private struct function accept( required numeric firmId, required struct upload ){
		var staged = arguments.upload.path;

		try {
			var extension = variables.policy.check( staged, arguments.upload.clientFile );
			var scan      = variables.scanner.scan( staged );

			if ( scan.status == "infected" ) {
				throw( type = "Documents.UnusableFile", message = "That file failed the malware scan and was not kept." );
			}

			var put = variables.store.put( arguments.firmId, staged, extension );

			put[ "extension" ]    = extension;
			put[ "mimeType" ]     = variables.policy.mimeOf( extension );
			put[ "role" ]         = "original";
			put[ "originalName" ] = variables.policy.cleanName( arguments.upload.clientFile );
			put[ "scanStatus" ]   = scan.status;
			put[ "scanDetail" ]   = scan.detail;

			return put;
		} finally {
			if ( fileExists( staged ) ) {
				fileDelete( staged );
			}
		}
	}

	/**
	 * Add the next version of a document with its stored files. Call inside a
	 * transaction.
	 *
	 * @kept as returned by `accept`, the original first
	 * @return the new version number
	 */
	private numeric function addVersion(
		required numeric firmId,
		required struct user,
		required numeric documentId,
		required string source,
		required string note,
		required array kept
	){
		var number = variables.documents.takeNextVersionNumber( arguments.firmId, arguments.documentId );

		if ( number == 0 ) {
			throw( type = "Documents.NotFound", message = "No such document." );
		}

		var made = variables.versions.insert( arguments.firmId, {
			"documentId"      : arguments.documentId,
			"versionNumber"   : number,
			"source"          : arguments.source,
			"note"            : arguments.note,
			"sha256"          : arguments.kept[ 1 ].sha256,
			"createdByUserId" : val( arguments.user.id ),
			"createdByName"   : arguments.user.name
		} );

		for ( var one in arguments.kept ) {
			var file = variables.stored.insert( arguments.firmId, {
				"storageKey" : one.storageKey,
				"sha256"     : one.sha256,
				"sizeBytes"  : one.sizeBytes,
				"mimeType"   : one.mimeType,
				"extension"  : one.extension,
				"scanStatus" : one.scanStatus,
				"scanDetail" : one.scanDetail,
				"scannedAt"  : one.scanStatus == "not_scanned" ? "" : dateTimeFormat( now(), "yyyy-mm-dd HH:nn" )
			} );

			variables.files.insert( arguments.firmId, {
				"documentVersionId" : made.id,
				"storedFileId"      : file.id,
				"role"              : one.role,
				"originalName"      : one.originalName
			} );
		}

		return number;
	}

	/** Scan a stored file and record the answer. {} when it changed under us (another rescan got there first). */
	private struct function rescanStored( required numeric firmId, required struct file ){
		// A bad key is recorded as failed rather than thrown, or one row would stop every later batch.
		var path = "";

		try {
			path = variables.store.pathOf( arguments.firmId, arguments.file.storageKey );
		} catch ( any e ) {
			path = "";
		}

		var scan = len( path ) && fileExists( path )
			? variables.scanner.scan( path )
			: { "status" : "failed", "detail" : "The file is missing from storage." };

		if ( !variables.stored.recordRescan( arguments.firmId, arguments.file.id, variables.WAITING, scan.status, scan.detail ) ) {
			return {};
		}

		var after = variables.stored.findInFirm( arguments.firmId, arguments.file.id );

		return {
			"storedFileId" : arguments.file.id,
			"before"       : scanOf( arguments.file ),
			"after"        : scanOf( after )
		};
	}

	private struct function scanOf( required struct file ){
		return { "scanStatus" : arguments.file.scanStatus, "scanDetail" : arguments.file.scanDetail, "scannedAt" : arguments.file.scannedAt };
	}

	/** @throws Documents.NotFound for a document not there or not visible */
	private struct function requireDocument( required numeric firmId, required struct user, required numeric id ){
		var found = variables.documents.findInFirm( arguments.firmId, arguments.id );

		if ( found.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, found.matterId ) ) {
			throw( type = "Documents.NotFound", message = "No such document." );
		}

		return found;
	}

	/** A visible document that is not archived. */
	private struct function requireWritable( required numeric firmId, required struct user, required numeric id ){
		var found = requireDocument( arguments.firmId, arguments.user, arguments.id );

		if ( found.status == "archived" ) {
			throw( type = variables.STATE, message = "This document is archived. Make it active again to add a version." );
		}

		return found;
	}

	/** @throws Documents.InvalidDocument for a version of another document */
	private struct function requireVersionOf( required numeric firmId, required numeric documentId, required numeric versionId ){
		var version = variables.versions.findInFirm( arguments.firmId, arguments.versionId );

		if ( version.isEmpty() || version.documentId != arguments.documentId ) {
			throw( type = variables.ERROR, message = "That is not a version of this document.", extendedInfo = "versionId" );
		}

		return version;
	}

	/** The version's files, each with what the stored file says about it. */
	private array function filesOf( required numeric firmId, required numeric versionId ){
		var shown = [];

		for ( var link in variables.files.forVersion( arguments.firmId, arguments.versionId ) ) {
			var file = variables.stored.findInFirm( arguments.firmId, link.storedFileId );

			shown.append( {
				"id"           : link.id,
				"role"         : link.role,
				"originalName" : link.originalName,
				"sizeBytes"    : file.isEmpty() ? 0 : file.sizeBytes,
				"mimeType"     : file.isEmpty() ? "" : file.mimeType,
				"extension"    : file.isEmpty() ? "" : file.extension,
				"sha256"       : file.isEmpty() ? "" : file.sha256,
				"scanStatus"   : file.isEmpty() ? "failed" : file.scanStatus,
				"scanDetail"   : file.isEmpty() ? "" : file.scanDetail
			} );
		}

		return shown;
	}

	/** { link, stored } of a version's original, or {}. */
	private struct function originalOf( required numeric firmId, required numeric versionId ){
		for ( var link in variables.files.forVersion( arguments.firmId, arguments.versionId ) ) {
			if ( link.role == "original" ) {
				var file = variables.stored.findInFirm( arguments.firmId, link.storedFileId );

				return file.isEmpty() ? {} : { "link" : link, "stored" : file };
			}
		}

		return {};
	}

	private struct function summary( required struct version ){
		return {
			"id"            : arguments.version.id,
			"versionNumber" : arguments.version.versionNumber,
			"source"        : arguments.version.source,
			"createdAt"     : arguments.version.createdAt,
			"createdByName" : arguments.version.createdByName,
			"approved"      : len( arguments.version.approvedAt ) > 0
		};
	}

	/** The highest-numbered approved version, as a summary, or {}. */
	private struct function approvedIn( required array history ){
		var best = {};

		for ( var version in arguments.history ) {
			if ( len( version.approvedAt ) && ( best.isEmpty() || version.versionNumber > best.versionNumber ) ) {
				best = summary( version );
				best[ "approvedAt" ]     = version.approvedAt;
				best[ "approvedByName" ] = version.approvedByName;
				best[ "sha256" ]         = version.approvedSha256;
			}
		}

		return best;
	}

	/** The related document's headline, if it is there and visible. */
	private struct function relatedOf( required numeric firmId, required struct user, required struct found ){
		if ( !len( arguments.found.relatedDocumentId ) ) {
			return {};
		}

		var related = variables.documents.findInFirm( arguments.firmId, arguments.found.relatedDocumentId );

		if ( related.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, related.matterId ) ) {
			return {};
		}

		return { "id" : related.id, "title" : related.title, "kind" : related.kind, "matterId" : related.matterId };
	}

	/**
	 * @isCreate   title is required, and kind defaults to draft
	 * @selfId     the document being changed, which cannot be its own related document
	 */
	private struct function cleanDocument(
		required numeric firmId,
		required struct user,
		required struct input,
		required boolean isCreate,
		required numeric matterId,
		numeric selfId = 0
	){
		var data = {};

		if ( arguments.isCreate || structKeyExists( arguments.input, "title" ) ) {
			data[ "title" ] = reader.readText( reader.valueOf( arguments.input, "title" ), "title", 255, variables.ERROR, true );
		}

		if ( structKeyExists( arguments.input, "kind" ) && len( trim( reader.valueOf( arguments.input, "kind" ) ) ) ) {
			data[ "kind" ] = reader.readChoice( reader.valueOf( arguments.input, "kind" ), variables.KINDS, "kind", variables.ERROR );
		} else if ( arguments.isCreate ) {
			data[ "kind" ] = "draft";
		}

		if ( !arguments.isCreate && structKeyExists( arguments.input, "status" ) ) {
			data[ "status" ] = reader.readChoice( reader.valueOf( arguments.input, "status" ), variables.STATUSES, "status", variables.ERROR );
		}

		for ( var field in [ { key : "category", max : 100 }, { key : "description", max : 1000 } ] ) {
			if ( structKeyExists( arguments.input, field.key ) ) {
				data[ field.key ] = reader.readText( reader.valueOf( arguments.input, field.key ), field.key, field.max, variables.ERROR );
			}
		}

		if ( structKeyExists( arguments.input, "relatedDocumentId" ) ) {
			var relatedId = reader.readId( reader.valueOf( arguments.input, "relatedDocumentId" ), "relatedDocumentId", variables.ERROR );

			if ( relatedId > 0 ) {
				var related = variables.documents.findInFirm( arguments.firmId, relatedId );

				// The same matter only: a link must not reveal another matter's document.
				if ( related.isEmpty() || related.matterId != arguments.matterId || relatedId == arguments.selfId ) {
					throw( type = variables.ERROR, message = "Choose another document of this matter.", extendedInfo = "relatedDocumentId" );
				}
			}

			data[ "relatedDocumentId" ] = relatedId;
		}

		return data;
	}

	private string function readNote( required struct input ){
		return reader.readText( reader.valueOf( arguments.input, "note" ), "note", 1000, variables.ERROR );
	}

	private numeric function readRequiredId( required struct input, required string field ){
		var id = reader.readId( reader.valueOf( arguments.input, arguments.field ), arguments.field, variables.ERROR );

		if ( id == 0 ) {
			throw( type = variables.ERROR, message = "This field is required.", extendedInfo = arguments.field );
		}

		return id;
	}

	private function noteOnTimeline( required numeric firmId, required struct user, required numeric matterId, required string summary ){
		variables.timeline.add(
			arguments.firmId,
			arguments.matterId,
			"document",
			left( arguments.summary, 255 ),
			"",
			val( arguments.user.id ),
			arguments.user.name
		);
	}

}
