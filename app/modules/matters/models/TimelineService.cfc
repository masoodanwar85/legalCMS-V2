/**
 * A matter's timeline: the changes the other services record, and notes
 * people add. Reading or adding needs the matter to be visible.
 */
component singleton {

	property name="timeline" inject="MatterEventRepository@matters";
	property name="walls"    inject="MatterAccessService@matters";
	property name="reader"   inject="ValueReader@clients";

	numeric function count( required numeric firmId, required struct user, required numeric matterId ){
		variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		return variables.timeline.countFor( arguments.firmId, arguments.matterId );
	}

	array function list(
		required numeric firmId,
		required struct user,
		required numeric matterId,
		numeric limit  = 50,
		numeric offset = 0
	){
		variables.walls.requireVisible( arguments.firmId, arguments.user, arguments.matterId );

		return variables.timeline.listFor( arguments.firmId, arguments.matterId, arguments.limit, arguments.offset );
	}

	/**
	 * @input matterId, summary, body?
	 * @return the newest entries, the note first
	 */
	array function addNote( required numeric firmId, required struct user, required struct input ){
		var error    = "Matters.InvalidNote";
		var matterId = reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", error );

		if ( matterId == 0 ) {
			throw( type = error, message = "This field is required.", extendedInfo = "matterId" );
		}

		variables.walls.requireVisible( arguments.firmId, arguments.user, matterId );

		variables.timeline.add(
			arguments.firmId,
			matterId,
			"note",
			reader.readText( reader.valueOf( arguments.input, "summary" ), "summary", 500, error, true ),
			reader.readText( reader.valueOf( arguments.input, "body" ), "body", 20000, error ),
			val( arguments.user.id ),
			arguments.user.name
		);

		return variables.timeline.listFor( arguments.firmId, matterId, 20 );
	}

}
