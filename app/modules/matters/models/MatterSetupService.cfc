/**
 * A firm's matter setup: stages, reporting groups and custom fields.
 *
 * A stage can be for every matter or for one matter type. A custom field
 * has a key (used in the API, fixed once made), a label, a type and, for a
 * `choice` field, its choices. A field that has values is deactivated rather
 * than deleted, so no matter loses what was recorded.
 */
component singleton {

	property name="stages"       inject="MatterStageRepository@matters";
	property name="groups"       inject="MatterGroupRepository@matters";
	property name="fieldRecords" inject="CustomFieldRepository@matters";
	property name="values"       inject="CustomValueRepository@matters";
	property name="matterTypes"  inject="MatterTypeRepository@setup";
	property name="reader"       inject="ValueReader@clients";

	variables.ERROR       = "Matters.InvalidSetup";
	variables.FIELD_TYPES = [ "text", "number", "date", "yes_no", "choice" ];

	/* --------------------------------------------------------------- stages */

	array function listStages( required numeric firmId ){
		return variables.stages.listForFirm( arguments.firmId );
	}

	struct function getStage( required numeric firmId, required numeric id ){
		return variables.stages.findInFirm( arguments.firmId, arguments.id );
	}

	struct function createStage( required numeric firmId, required struct input ){
		return variables.stages.insert( arguments.firmId, cleanStage( arguments.firmId, arguments.input, true ) );
	}

	struct function updateStage( required numeric firmId, required numeric id, required numeric version, required struct input ){
		return variables.stages.updateInFirm( arguments.firmId, arguments.id, arguments.version, cleanStage( arguments.firmId, arguments.input, false ) );
	}

	/** Matters at this stage keep their place in the list with no stage. */
	function deleteStage( required numeric firmId, required numeric id ){
		variables.stages.deleteInFirm( arguments.firmId, arguments.id );

		return this;
	}

	/* --------------------------------------------------------------- groups */

	array function listGroups( required numeric firmId ){
		return variables.groups.listForFirm( arguments.firmId );
	}

	struct function getGroup( required numeric firmId, required numeric id ){
		return variables.groups.findInFirm( arguments.firmId, arguments.id );
	}

	struct function createGroup( required numeric firmId, required struct input ){
		return variables.groups.insert( arguments.firmId, cleanGroup( arguments.input, true ) );
	}

	struct function updateGroup( required numeric firmId, required numeric id, required numeric version, required struct input ){
		return variables.groups.updateInFirm( arguments.firmId, arguments.id, arguments.version, cleanGroup( arguments.input, false ) );
	}

	function deleteGroup( required numeric firmId, required numeric id ){
		variables.groups.deleteInFirm( arguments.firmId, arguments.id );

		return this;
	}

	/* -------------------------------------------------------- custom fields */

	array function listFields( required numeric firmId ){
		var shaped = [];

		for ( var field in variables.fieldRecords.listForFirm( arguments.firmId ) ) {
			shaped.append( shapeField( field ) );
		}

		return shaped;
	}

	struct function getField( required numeric firmId, required numeric id ){
		var found = variables.fieldRecords.findInFirm( arguments.firmId, arguments.id );

		return found.isEmpty() ? {} : shapeField( found );
	}

	struct function createField( required numeric firmId, required struct input ){
		return shapeField( variables.fieldRecords.insert( arguments.firmId, cleanField( arguments.firmId, arguments.input, {} ) ) );
	}

	struct function updateField( required numeric firmId, required numeric id, required numeric version, required struct input ){
		var current = variables.fieldRecords.findInFirm( arguments.firmId, arguments.id );

		return shapeField(
			variables.fieldRecords.updateInFirm( arguments.firmId, arguments.id, arguments.version, cleanField( arguments.firmId, arguments.input, current ) )
		);
	}

	/** @throws Matters.FieldInUse when a matter has a value for it */
	function deleteField( required numeric firmId, required numeric id ){
		if ( variables.values.countForField( arguments.firmId, arguments.id ) > 0 ) {
			throw(
				type    = "Matters.FieldInUse",
				message = "Matters have values for this field. Deactivate it instead, so they keep them."
			);
		}

		variables.fieldRecords.deleteInFirm( arguments.firmId, arguments.id );

		return this;
	}

	/* ----------------------------------------------------------- internals */

	private struct function cleanStage( required numeric firmId, required struct input, required boolean isCreate ){
		var data = {};

		if ( arguments.isCreate || structKeyExists( arguments.input, "name" ) ) {
			data[ "name" ] = reader.readText( reader.valueOf( arguments.input, "name" ), "name", 100, variables.ERROR, true );
		}

		if ( structKeyExists( arguments.input, "matterTypeId" ) ) {
			data[ "matterTypeId" ] = typeOf( arguments.firmId, arguments.input.matterTypeId );
		}

		readOrder( data, arguments.input );
		readActive( data, arguments.input );

		return data;
	}

	private struct function cleanGroup( required struct input, required boolean isCreate ){
		var data = {};

		if ( arguments.isCreate || structKeyExists( arguments.input, "name" ) ) {
			data[ "name" ] = reader.readText( reader.valueOf( arguments.input, "name" ), "name", 150, variables.ERROR, true );
		}

		if ( structKeyExists( arguments.input, "description" ) ) {
			data[ "description" ] = reader.readText( arguments.input.description, "description", 500, variables.ERROR );
		}

		return data;
	}

	private struct function cleanField( required numeric firmId, required struct input, required struct current ){
		var data     = {};
		var isCreate = arguments.current.isEmpty();

		if ( isCreate ) {
			var key = reader.readText( reader.valueOf( arguments.input, "fieldKey" ), "fieldKey", 50, variables.ERROR, true );

			if ( !reFind( "^[a-z][a-z0-9_]*$", key ) ) {
				throw(
					type         = variables.ERROR,
					message      = "Use lower-case letters, digits and underscores, starting with a letter.",
					extendedInfo = "fieldKey"
				);
			}

			data[ "fieldKey" ]  = key;
			data[ "fieldType" ] = reader.readChoice( reader.valueOf( arguments.input, "fieldType" ), variables.FIELD_TYPES, "fieldType", variables.ERROR );
		} else if ( structKeyExists( arguments.input, "fieldKey" ) && arguments.input.fieldKey != arguments.current.fieldKey ) {
			throw( type = variables.ERROR, message = "A field's key cannot change once made.", extendedInfo = "fieldKey" );
		}

		if ( isCreate || structKeyExists( arguments.input, "label" ) ) {
			data[ "label" ] = reader.readText( reader.valueOf( arguments.input, "label" ), "label", 150, variables.ERROR, true );
		}

		if ( structKeyExists( arguments.input, "matterTypeId" ) ) {
			data[ "matterTypeId" ] = typeOf( arguments.firmId, arguments.input.matterTypeId );
		}

		var fieldType = isCreate ? data.fieldType : arguments.current.fieldType;

		if ( structKeyExists( arguments.input, "choices" ) || ( isCreate && fieldType == "choice" ) ) {
			data[ "choices" ] = cleanChoices( reader.valueOf( arguments.input, "choices", [] ), fieldType );
		}

		if ( structKeyExists( arguments.input, "isRequired" ) ) {
			data[ "isRequired" ] = isBoolean( arguments.input.isRequired ) && arguments.input.isRequired;
		}

		readOrder( data, arguments.input );
		readActive( data, arguments.input );

		return data;
	}

	private string function cleanChoices( required any given, required string fieldType ){
		if ( arguments.fieldType != "choice" ) {
			return "";
		}

		if ( !isArray( arguments.given ) || arguments.given.isEmpty() || arguments.given.len() > 50 ) {
			throw( type = variables.ERROR, message = "A choice field needs a list of 1 to 50 choices.", extendedInfo = "choices" );
		}

		var cleaned = [];

		for ( var choice in arguments.given ) {
			if ( !isSimpleValue( choice ) || !len( trim( choice ) ) || len( trim( choice ) ) > 100 ) {
				throw( type = variables.ERROR, message = "Each choice must be text of 100 characters or fewer.", extendedInfo = "choices" );
			}

			if ( !cleaned.find( trim( choice ) ) ) {
				cleaned.append( trim( choice ) );
			}
		}

		return serializeJSON( cleaned );
	}

	private numeric function typeOf( required numeric firmId, required any given ){
		var typeId = reader.readId( arguments.given, "matterTypeId", variables.ERROR );

		if ( typeId > 0 && variables.matterTypes.findInFirm( arguments.firmId, typeId ).isEmpty() ) {
			throw( type = variables.ERROR, message = "Choose a matter type of this firm.", extendedInfo = "matterTypeId" );
		}

		return typeId;
	}

	private function readOrder( required struct data, required struct input ){
		if ( structKeyExists( arguments.input, "sortOrder" ) ) {
			var order = arguments.input.sortOrder;

			if ( !isSimpleValue( order ) || !reFind( "^-?[0-9]{1,6}$", trim( order ) ) ) {
				throw( type = variables.ERROR, message = "Must be a whole number.", extendedInfo = "sortOrder" );
			}

			arguments.data[ "sortOrder" ] = trim( order );
		}
	}

	private function readActive( required struct data, required struct input ){
		if ( structKeyExists( arguments.input, "isActive" ) ) {
			arguments.data[ "isActive" ] = isBoolean( arguments.input.isActive ) && arguments.input.isActive;
		}
	}

	private struct function shapeField( required struct field ){
		var shaped = duplicate( arguments.field );

		shaped[ "choices" ] = isJSON( arguments.field.choices ) ? deserializeJSON( arguments.field.choices ) : [];

		return shaped;
	}

}
