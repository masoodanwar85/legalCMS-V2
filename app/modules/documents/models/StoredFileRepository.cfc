/**
 * A file's bytes as we hold them: the storage key we chose, its SHA-256,
 * size, type and malware scan result. See FileStore for where the bytes are.
 */
component singleton extends="core.models.persistence.FirmRecordRepository" {

	variables.TABLE    = "stored_files";
	variables.ORDER_BY = [ "created_at" ];
	variables.FIELDS   = [
		{ column : "storage_key", key : "storageKey", type : "string" },
		{ column : "sha256",      key : "sha256",     type : "string" },
		{ column : "size_bytes",  key : "sizeBytes",  type : "int" },
		{ column : "mime_type",   key : "mimeType",   type : "string" },
		{ column : "extension",   key : "extension",  type : "string" },
		{ column : "scan_status", key : "scanStatus", type : "string" },
		{ column : "scan_detail", key : "scanDetail", type : "string" },
		{ column : "scanned_at",  key : "scannedAt",  type : "datetime" }
	];

	/**
	 * Record a new scan of a file still waiting for one. The status is part of
	 * the WHERE, so an infected or clean file is never overwritten here, even
	 * by two rescans at once.
	 *
	 * @return true when the row was changed
	 */
	boolean function recordRescan(
		required numeric firmId,
		required numeric id,
		required array waiting,
		required string status,
		required string detail
	){
		var stamp = now();

		var outcome = variables.query
			.from( variables.TABLE )
			.where( "id", arguments.id )
			.where( "firm_id", arguments.firmId )
			.whereIn( "scan_status", arguments.waiting )
			.update( {
				"version"     : variables.query.raw( "`version` + 1" ),
				"scan_status" : arguments.status,
				"scan_detail" : { value : left( arguments.detail, 255 ), cfsqltype : "cf_sql_varchar", null : !len( arguments.detail ) },
				"scanned_at"  : { value : stamp, cfsqltype : "cf_sql_timestamp" },
				"updated_at"  : { value : stamp, cfsqltype : "cf_sql_timestamp" }
			} );

		return affectedRows( outcome ) > 0;
	}

	/** The firm's files waiting for a scan, after `afterId`, oldest id first. */
	array function waitingForFirm( required numeric firmId, required array waiting, required numeric afterId, required numeric limit ){
		var records = [];

		for ( var row in variables.query
			.from( variables.TABLE )
			.select( selectColumns() )
			.where( "firm_id", arguments.firmId )
			.whereIn( "scan_status", arguments.waiting )
			.where( "id", ">", arguments.afterId )
			.orderBy( "id" )
			.limit( arguments.limit )
			.get() ) {
			records.append( toRecord( row ) );
		}

		return records;
	}

	numeric function countWaiting( required numeric firmId, required array waiting ){
		return variables.query
			.from( variables.TABLE )
			.where( "firm_id", arguments.firmId )
			.whereIn( "scan_status", arguments.waiting )
			.count();
	}

}
