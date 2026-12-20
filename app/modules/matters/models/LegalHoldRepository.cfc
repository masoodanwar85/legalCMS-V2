/** Legal holds on matters, active and released. See LegalHoldService. */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "legal_holds";
	variables.ORDER_BY = [ "id" ];
	variables.FIELDS   = [
		{ column : "matter_id",           key : "matterId",         type : "id" },
		{ column : "reason",              key : "reason",           type : "string" },
		{ column : "placed_by_user_id",   key : "placedByUserId",   type : "id" },
		{ column : "placed_by_name",      key : "placedByName",     type : "string" },
		{ column : "released_at",         key : "releasedAt",       type : "datetime" },
		{ column : "released_by_user_id", key : "releasedByUserId", type : "id" },
		{ column : "released_by_name",    key : "releasedByName",   type : "string" },
		{ column : "release_reason",      key : "releaseReason",    type : "string" }
	];

	/** Reads the rows as they are now, not as the transaction first saw them. Call inside a `transaction`. */
	boolean function isHeld( required numeric firmId, required numeric matterId ){
		return queryExecute(
			"SELECT id FROM legal_holds WHERE firm_id = :firmId AND matter_id = :matterId AND released_at IS NULL FOR SHARE",
			{
				firmId   : { value : arguments.firmId, cfsqltype : "bigint" },
				matterId : { value : arguments.matterId, cfsqltype : "bigint" }
			}
		).recordCount > 0;
	}

	array function forMatter( required numeric firmId, required numeric matterId ){
		return listForFirm( arguments.firmId, 0, 0, { "matter_id" : arguments.matterId } );
	}

}
