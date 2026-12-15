/** Custom field values on matters: one row per matter and field. */
component singleton extends="core.models.persistence.BaseRepository" {

	/** field id (as a string) -> value. */
	struct function valuesFor( required numeric firmId, required numeric matterId ){
		var found = {};

		for ( var row in variables.query
			.from( "matter_custom_values" )
			.select( [ "field_id", "value" ] )
			.where( "firm_id", arguments.firmId )
			.where( "matter_id", arguments.matterId )
			.get() ) {
			found[ toString( row.field_id ) ] = row.value;
		}

		return found;
	}

	/** Store a value, or remove it when empty. */
	function put( required numeric firmId, required numeric matterId, required numeric fieldId, required string value ){
		if ( !len( arguments.value ) ) {
			variables.query
				.from( "matter_custom_values" )
				.where( "firm_id", arguments.firmId )
				.where( "matter_id", arguments.matterId )
				.where( "field_id", arguments.fieldId )
				.delete();
			return this;
		}

		queryExecute(
			"
			INSERT INTO matter_custom_values ( firm_id, matter_id, field_id, value, updated_at )
			VALUES ( :firmId, :matterId, :fieldId, :value, :stamp )
			ON DUPLICATE KEY UPDATE value = VALUES( value ), updated_at = VALUES( updated_at )
			",
			{
				firmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				matterId : { value : arguments.matterId, cfsqltype : "cf_sql_bigint" },
				fieldId  : { value : arguments.fieldId, cfsqltype : "cf_sql_bigint" },
				value    : { value : arguments.value, cfsqltype : "cf_sql_longvarchar" },
				stamp    : { value : now(), cfsqltype : "cf_sql_timestamp" }
			}
		);

		return this;
	}

	numeric function countForField( required numeric firmId, required numeric fieldId ){
		return variables.query
			.from( "matter_custom_values" )
			.where( "firm_id", arguments.firmId )
			.where( "field_id", arguments.fieldId )
			.count();
	}

}
