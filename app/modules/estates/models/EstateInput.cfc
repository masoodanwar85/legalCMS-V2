/** Reading what people typed, for every service of this module: who a person is, and the text and dates of a record. */
component singleton {

	property name="contacts" inject="ContactRepository@clients";
	property name="reader"   inject="ValueReader@clients";
	property name="clock"    inject="MatterClock@matters";

	/**
	 * A person or organisation: a contact of the firm, a typed name, or a
	 * contact with the name to use for them here. The name is always kept, so
	 * the record still reads the same if the contact is renamed or deleted.
	 *
	 * @nameKey The field that holds the name
	 * @current For a change: the record, whose contact is kept when only the name is sent
	 * @return  { contactId, [nameKey] }
	 */
	struct function person( required numeric firmId, required struct input, required string nameKey, required string errorType, struct current = {} ){
		var contactId = reader.readId( reader.valueOf( arguments.input, "contactId", arguments.current.contactId ?: "" ), "contactId", arguments.errorType );
		var typed     = reader.readText( reader.valueOf( arguments.input, arguments.nameKey ), arguments.nameKey, 255, arguments.errorType );

		if ( contactId > 0 ) {
			var contact = variables.contacts.findInFirm( arguments.firmId, contactId );

			if ( contact.isEmpty() ) {
				throw( type = arguments.errorType, message = "Choose a contact of this firm.", extendedInfo = "contactId" );
			}

			typed = len( typed ) ? typed : left( contact.displayName, 255 );
		}

		if ( !len( typed ) ) {
			throw( type = arguments.errorType, message = "Choose a contact or enter a name.", extendedInfo = arguments.nameKey );
		}

		return { "contactId" : contactId, "#arguments.nameKey#" : typed };
	}

	/**
	 * The fields of a record, checked. For a change, only those sent.
	 *
	 * @fields [ { name, max?, choices?, day? ("past" or "any"), mandatory? } ]
	 */
	struct function fields( required struct input, required array fields, required string errorType, boolean isNew = true ){
		var data = {};

		for ( var field in arguments.fields ) {
			if ( !arguments.isNew && !structKeyExists( arguments.input, field.name ) ) {
				continue;
			}

			var given     = reader.valueOf( arguments.input, field.name );
			var mandatory = structKeyExists( field, "mandatory" ) && field.mandatory;

			if ( structKeyExists( field, "choices" ) ) {
				data[ field.name ] = reader.readChoice( given, field.choices, field.name, arguments.errorType );
			} else if ( structKeyExists( field, "day" ) ) {
				data[ field.name ] = reader.readDate( given, field.name, arguments.errorType, mandatory );

				if ( field.day == "past" && len( data[ field.name ] ) ) {
					variables.clock.readPastDay( data[ field.name ], field.name, arguments.errorType );
				}
			} else {
				data[ field.name ] = reader.readText( given, field.name, field.max, arguments.errorType, mandatory );
			}
		}

		return data;
	}

	/** The list filters of a register: `q`, `matterId`, and `status` when it has one. */
	struct function filters( required struct input, required array statuses, required string errorType ){
		var status = reader.valueOf( arguments.input, "status" );

		return {
			"q"        : reader.readText( reader.valueOf( arguments.input, "q" ), "q", 100, arguments.errorType ),
			"matterId" : reader.readId( reader.valueOf( arguments.input, "matterId" ), "matterId", arguments.errorType ),
			"status"   : isSimpleValue( status ) && !len( status ) ? "" : reader.readChoice( status, arguments.statuses, "status", arguments.errorType )
		};
	}

}
