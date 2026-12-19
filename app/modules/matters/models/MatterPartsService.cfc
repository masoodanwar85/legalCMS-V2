/**
 * The people and matters attached to a matter: clients, participants, team
 * and related matters. Every change needs the matter to be visible to the
 * caller (MatterAccessService), every id must be this firm's, and every
 * change goes on the matter's timeline.
 */
component singleton {

	property name="parts"          inject="MatterPartsRepository@matters";
	property name="timeline"       inject="MatterEventRepository@matters";
	property name="walls"          inject="MatterAccessService@matters";
	property name="matterService"  inject="MatterService@matters";
	property name="engagements"    inject="EngagementService@matters";
	property name="clientRecords"  inject="ClientRepository@clients";
	property name="contactRecords" inject="ContactRepository@clients";
	property name="staffRecords"   inject="StaffRepository@core";
	property name="reader"         inject="ValueReader@clients";

	variables.ERROR             = "Matters.InvalidLink";
	variables.PARTICIPANT_ROLES = [ "other_party", "other_party_solicitor", "barrister", "expert", "witness", "beneficiary", "executor", "agent", "referrer", "other" ];
	variables.TEAM_ROLES        = [ "responsible", "supervisor", "lawyer", "paralegal", "assistant", "other" ];

	/** A link row of a matter the caller may see, or {}. */
	struct function getLink( required numeric firmId, required struct user, required string table, required numeric id ){
		var link = variables.parts.findLink( arguments.table, arguments.firmId, arguments.id );

		if ( link.isEmpty() || !variables.walls.canSee( arguments.firmId, arguments.user, link.matterId ) ) {
			return {};
		}

		if ( arguments.table == "matter_relationships"
			&& !variables.walls.canSee( arguments.firmId, arguments.user, val( link.related_matter_id ) ) ) {
			return {};
		}

		return link;
	}

	/* -------------------------------------------------------------- clients */

	/** @input matterId, clientId, isPrimary? */
	array function addClient( required numeric firmId, required struct user, required struct input ){
		var matterId = matterOf( arguments.firmId, arguments.user, arguments.input );
		var clientId = reader.readId( reader.valueOf( arguments.input, "clientId" ), "clientId", variables.ERROR );
		var found    = clientId > 0 ? variables.clientRecords.findInFirm( arguments.firmId, clientId ) : {};

		if ( found.isEmpty() ) {
			throw( type = variables.ERROR, message = "Choose a client of this firm.", extendedInfo = "clientId" );
		}

		var primary = reader.valueOf( arguments.input, "isPrimary", false );

		transaction {
			var linkId = variables.parts.addClient( arguments.firmId, matterId, clientId, false );

			if ( isBoolean( primary ) && primary ) {
				variables.parts.setPrimaryClient( arguments.firmId, matterId, linkId );
			}

			note( arguments.firmId, arguments.user, matterId, "client", "Client #found.clientNumber# added" );
		}

		return variables.parts.clientsFor( arguments.firmId, matterId );
	}

	/** A matter keeps at least one client; removing the primary promotes the next. */
	function removeClient( required numeric firmId, required struct user, required numeric id ){
		var link = requireLink( arguments.firmId, arguments.user, "matter_clients", arguments.id );
		var list = variables.parts.clientsFor( arguments.firmId, link.matterId );

		if ( list.len() <= 1 ) {
			throw( type = variables.ERROR, message = "A matter must keep at least one client.", extendedInfo = "clientId" );
		}

		transaction {
			variables.parts.deleteLink( "matter_clients", arguments.firmId, arguments.id );

			var remaining = variables.parts.clientsFor( arguments.firmId, link.matterId );

			if ( remaining.filter( ( c ) => c.isPrimary ).isEmpty() ) {
				variables.parts.setPrimaryClient( arguments.firmId, link.matterId, remaining[ 1 ].id );
			}

			note( arguments.firmId, arguments.user, link.matterId, "client", "A client was removed" );
			variables.engagements.clientRemoved( arguments.firmId, arguments.user, link.matterId );
		}

		return this;
	}

	/* --------------------------------------------------------- participants */

	/** @input matterId, contactId, role, description?, reference? */
	array function addParticipant( required numeric firmId, required struct user, required struct input ){
		var matterId  = matterOf( arguments.firmId, arguments.user, arguments.input );
		var contactId = reader.readId( reader.valueOf( arguments.input, "contactId" ), "contactId", variables.ERROR );
		var contact   = contactId > 0 ? variables.contactRecords.findInFirm( arguments.firmId, contactId ) : {};

		if ( contact.isEmpty() ) {
			throw( type = variables.ERROR, message = "Choose a contact of this firm.", extendedInfo = "contactId" );
		}

		var data = {
			"contactId"   : contactId,
			"role"        : reader.readChoice( reader.valueOf( arguments.input, "role" ), variables.PARTICIPANT_ROLES, "role", variables.ERROR ),
			"description" : reader.readText( reader.valueOf( arguments.input, "description" ), "description", 255, variables.ERROR ),
			"reference"   : reader.readText( reader.valueOf( arguments.input, "reference" ), "reference", 100, variables.ERROR )
		};

		transaction {
			variables.parts.addParticipant( arguments.firmId, matterId, data );
			note( arguments.firmId, arguments.user, matterId, "participant", "#contact.displayName# added as #replace( data.role, '_', ' ', 'all' )#" );
		}

		return variables.parts.participantsFor( arguments.firmId, matterId );
	}

	function removeParticipant( required numeric firmId, required struct user, required numeric id ){
		var link = requireLink( arguments.firmId, arguments.user, "matter_participants", arguments.id );

		transaction {
			variables.parts.deleteLink( "matter_participants", arguments.firmId, arguments.id );
			note( arguments.firmId, arguments.user, link.matterId, "participant", "A participant was removed" );
		}

		return this;
	}

	/* ----------------------------------------------------------------- team */

	/** @input matterId, staffId, role */
	array function addTeamMember( required numeric firmId, required struct user, required struct input ){
		var matterId = matterOf( arguments.firmId, arguments.user, arguments.input );
		var staffId  = reader.readId( reader.valueOf( arguments.input, "staffId" ), "staffId", variables.ERROR );
		var member   = staffId > 0 ? variables.staffRecords.findInFirm( arguments.firmId, staffId ) : {};
		var role     = reader.readChoice( reader.valueOf( arguments.input, "role" ), variables.TEAM_ROLES, "role", variables.ERROR );

		if ( member.isEmpty() ) {
			throw( type = variables.ERROR, message = "Choose a staff member of this firm.", extendedInfo = "staffId" );
		}

		transaction {
			if ( role == "responsible" ) {
				variables.parts.addTeamMember( arguments.firmId, matterId, staffId, "lawyer" );
				variables.matterService.setResponsible( arguments.firmId, matterId, staffId );
			} else {
				variables.parts.addTeamMember( arguments.firmId, matterId, staffId, role );
			}

			note( arguments.firmId, arguments.user, matterId, "team", "#member.firstName# #member.lastName# joined the team as #role#" );
		}

		return variables.parts.teamFor( arguments.firmId, matterId );
	}

	/** @input role */
	array function changeTeamRole( required numeric firmId, required struct user, required numeric id, required struct input ){
		var link = requireLink( arguments.firmId, arguments.user, "matter_team_members", arguments.id );
		var role = reader.readChoice( reader.valueOf( arguments.input, "role" ), variables.TEAM_ROLES, "role", variables.ERROR );

		transaction {
			if ( role == "responsible" ) {
				variables.matterService.setResponsible( arguments.firmId, link.matterId, val( link.staff_id ) );
			} else {
				variables.parts.setTeamRole( arguments.firmId, arguments.id, role );

				if ( link.role == "responsible" ) {
					variables.matterService.setResponsible( arguments.firmId, link.matterId, 0 );
				}
			}

			note( arguments.firmId, arguments.user, link.matterId, "team", "A team member's role changed to #role#" );
		}

		return variables.parts.teamFor( arguments.firmId, link.matterId );
	}

	function removeTeamMember( required numeric firmId, required struct user, required numeric id ){
		var link = requireLink( arguments.firmId, arguments.user, "matter_team_members", arguments.id );

		transaction {
			variables.parts.deleteLink( "matter_team_members", arguments.firmId, arguments.id );

			if ( link.role == "responsible" ) {
				variables.matterService.setResponsible( arguments.firmId, link.matterId, 0 );
			}

			note( arguments.firmId, arguments.user, link.matterId, "team", "A team member was removed" );
		}

		return this;
	}

	/* -------------------------------------------------------------- related */

	/**
	 * @input matterId, relatedMatterId, note?
	 * @return the matter's related matters as they now stand, as the user may see them
	 */
	array function addRelated( required numeric firmId, required struct user, required struct input ){
		var matterId = matterOf( arguments.firmId, arguments.user, arguments.input );
		var otherId  = reader.readId( reader.valueOf( arguments.input, "relatedMatterId" ), "relatedMatterId", variables.ERROR );
		var why      = reader.readText( reader.valueOf( arguments.input, "note" ), "note", 255, variables.ERROR );

		if ( otherId == 0 || !variables.walls.canSee( arguments.firmId, arguments.user, otherId ) ) {
			throw( type = variables.ERROR, message = "Choose a matter of this firm.", extendedInfo = "relatedMatterId" );
		}

		if ( otherId == matterId ) {
			throw( type = variables.ERROR, message = "A matter cannot be related to itself.", extendedInfo = "relatedMatterId" );
		}

		var linkId = 0;

		transaction {
			linkId = variables.parts.addRelated( arguments.firmId, matterId, otherId, why );
			note( arguments.firmId, arguments.user, matterId, "related", "Linked to another matter" );
			note( arguments.firmId, arguments.user, otherId, "related", "Linked to another matter" );
		}

		return variables.matterService.get( arguments.firmId, arguments.user, matterId ).related;
	}

	function removeRelated( required numeric firmId, required struct user, required numeric id ){
		var link = requireLink( arguments.firmId, arguments.user, "matter_relationships", arguments.id );

		transaction {
			variables.parts.deleteLink( "matter_relationships", arguments.firmId, arguments.id );
			note( arguments.firmId, arguments.user, link.matterId, "related", "Link to another matter removed" );
			note( arguments.firmId, arguments.user, val( link.related_matter_id ), "related", "Link to another matter removed" );
		}

		return this;
	}

	/* ----------------------------------------------------------- internals */

	private numeric function matterOf( required numeric firmId, required struct user, required struct input ){
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", variables.ERROR );

		if ( matterId == 0 ) {
			throw( type = variables.ERROR, message = "This field is required.", extendedInfo = "matterId" );
		}

		variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		return matterId;
	}

	private struct function requireLink( required numeric firmId, required struct user, required string table, required numeric id ){
		var link = getLink( arguments.firmId, arguments.user, arguments.table, arguments.id );

		if ( link.isEmpty() ) {
			throw( type = "Matters.NotFound", message = "No such link." );
		}

		return link;
	}

	private function note(
		required numeric firmId,
		required struct user,
		required numeric matterId,
		required string kind,
		required string summary
	){
		variables.timeline.add(
			arguments.firmId,
			arguments.matterId,
			arguments.kind,
			arguments.summary,
			"",
			val( arguments.user.id ),
			arguments.user.name
		);
	}

}
