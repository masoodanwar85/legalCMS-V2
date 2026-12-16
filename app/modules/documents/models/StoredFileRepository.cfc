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

}
