/**
 * Matters (plan B04): opening one from a cleared enquiry, reading it whole,
 * and changing its details, status, stage, parent and custom fields.
 *
 * Clients, participants, team and related matters are MatterPartsService;
 * walls are MatterAccessService, which every read here goes through.
 *
 * **A matter is opened only from an enquiry the firm has accepted**, which
 * needs a lawyer's conflict decision (IntakeService). An accepted enquiry is
 * converted first, so its prospective clients become clients, and those are
 * the matter's clients. The one exception is `bringOver`: a matter the firm
 * was already acting on before it used LegalCMS, which is marked as such.
 *
 * Every change is written to the matter's timeline.
 */
component singleton {

	property name="matters"      inject="MatterRepository@matters";
	property name="parts"        inject="MatterPartsRepository@matters";
	property name="timeline"     inject="MatterEventRepository@matters";
	property name="walls"        inject="MatterAccessService@matters";
	property name="access"       inject="MatterAccessRepository@matters";
	property name="stages"       inject="MatterStageRepository@matters";
	property name="groups"       inject="MatterGroupRepository@matters";
	property name="fieldRecords" inject="CustomFieldRepository@matters";
	property name="values"       inject="CustomValueRepository@matters";
	property name="intake"       inject="IntakeService@clients";
	property name="setupService" inject="SetupService@setup";
	property name="areas"        inject="PracticeAreaRepository@setup";
	property name="matterTypes"  inject="MatterTypeRepository@setup";
	property name="subtypes"     inject="MatterSubtypeRepository@setup";
	property name="staffRecords" inject="StaffRepository@core";
	property name="reader"       inject="ValueReader@clients";

	variables.ERROR       = "Matters.InvalidMatter";
	variables.STATUS_LIST = [ "open", "on_hold", "closed" ];

	/* ---------------------------------------------------------------- reads */

	numeric function count( required numeric firmId, required struct user, struct filters = {} ){
		return variables.matters.countSearch( arguments.firmId, val( arguments.user.id ), cleanFilters( arguments.filters ) );
	}

	array function list(
		required numeric firmId,
		required struct user,
		struct filters = {},
		numeric limit  = 25,
		numeric offset = 0
	){
		return variables.matters.search(
			arguments.firmId,
			val( arguments.user.id ),
			cleanFilters( arguments.filters ),
			arguments.limit,
			arguments.offset
		);
	}

	/**
	 * How many matters are open, on hold and closed, of those `list` shows this user.
	 *
	 * @by lawyer, type, area or stage
	 */
	array function countByStatus( required numeric firmId, required struct user, required string by ){
		return variables.matters.countByStatus( arguments.firmId, val( arguments.user.id ), arguments.by );
	}

	/**
	 * The whole matter, as this user may see it: clients, participants,
	 * team, parent and children, related matters, custom fields and the
	 * latest timeline entries. Linked matters behind a wall are left out.
	 *
	 * @return {} when there is no such matter or the user is walled out
	 */
	struct function get( required numeric firmId, required struct user, required numeric id ){
		if ( !variables.walls.canSee( arguments.firmId, arguments.user, arguments.id ) ) {
			return {};
		}

		var record = variables.matters.findInFirm( arguments.firmId, arguments.id );

		if ( record.isEmpty() ) {
			return {};
		}

		var viewerId     = val( arguments.user.id );
		var relatedLinks = variables.parts.relatedFor( arguments.firmId, record.id );
		var linkedIds    = variables.matters.childIdsOf( arguments.firmId, record.id );

		for ( var link in relatedLinks ) {
			linkedIds.append( link.matterId );
		}

		if ( len( record.parentMatterId ) ) {
			linkedIds.append( record.parentMatterId );
		}

		var visible   = variables.matters.visibleIds( arguments.firmId, viewerId, linkedIds );
		var headlines = variables.matters.headlines( arguments.firmId, visible );

		record[ "parent" ] = {};

		if ( len( record.parentMatterId ) ) {
			if ( structKeyExists( headlines, toString( record.parentMatterId ) ) ) {
				record.parent = headlines[ toString( record.parentMatterId ) ];
			} else {
				// Behind a wall: not even its id is shown.
				record.parentMatterId = "";
			}
		}
		record[ "children" ] = [];

		for ( var childId in variables.matters.childIdsOf( arguments.firmId, record.id ) ) {
			if ( structKeyExists( headlines, toString( childId ) ) ) {
				record.children.append( headlines[ toString( childId ) ] );
			}
		}

		record[ "related" ] = [];

		for ( var related in relatedLinks ) {
			if ( structKeyExists( headlines, toString( related.matterId ) ) ) {
				var shown = duplicate( headlines[ toString( related.matterId ) ] );

				shown[ "linkId" ] = related.id;
				shown[ "note" ]   = related.note;
				record.related.append( shown );
			}
		}

		record[ "clients" ]      = variables.parts.clientsFor( arguments.firmId, record.id );
		record[ "participants" ] = variables.parts.participantsFor( arguments.firmId, record.id );
		record[ "team" ]         = variables.parts.teamFor( arguments.firmId, record.id );
		record[ "customFields" ] = customFieldsFor( arguments.firmId, record );
		record[ "stageName" ]    = nameOf( variables.stages, arguments.firmId, record.stageId );
		record[ "typeName" ]     = nameOf( variables.matterTypes, arguments.firmId, record.matterTypeId );
		record[ "areaName" ]     = nameOf( variables.areas, arguments.firmId, record.practiceAreaId );
		record[ "groupName" ]    = nameOf( variables.groups, arguments.firmId, record.matterGroupId );
		record[ "timeline" ]     = variables.timeline.listFor( arguments.firmId, record.id, 20 );

		return record;
	}

	/* --------------------------------------------------------------- writes */

	/**
	 * Open a matter from an accepted (or already converted) enquiry.
	 *
	 * @input enquiryId, title, and optionally description, practiceAreaId,
	 *        matterTypeId, matterSubtypeId, jurisdictionId, stageId,
	 *        parentMatterId, matterGroupId, responsibleStaffId, openedOn,
	 *        restricted (only when `mayRestrict`), customFields { key: value }
	 * @user  `{ id, name }`
	 * @throws Matters.InvalidMatter, Matters.InvalidEnquiry
	 */
	struct function open(
		required numeric firmId,
		required struct user,
		required struct input,
		boolean mayRestrict = false
	){
		var enquiryId = reader.readId( reader.valueOf( arguments.input, "enquiryId" ), "enquiryId", variables.ERROR );
		var enquiry   = enquiryId > 0 ? variables.intake.get( arguments.firmId, enquiryId ) : {};

		if ( enquiry.isEmpty() ) {
			throw( type = variables.ERROR, message = "Choose an enquiry of this firm.", extendedInfo = "enquiryId" );
		}

		if ( ![ "accepted", "converted" ].find( enquiry.status ) ) {
			throw(
				type         = "Matters.InvalidEnquiry",
				message      = "A matter is opened from an accepted enquiry, after its conflict check is cleared. This enquiry is #enquiry.status#.",
				extendedInfo = "enquiryId"
			);
		}

		// Defaults from the enquiry, overridden by what was sent.
		var given = duplicate( arguments.input );

		for ( var key in [ "practiceAreaId", "matterTypeId" ] ) {
			if ( !structKeyExists( given, key ) && len( enquiry[ key ] ) ) {
				given[ key ] = enquiry[ key ];
			}
		}

		if ( !structKeyExists( given, "responsibleStaffId" ) && len( enquiry.assignedStaffId ) ) {
			given[ "responsibleStaffId" ] = enquiry.assignedStaffId;
		}

		var data = cleanFields( arguments.firmId, arguments.user, given, true, {} );

		if ( !len( data.title ) ) {
			throw( type = variables.ERROR, message = "This field is required.", extendedInfo = "title" );
		}

		var restricted   = arguments.mayRestrict && isBoolean( reader.valueOf( given, "restricted", false ) ) && reader.valueOf( given, "restricted", false );
		var customInput  = reader.valueOf( given, "customFields", {} );
		var newId        = 0;

		transaction {
			if ( enquiry.status == "accepted" ) {
				enquiry = variables.intake.convert( arguments.firmId, enquiry.id );
			}

			var clientIds = [];

			for ( var party in enquiry.parties ) {
				if ( party.role == "prospective_client" && len( party.clientId ) && !clientIds.find( party.clientId ) ) {
					clientIds.append( party.clientId );
				}
			}

			if ( clientIds.isEmpty() ) {
				throw( type = "Matters.InvalidEnquiry", message = "The enquiry has no clients to open a matter for.", extendedInfo = "enquiryId" );
			}

			data[ "matterNumber" ] = variables.setupService.nextNumber( arguments.firmId, "matter" );
			data[ "status" ]       = "open";
			data[ "enquiryId" ]    = enquiry.id;
			data[ "restricted" ]   = restricted;

			if ( !len( reader.valueOf( data, "openedOn" ) ) ) {
				data[ "openedOn" ] = dateFormat( now(), "yyyy-mm-dd" );
			}

			newId = variables.matters.insert( arguments.firmId, data ).id;

			for ( var n = 1; n <= clientIds.len(); n++ ) {
				variables.parts.addClient( arguments.firmId, newId, clientIds[ n ], n == 1 );
			}

			if ( val( reader.valueOf( data, "responsibleStaffId", 0 ) ) > 0 ) {
				variables.parts.addTeamMember( arguments.firmId, newId, data.responsibleStaffId, "responsible" );
			}

			if ( restricted ) {
				variables.access.put( arguments.firmId, newId, val( arguments.user.id ), "allow", "Opened the matter", arguments.user.name );
			}

			saveCustomFields( arguments.firmId, variables.matters.findInFirm( arguments.firmId, newId ), customInput, true );

			variables.timeline.add(
				arguments.firmId,
				newId,
				"opened",
				"Matter #data.matterNumber# opened from the enquiry of #left( enquiry.receivedAt, 10 )#",
				"",
				val( arguments.user.id ),
				arguments.user.name
			);
		}

		return get( arguments.firmId, arguments.user, newId );
	}

	/**
	 * Record a matter the firm was already acting on before it used LegalCMS.
	 *
	 * There is no enquiry and so no conflict check here. The matter says so for
	 * good (`origin` is `import`, and the first line of its timeline). For an
	 * import only: no endpoint reaches this but the import's own, which needs
	 * its own permission and the person's word that the firm already acts.
	 *
	 * Custom fields the firm requires are left empty, for staff to fill in.
	 *
	 * @input matterNumber ("" for the next one), title, description,
	 *        matterTypeId, responsibleStaffId, openedOn, status ("open" or
	 *        "on_hold"), restricted, clientIds (the first is primary),
	 *        otherSideIds (contacts)
	 * @user  `{ id, name }`
	 * @return the matter's own row
	 */
	struct function bringOver( required numeric firmId, required struct user, required struct input ){
		var data = cleanFields(
			arguments.firmId,
			arguments.user,
			{
				"title"              : arguments.input.title,
				"description"        : arguments.input.description,
				"matterTypeId"       : arguments.input.matterTypeId,
				"responsibleStaffId" : arguments.input.responsibleStaffId,
				"openedOn"           : arguments.input.openedOn
			},
			true,
			{}
		);

		if ( !len( data.openedOn ) ) {
			throw( type = variables.ERROR, message = "This field is required.", extendedInfo = "openedOn" );
		}

		if ( arguments.input.clientIds.isEmpty() ) {
			throw( type = variables.ERROR, message = "A matter must have at least one client.", extendedInfo = "clientId" );
		}

		if ( data.matterTypeId > 0 ) {
			data[ "practiceAreaId" ] = val( variables.matterTypes.findInFirm( arguments.firmId, data.matterTypeId ).practiceAreaId );
		}

		data[ "status" ]     = reader.readChoice( arguments.input.status, [ "open", "on_hold" ], "status", variables.ERROR );
		data[ "restricted" ] = arguments.input.restricted;
		data[ "origin" ]     = "import";

		var record = {};

		transaction {
			data[ "matterNumber" ] = len( arguments.input.matterNumber )
				? arguments.input.matterNumber
				: variables.setupService.nextNumber( arguments.firmId, "matter" );

			record = variables.matters.insert( arguments.firmId, data );

			for ( var n = 1; n <= arguments.input.clientIds.len(); n++ ) {
				variables.parts.addClient( arguments.firmId, record.id, arguments.input.clientIds[ n ], n == 1 );
			}

			for ( var contactId in arguments.input.otherSideIds ) {
				variables.parts.addParticipant( arguments.firmId, record.id, { "contactId" : contactId, "role" : "other_party", "description" : "", "reference" : "" } );
			}

			if ( data.responsibleStaffId > 0 ) {
				variables.parts.addTeamMember( arguments.firmId, record.id, data.responsibleStaffId, "responsible" );
			}

			if ( data.restricted ) {
				variables.access.put( arguments.firmId, record.id, val( arguments.user.id ), "allow", "Imported the matter", arguments.user.name );

				// Or the lawyer running it would be shut out of their own matter.
				var lawyer = data.responsibleStaffId > 0 ? variables.staffRecords.findInFirm( arguments.firmId, data.responsibleStaffId ) : {};

				if ( !lawyer.isEmpty() && val( lawyer.userId ) > 0 && lawyer.userId != arguments.user.id ) {
					variables.access.put( arguments.firmId, record.id, val( lawyer.userId ), "allow", "Responsible for the matter when it was imported", arguments.user.name );
				}
			}

			variables.timeline.add(
				arguments.firmId,
				record.id,
				"opened",
				"Matter #record.matterNumber# imported from the firm's earlier records. No conflict check is recorded here.",
				"",
				val( arguments.user.id ),
				arguments.user.name
			);
		}

		return record;
	}

	/**
	 * Change what is sent. The status moves only between open and on hold:
	 * closing and reopening are ClosureService's, which keeps their checks and
	 * history. Sending the status a matter already has changes nothing.
	 *
	 * @throws Matters.NotFound, Matters.InvalidMatter, Persistence.Stale
	 */
	struct function update(
		required numeric firmId,
		required struct user,
		required numeric id,
		required numeric version,
		required struct input
	){
		var current = variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.id );
		var data    = cleanFields( arguments.firmId, arguments.user, arguments.input, false, current );
		var changes = [];

		if ( structKeyExists( arguments.input, "status" ) ) {
			data[ "status" ] = reader.readChoice( arguments.input.status, variables.STATUS_LIST, "status", variables.ERROR );

			if ( data.status != current.status ) {
				if ( data.status == "closed" || current.status == "closed" ) {
					throw(
						type         = variables.ERROR,
						message      = data.status == "closed"
							? "Close a matter through its closing checks."
							: "This matter is closed. Reopen it, giving a reason.",
						extendedInfo = "status"
					);
				}

				changes.append( { kind : "status", summary : "Status changed from #labelOf( current.status )# to #labelOf( data.status )#" } );
			}
		}

		if ( structKeyExists( data, "stageId" ) && data.stageId != val( current.stageId ) ) {
			var stageShown = data.stageId > 0 ? nameOf( variables.stages, arguments.firmId, data.stageId ) : "(none)";

			changes.append( { kind : "stage", summary : "Stage set to #stageShown#" } );
		}

		var detailKeys = [ "title", "description", "practiceAreaId", "matterTypeId", "matterSubtypeId", "jurisdictionId", "parentMatterId", "matterGroupId", "openedOn" ];
		var detailChanged = false;

		for ( var key in detailKeys ) {
			if ( structKeyExists( data, key ) && toString( data[ key ] ) != toString( current[ key ] ) && !( data[ key ] == 0 && current[ key ] == "" ) ) {
				detailChanged = true;
			}
		}

		var newResponsible = structKeyExists( data, "responsibleStaffId" ) ? data.responsibleStaffId : -1;

		structDelete( data, "responsibleStaffId" );

		transaction {
			variables.matters.updateInFirm( arguments.firmId, current.id, arguments.version, data );

			if ( newResponsible >= 0 && newResponsible != val( current.responsibleStaffId ) ) {
				setResponsible( arguments.firmId, current.id, newResponsible );
				changes.append( { kind : "team", summary : "Responsible person changed" } );
			}

			if ( structKeyExists( arguments.input, "customFields" ) ) {
				if ( saveCustomFields( arguments.firmId, variables.matters.findInFirm( arguments.firmId, current.id ), arguments.input.customFields, false ) ) {
					detailChanged = true;
				}
			}

			if ( detailChanged ) {
				changes.append( { kind : "details", summary : "Details changed" } );
			}

			for ( var change in changes ) {
				variables.timeline.add( arguments.firmId, current.id, change.kind, change.summary, "", val( arguments.user.id ), arguments.user.name );
			}
		}

		return get( arguments.firmId, arguments.user, current.id );
	}

	/**
	 * Make this staff member the responsible person (0 for nobody): they join
	 * the team in that role, and whoever held it stays on as a lawyer.
	 */
	function setResponsible( required numeric firmId, required numeric matterId, required numeric staffId ){
		variables.parts.demoteResponsible( arguments.firmId, arguments.matterId );

		if ( arguments.staffId > 0 ) {
			var onTeam = false;

			for ( var member in variables.parts.teamFor( arguments.firmId, arguments.matterId ) ) {
				if ( member.staffId == arguments.staffId ) {
					variables.parts.setTeamRole( arguments.firmId, member.id, "responsible" );
					onTeam = true;
				}
			}

			if ( !onTeam ) {
				variables.parts.addTeamMember( arguments.firmId, arguments.matterId, arguments.staffId, "responsible" );
			}
		}

		variables.matters.setResponsibleStaff( arguments.firmId, arguments.matterId, arguments.staffId );

		return this;
	}

	/* ----------------------------------------------------------- internals */

	private struct function cleanFilters( required struct filters ){
		var cleaned = { "q" : "", "status" : "", "clientId" : 0, "staffId" : 0 };

		for ( var name in [ "q", "status" ] ) {
			var given = reader.valueOf( arguments.filters, name );
			if ( isSimpleValue( given ) ) {
				cleaned[ name ] = left( trim( given ), 100 );
			}
		}

		for ( var idName in [ "clientId", "staffId" ] ) {
			var idGiven = reader.valueOf( arguments.filters, idName );
			if ( isSimpleValue( idGiven ) && reFind( "^[0-9]{1,18}$", trim( idGiven ) ) ) {
				cleaned[ idName ] = val( idGiven );
			}
		}

		if ( len( cleaned.status ) && !variables.STATUS_LIST.find( cleaned.status ) ) {
			cleaned.status = "none";
		}

		return cleaned;
	}

	/**
	 * The fields sent, checked. Each optional link must be this firm's; a
	 * stage must be firm-wide or for the matter's type; a parent must be
	 * visible and must not make a loop.
	 */
	private struct function cleanFields(
		required numeric firmId,
		required struct user,
		required struct input,
		required boolean isOpen,
		required struct current
	){
		var data  = {};
		var error = variables.ERROR;

		if ( arguments.isOpen || structKeyExists( arguments.input, "title" ) ) {
			data[ "title" ] = reader.readText( reader.valueOf( arguments.input, "title" ), "title", 255, error, true );
		}

		if ( structKeyExists( arguments.input, "description" ) ) {
			data[ "description" ] = reader.readText( arguments.input.description, "description", 20000, error );
		}

		if ( structKeyExists( arguments.input, "openedOn" ) ) {
			data[ "openedOn" ] = reader.readDate( arguments.input.openedOn, "openedOn", error, !arguments.isOpen );
		}

		linkIn( data, arguments.input, "practiceAreaId", variables.areas, arguments.firmId, "Choose a practice area of this firm." );
		linkIn( data, arguments.input, "matterTypeId", variables.matterTypes, arguments.firmId, "Choose a matter type of this firm." );
		linkIn( data, arguments.input, "matterSubtypeId", variables.subtypes, arguments.firmId, "Choose a matter subtype of this firm." );
		linkIn( data, arguments.input, "matterGroupId", variables.groups, arguments.firmId, "Choose a matter group of this firm." );
		linkIn( data, arguments.input, "stageId", variables.stages, arguments.firmId, "Choose a stage of this firm." );
		linkIn( data, arguments.input, "responsibleStaffId", variables.staffRecords, arguments.firmId, "Choose a staff member of this firm." );

		if ( structKeyExists( arguments.input, "jurisdictionId" ) ) {
			var jurisdictionId = reader.readId( arguments.input.jurisdictionId, "jurisdictionId", error );

			if ( jurisdictionId > 0 && !variables.matters.jurisdictionExists( jurisdictionId ) ) {
				throw( type = error, message = "Choose an Australian jurisdiction.", extendedInfo = "jurisdictionId" );
			}

			data[ "jurisdictionId" ] = jurisdictionId;
		}

		// The type the matter will have, for checking its subtype and stage.
		var typeId = structKeyExists( data, "matterTypeId" ) ? data.matterTypeId : val( reader.valueOf( arguments.current, "matterTypeId", 0 ) );

		// A new type drops a subtype or stage of the old one that was not sent.
		if ( typeId != val( reader.valueOf( arguments.current, "matterTypeId", 0 ) ) ) {
			if ( !structKeyExists( data, "matterSubtypeId" ) && val( reader.valueOf( arguments.current, "matterSubtypeId", 0 ) ) > 0 ) {
				var oldSubtype = variables.subtypes.findInFirm( arguments.firmId, arguments.current.matterSubtypeId );
				if ( val( reader.valueOf( oldSubtype, "matterTypeId", 0 ) ) != typeId ) {
					data[ "matterSubtypeId" ] = 0;
				}
			}

			if ( !structKeyExists( data, "stageId" ) && val( reader.valueOf( arguments.current, "stageId", 0 ) ) > 0 ) {
				var oldStage = variables.stages.findInFirm( arguments.firmId, arguments.current.stageId );
				if ( len( reader.valueOf( oldStage, "matterTypeId", "" ) ) && oldStage.matterTypeId != typeId ) {
					data[ "stageId" ] = 0;
				}
			}
		}

		if ( val( reader.valueOf( data, "matterSubtypeId", 0 ) ) > 0 ) {
			var subtype = variables.subtypes.findInFirm( arguments.firmId, data.matterSubtypeId );
			if ( val( subtype.matterTypeId ) != typeId ) {
				throw( type = error, message = "That subtype belongs to another matter type.", extendedInfo = "matterSubtypeId" );
			}
		}

		if ( val( reader.valueOf( data, "stageId", 0 ) ) > 0 ) {
			var stage = variables.stages.findInFirm( arguments.firmId, data.stageId );
			if ( len( stage.matterTypeId ) && stage.matterTypeId != typeId ) {
				throw( type = error, message = "That stage is for another matter type.", extendedInfo = "stageId" );
			}
			if ( !stage.isActive && data.stageId != val( reader.valueOf( arguments.current, "stageId", 0 ) ) ) {
				throw( type = error, message = "That stage is switched off.", extendedInfo = "stageId" );
			}
		}

		if ( structKeyExists( arguments.input, "parentMatterId" ) ) {
			var parentId  = reader.readId( arguments.input.parentMatterId, "parentMatterId", error );
			var oldParent = val( reader.valueOf( arguments.current, "parentMatterId", 0 ) );

			// Moving a matter out from under a parent the user cannot see is refused
			// as if that parent did not exist.
			if ( oldParent > 0 && parentId != oldParent && !variables.walls.canSee( arguments.firmId, arguments.user, oldParent ) ) {
				throw( type = error, message = "Choose a matter of this firm.", extendedInfo = "parentMatterId" );
			}

			if ( parentId > 0 ) {
				if ( !variables.walls.canSee( arguments.firmId, arguments.user, parentId ) ) {
					throw( type = error, message = "Choose a matter of this firm.", extendedInfo = "parentMatterId" );
				}

				if ( !arguments.current.isEmpty() ) {
					if ( parentId == arguments.current.id
						|| variables.matters.ancestorsOf( arguments.firmId, parentId ).find( arguments.current.id ) ) {
						throw(
							type         = "Matters.CircularParent",
							message      = "A matter cannot sit under itself or under one of its own sub-matters.",
							extendedInfo = "parentMatterId"
						);
					}
				}
			}

			data[ "parentMatterId" ] = parentId;
		}

		return data;
	}

	/** Read an optional id that must belong to the firm, into `data`. */
	private function linkIn(
		required struct data,
		required struct input,
		required string field,
		required any repository,
		required numeric firmId,
		required string message
	){
		if ( !structKeyExists( arguments.input, arguments.field ) ) {
			return;
		}

		var linkId = reader.readId( arguments.input[ arguments.field ], arguments.field, variables.ERROR );

		if ( linkId > 0 && arguments.repository.findInFirm( arguments.firmId, linkId ).isEmpty() ) {
			throw( type = variables.ERROR, message = arguments.message, extendedInfo = arguments.field );
		}

		arguments.data[ arguments.field ] = linkId;
	}

	/** The fields that apply to this matter, each with its value. */
	private array function customFieldsFor( required numeric firmId, required struct record ){
		var stored = variables.values.valuesFor( arguments.firmId, arguments.record.id );
		var shown  = [];

		for ( var field in variables.fieldRecords.forMatterType( arguments.firmId, val( arguments.record.matterTypeId ) ) ) {
			shown.append( {
				"fieldId"    : field.id,
				"fieldKey"   : field.fieldKey,
				"label"      : field.label,
				"fieldType"  : field.fieldType,
				"choices"    : isJSON( field.choices ) ? deserializeJSON( field.choices ) : [],
				"isRequired" : field.isRequired,
				"value"      : structKeyExists( stored, toString( field.id ) ) ? stored[ toString( field.id ) ] : ""
			} );
		}

		return shown;
	}

	/**
	 * Store the custom field values sent (`{ fieldKey : value }`), each checked
	 * against its field's type. On opening, required fields must be given.
	 *
	 * @return whether anything changed
	 */
	private boolean function saveCustomFields(
		required numeric firmId,
		required struct record,
		required any given,
		required boolean isOpen
	){
		if ( !isStruct( arguments.given ) ) {
			throw( type = variables.ERROR, message = "Custom fields must be sent as { key : value }.", extendedInfo = "customFields" );
		}

		var stored  = variables.values.valuesFor( arguments.firmId, arguments.record.id );
		var changed = false;

		for ( var field in variables.fieldRecords.forMatterType( arguments.firmId, val( arguments.record.matterTypeId ) ) ) {
			var sent = structKeyExists( arguments.given, field.fieldKey );

			if ( !sent ) {
				if ( arguments.isOpen && field.isRequired ) {
					throw( type = variables.ERROR, message = "#field.label# is required.", extendedInfo = "customFields" );
				}
				continue;
			}

			var cleaned = cleanCustomValue( field, arguments.given[ field.fieldKey ] );
			var before  = structKeyExists( stored, toString( field.id ) ) ? stored[ toString( field.id ) ] : "";

			if ( field.isRequired && !len( cleaned ) ) {
				throw( type = variables.ERROR, message = "#field.label# is required.", extendedInfo = "customFields" );
			}

			if ( compare( cleaned, before ) != 0 ) {
				variables.values.put( arguments.firmId, arguments.record.id, field.id, cleaned );
				changed = true;
			}
		}

		return changed;
	}

	private string function cleanCustomValue( required struct field, required any given ){
		var error = variables.ERROR;

		if ( isNull( arguments.given ) || !isSimpleValue( arguments.given ) ) {
			throw( type = error, message = "#arguments.field.label# must be a single value.", extendedInfo = "customFields" );
		}

		var text = trim( arguments.given );

		if ( !len( text ) ) {
			return "";
		}

		switch ( arguments.field.fieldType ) {
			case "number":
				if ( !reFind( "^-?[0-9]{1,15}(\.[0-9]{1,6})?$", text ) ) {
					throw( type = error, message = "#arguments.field.label# must be a number.", extendedInfo = "customFields" );
				}
				return text;
			case "date":
				return reader.readDate( text, "customFields", error );
			case "yes_no":
				if ( !isBoolean( text ) ) {
					throw( type = error, message = "#arguments.field.label# must be yes or no.", extendedInfo = "customFields" );
				}
				return text ? "yes" : "no";
			case "choice":
				var choiceList = isJSON( arguments.field.choices ) ? deserializeJSON( arguments.field.choices ) : [];
				if ( !choiceList.find( text ) ) {
					throw( type = error, message = "#arguments.field.label# must be one of #choiceList.toList( ', ' )#.", extendedInfo = "customFields" );
				}
				return text;
			default:
				if ( len( text ) > 2000 ) {
					throw( type = error, message = "#arguments.field.label# must be 2000 characters or fewer.", extendedInfo = "customFields" );
				}
				return text;
		}
	}

	private string function nameOf( required any repository, required numeric firmId, required any id ){
		if ( !len( arguments.id ) || val( arguments.id ) <= 0 ) {
			return "";
		}

		var found = arguments.repository.findInFirm( arguments.firmId, val( arguments.id ) );

		return found.isEmpty() ? "" : found.name;
	}

	private string function labelOf( required string value ){
		var spaced = replace( arguments.value, "_", " ", "all" );

		return uCase( left( spaced, 1 ) ) & mid( spaced, 2, len( spaced ) );
	}

}
