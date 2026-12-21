/**
 * Each person's notification settings. No row means the defaults, so a new
 * user gets reminder emails without anyone having to turn them on.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	variables.TABLE = "notification_preferences";

	boolean function emailRemindersOn( required numeric firmId, required numeric userId ){
		var row = variables.query
			.from( variables.TABLE )
			.select( "email_reminders" )
			.where( "firm_id", arguments.firmId )
			.where( "user_id", arguments.userId )
			.first();

		return row.isEmpty() || row.email_reminders == 1;
	}

	/** Ids of the firm's users who turned reminder emails off. */
	array function usersWithEmailRemindersOff( required numeric firmId ){
		return variables.query
			.from( variables.TABLE )
			.where( "firm_id", arguments.firmId )
			.where( "email_reminders", 0 )
			.values( "user_id" )
			.map( ( id ) => javacast( "long", id ) );
	}

	function setEmailReminders( required numeric firmId, required numeric userId, required boolean enabled ){
		var stamp = { value : now(), cfsqltype : "cf_sql_timestamp" };

		// One statement, so two saves at once cannot both insert.
		queryExecute(
			"INSERT INTO notification_preferences ( firm_id, user_id, email_reminders, created_at, updated_at )
			 VALUES ( :firmId, :userId, :enabled, :stamp, :stamp )
			 ON DUPLICATE KEY UPDATE email_reminders = VALUES( email_reminders ), updated_at = VALUES( updated_at )",
			{
				firmId  : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				userId  : { value : arguments.userId, cfsqltype : "cf_sql_bigint" },
				enabled : { value : arguments.enabled ? 1 : 0, cfsqltype : "cf_sql_tinyint" },
				stamp   : stamp
			}
		);

		return this;
	}

}
