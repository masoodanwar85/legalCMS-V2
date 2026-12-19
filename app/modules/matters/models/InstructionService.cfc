/**
 * Client instructions (plan B03): what a client told the firm to do on a
 * matter, when, how, and who said it.
 *
 * An instruction is never edited or deleted. When the client changes their
 * mind, or the record was wrong, a new one names the one it supersedes, and
 * the old one stays with its words as they were. One instruction can be
 * superseded once, so the latest is never in doubt.
 */
component singleton {

	property name="instructions" inject="InstructionRepository@matters";
	property name="matters"      inject="MatterRepository@matters";
	property name="parts"        inject="MatterPartsRepository@matters";
	property name="timeline"     inject="MatterEventRepository@matters";
	property name="walls"        inject="MatterAccessService@matters";
	property name="clock"        inject="MatterClock@matters";
	property name="reader"       inject="ValueReader@clients";

	variables.ERROR = "Matters.InvalidInstruction";
	variables.WAYS  = [ "in_person", "phone", "video", "email", "letter", "other" ];

	/** A matter's instructions, newest first, each with `supersededById` ("" while it stands). */
	array function list( required numeric firmId, required struct user, required numeric matterId ){
		variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		var oldestFirst = variables.instructions.listForFirm( arguments.firmId, 0, 0, { "matter_id" : arguments.matterId } );
		var replacedBy  = {};
		var found       = [];

		for ( var record in oldestFirst ) {
			if ( len( record.supersedesInstructionId ) ) {
				replacedBy[ toString( record.supersedesInstructionId ) ] = record.id;
			}
		}

		for ( var record in oldestFirst ) {
			record[ "supersededById" ] = structKeyExists( replacedBy, toString( record.id ) ) ? replacedBy[ toString( record.id ) ] : "";
			found.prepend( record );
		}

		return found;
	}

	/** @input matterId, clientId, givenOn, givenHow, instruction, givenByName?, authorityNote?, supersedesInstructionId? */
	struct function create( required numeric firmId, required struct user, required struct input ){
		var error    = variables.ERROR;
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", error );
		var matter   = variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		var clientId = reader.readId( reader.valueOf( arguments.input, "clientId" ), "clientId", error );
		var giving   = variables.parts.clientsFor( arguments.firmId, matter.id ).filter( ( c ) => c.clientId == clientId );

		if ( giving.isEmpty() ) {
			throw( type = error, message = "Choose a client of this matter.", extendedInfo = "clientId" );
		}

		var oldId = reader.readId( reader.valueOf( arguments.input, "supersedesInstructionId" ), "supersedesInstructionId", error );

		if ( oldId > 0 ) {
			var old = list( arguments.firmId, arguments.user, matter.id ).filter( ( i ) => i.id == oldId );

			if ( old.isEmpty() ) {
				throw( type = error, message = "Choose an instruction of this matter.", extendedInfo = "supersedesInstructionId" );
			}

			if ( len( old[ 1 ].supersededById ) ) {
				throw( type = error, message = "That instruction has already been replaced. Replace the newer one.", extendedInfo = "supersedesInstructionId" );
			}
		}

		var data = {
			"matterId"                : matter.id,
			"clientId"                : clientId,
			"clientName"              : left( giving[ 1 ].name, 255 ),
			"givenOn"                 : variables.clock.readPastDay( reader.valueOf( arguments.input, "givenOn" ), "givenOn", error ),
			"givenHow"                : reader.readChoice( reader.valueOf( arguments.input, "givenHow" ), variables.WAYS, "givenHow", error ),
			"givenByName"             : reader.readText( reader.valueOf( arguments.input, "givenByName" ), "givenByName", 255, error ),
			"authorityNote"           : reader.readText( reader.valueOf( arguments.input, "authorityNote" ), "authorityNote", 1000, error ),
			"instruction"             : reader.readText( reader.valueOf( arguments.input, "instruction" ), "instruction", 20000, error, true ),
			"supersedesInstructionId" : oldId,
			"recordedByUserId"        : val( arguments.user.id ),
			"recordedByName"          : left( arguments.user.name, 150 )
		};
		var made = {};

		transaction {
			// Locked, so the matter cannot close between this and the insert.
			if ( variables.matters.lockRow( arguments.firmId, matter.id ) == "closed" ) {
				throw( type = error, message = "This matter is closed. Reopen it to record an instruction.", extendedInfo = "matterId" );
			}

			// Two replacements of one instruction at once: the unique key lets one through.
			made = variables.instructions.insert( arguments.firmId, data );
			variables.timeline.add(
				arguments.firmId,
				matter.id,
				"instruction",
				oldId > 0 ? "Instructions changed by #data.clientName#" : "Instructions recorded from #data.clientName#",
				"",
				val( arguments.user.id ),
				arguments.user.name
			);
		}

		made[ "supersededById" ] = "";

		return made;
	}

}
