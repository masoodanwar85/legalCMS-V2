/**
 * The exact signed document behind a will, and the deadline to answer a
 * court requisition (plan E01 and E02).
 *
 * Both are optional single-column keys with SET NULL, as the migration rules
 * ask: a composite key would null `firm_id` too. The services check the firm.
 */
component {

	function up( schema, qb ){
		queryExecute( "
			ALTER TABLE `wills`
				ADD COLUMN `signed_document_version_id` BIGINT UNSIGNED NULL AFTER `signing_note`,
				ADD CONSTRAINT `fk_wills_signed_document_version`
					FOREIGN KEY (`signed_document_version_id`) REFERENCES `document_versions` (`id`) ON DELETE SET NULL
		" );
		queryExecute( "
			ALTER TABLE `probate_requisitions`
				ADD COLUMN `deadline_id` BIGINT UNSIGNED NULL AFTER `answer`,
				ADD CONSTRAINT `fk_probate_requisitions_deadline`
					FOREIGN KEY (`deadline_id`) REFERENCES `deadlines` (`id`) ON DELETE SET NULL
		" );
	}

	function down( schema, qb ){
		queryExecute( "ALTER TABLE `probate_requisitions` DROP FOREIGN KEY `fk_probate_requisitions_deadline`, DROP COLUMN `deadline_id`" );
		queryExecute( "ALTER TABLE `wills` DROP FOREIGN KEY `fk_wills_signed_document_version`, DROP COLUMN `signed_document_version_id`" );
	}

}
