/**
 * The extra fields a firm defines for its matters. `choices` is a JSON list
 * of strings, used only by `choice` fields. See FirmRecordRepository.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "matter_custom_fields";
	variables.ORDER_BY = [ "sort_order", "label" ];
	variables.FIELDS   = [
		{ column : "matter_type_id", key : "matterTypeId", type : "id" },
		{ column : "field_key",      key : "fieldKey",     type : "string" },
		{ column : "label",          key : "label",        type : "string" },
		{ column : "field_type",     key : "fieldType",    type : "string" },
		{ column : "choices",        key : "choices",      type : "string" },
		{ column : "is_required",    key : "isRequired",   type : "bool" },
		{ column : "sort_order",     key : "sortOrder",    type : "int" },
		{ column : "is_active",      key : "isActive",     type : "bool" }
	];

	/** Active fields that apply to a matter of this type (and to every matter). */
	array function forMatterType( required numeric firmId, required numeric matterTypeId ){
		var found = [];

		for ( var field in listForFirm( arguments.firmId ) ) {
			if ( field.isActive && ( field.matterTypeId == "" || field.matterTypeId == arguments.matterTypeId ) ) {
				found.append( field );
			}
		}

		return found;
	}

}
