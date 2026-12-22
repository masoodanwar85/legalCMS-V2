/**
 * What an import has to know about the firm's records, read in a few whole
 * queries rather than one per row; and what points at the records an import
 * made, for undoing it.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	property name="planner" inject="ImportPlanner@imports";
	property name="matters" inject="MatterRepository@matters";

	// record type -> its table
	variables.TABLES = { "contact" : "contacts", "client" : "clients", "matter" : "matters" };

	/**
	 * The firm's people, numbers, matter types and staff, as ImportPlanner
	 * reads them.
	 *
	 * @viewerId Whose import it is: the titles of matters behind a wall from
	 *           them are left out. Their numbers are not, because a number can
	 *           only be used once in the firm.
	 */
	struct function load( required numeric firmId, required numeric viewerId ){
		var found = {
			"contacts"      : {},
			"clientNumbers" : {},
			"matterNumbers" : {},
			"matterTitles"  : {},
			"index"         : { "name" : {}, "email" : {}, "phone" : {}, "abn" : {} },
			"matterTypes"   : matterTypes( arguments.firmId ),
			"staff"         : staff( arguments.firmId )
		};

		for ( var row in rows(
			"
			SELECT c.id, c.kind, c.display_name, c.status,
			       COALESCE( i.given_names, '' ) AS given_names, COALESCE( i.family_name, '' ) AS family_name,
			       COALESCE( o.trading_name, '' ) AS trading_name, COALESCE( o.abn, '' ) AS abn,
			       COALESCE( cl.client_number, '' ) AS client_number, COALESCE( cl.status, '' ) AS client_status
			FROM contacts c
			LEFT JOIN contact_individuals i ON i.contact_id = c.id AND i.firm_id = c.firm_id
			LEFT JOIN contact_organisations o ON o.contact_id = c.id AND o.firm_id = c.firm_id
			LEFT JOIN clients cl ON cl.contact_id = c.id AND cl.firm_id = c.firm_id
			WHERE c.firm_id = :firmId
			",
			arguments.firmId
		) ) {
			var id = toString( row.id );

			found.contacts[ id ] = {
				"name"         : row.display_name,
				"kind"         : row.kind,
				"status"       : row.status,
				"clientNumber" : row.client_number,
				"clientStatus" : row.client_status
			};

			if ( len( row.client_number ) ) {
				found.clientNumbers[ row.client_number ] = id;
			}

			for ( var name in [ row.display_name, trim( row.given_names & " " & row.family_name ), row.trading_name ] ) {
				addTo( found.index.name, variables.planner.plainName( name ), id );
			}

			addTo( found.index.abn, row.abn, id );
		}

		for ( var row in rows( "SELECT contact_id, name FROM contact_names WHERE firm_id = :firmId", arguments.firmId ) ) {
			addTo( found.index.name, variables.planner.plainName( row.name ), toString( row.contact_id ) );
		}

		for ( var row in rows( "SELECT contact_id, email FROM contact_emails WHERE firm_id = :firmId", arguments.firmId ) ) {
			addTo( found.index.email, lCase( row.email ), toString( row.contact_id ) );
		}

		for ( var row in rows( "SELECT contact_id, number FROM contact_phones WHERE firm_id = :firmId", arguments.firmId ) ) {
			addTo( found.index.phone, variables.planner.digitsOf( row.number ), toString( row.contact_id ) );
		}

		loadMatters( found, arguments.firmId, arguments.viewerId );

		return found;
	}

	/** Active matter types, each with the names a spreadsheet may call it. The first is the one the template offers. */
	array function matterTypes( required numeric firmId ){
		var found = [];
		var times = {};
		var list  = rows(
			"
			SELECT t.id, t.name, COALESCE( t.code, '' ) AS code, a.name AS area_name
			FROM matter_types t
			JOIN practice_areas a ON a.id = t.practice_area_id AND a.firm_id = t.firm_id
			WHERE t.firm_id = :firmId AND t.is_active = 1
			ORDER BY a.name, t.name
			",
			arguments.firmId
		);

		for ( var row in list ) {
			times[ row.name ] = ( structKeyExists( times, row.name ) ? times[ row.name ] : 0 ) + 1;
		}

		for ( var row in list ) {
			// A name is unique only within its area.
			var full  = "#row.area_name#: #row.name#";
			var names = times[ row.name ] > 1 ? [ full, row.name ] : [ row.name, full ];

			if ( len( row.code ) ) {
				names.append( row.code );
			}

			found.append( { "id" : javacast( "long", row.id ), "names" : names } );
		}

		return found;
	}

	/** Active staff, in the same shape. */
	array function staff( required numeric firmId ){
		var found = [];
		var times = {};
		var list  = rows(
			"
			SELECT id, first_name, last_name, COALESCE( preferred_name, '' ) AS preferred_name,
			       COALESCE( initials, '' ) AS initials, COALESCE( email, '' ) AS email
			FROM staff WHERE firm_id = :firmId AND status = 'active' ORDER BY last_name, first_name
			",
			arguments.firmId
		);

		for ( var row in list ) {
			var name = "#row.first_name# #row.last_name#";

			times[ name ] = ( structKeyExists( times, name ) ? times[ name ] : 0 ) + 1;
		}

		for ( var row in list ) {
			var name  = "#row.first_name# #row.last_name#";
			var names = [ name ];

			if ( times[ name ] > 1 && len( row.email ) ) {
				names.prepend( "#name# (#row.email#)" );
			}

			for ( var other in [ len( row.preferred_name ) ? "#row.preferred_name# #row.last_name#" : "", row.initials, row.email ] ) {
				if ( len( other ) ) {
					names.append( other );
				}
			}

			found.append( { "id" : javacast( "long", row.id ), "names" : names } );
		}

		return found;
	}

	/* ----------------------------------------------------------------- undo */

	/**
	 * How many rows in every table point at the records of an import:
	 * "table.column" -> count.
	 *
	 * The tables come from the database's own foreign keys, so a module added
	 * later is counted without a change here.
	 */
	struct function referencesTo( required numeric firmId, required numeric importId ){
		var counts = {};

		for ( var type in variables.TABLES ) {
			for ( var link in queryExecute(
				"
				SELECT table_name AS from_table, column_name AS from_column
				FROM information_schema.key_column_usage
				WHERE table_schema = DATABASE() AND referenced_table_schema = DATABASE()
				  AND referenced_table_name = :target AND referenced_column_name = 'id'
				ORDER BY table_name, column_name
				",
				{ target : { value : variables.TABLES[ type ], cfsqltype : "cf_sql_varchar" } },
				{ returntype : "array" }
			) ) {
				// Names from the database's own catalogue, and still checked: they go into the SQL as they are.
				if ( !reFind( "^[a-z0-9_]+$", link.from_table ) || !reFind( "^[a-z0-9_]+$", link.from_column ) ) {
					throw( type = "DataImports.UnknownTable", message = "Unexpected table name [#link.from_table#]." );
				}

				counts[ "#link.from_table#.#link.from_column#" ] = val( queryExecute(
					"
					SELECT COUNT(*) AS n
					FROM data_import_records r
					JOIN `#link.from_table#` x ON x.`#link.from_column#` = r.record_id
					WHERE r.import_id = :importId AND r.firm_id = :firmId AND r.record_type = :type
					",
					{
						importId : { value : arguments.importId, cfsqltype : "cf_sql_bigint" },
						firmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
						type     : { value : type, cfsqltype : "cf_sql_varchar" }
					},
					{ returntype : "array" }
				)[ 1 ].n );
			}
		}

		return counts;
	}

	/**
	 * Lock every record the import made until the transaction ends, and count
	 * those changed or gone since: { contact, client, matter } -> count. While
	 * they are locked nothing new can be attached to them.
	 */
	struct function lockAndCountChanged( required numeric firmId, required numeric importId ){
		var changed = {};
		var held    = {};

		// All three locked before anything is read without a lock: the first
		// plain read fixes what the rest of the transaction can see.
		for ( var type in [ "matter", "client", "contact" ] ) {
			held[ type ] = {};

			for ( var row in forImport(
				"SELECT t.id, t.version FROM `#variables.TABLES[ type ]#` t
				 JOIN data_import_records r ON r.record_id = t.id AND r.record_type = :type
				 WHERE r.import_id = :importId AND r.firm_id = :firmId AND t.firm_id = :firmId
				 FOR UPDATE",
				arguments.firmId,
				arguments.importId,
				type
			) ) {
				held[ type ][ toString( row.id ) ] = row.version;
			}
		}

		for ( var type in held ) {
			changed[ type ] = 0;

			for ( var record in recordsOf( arguments.firmId, arguments.importId, type ) ) {
				var id = toString( record.record_id );

				if ( !structKeyExists( held[ type ], id ) || held[ type ][ id ] != record.record_version ) {
					changed[ type ]++;
				}
			}
		}

		return changed;
	}

	array function recordsOf( required numeric firmId, required numeric importId, required string type ){
		return forImport(
			"SELECT record_id, record_version, source_row FROM data_import_records
			 WHERE import_id = :importId AND firm_id = :firmId AND record_type = :type ORDER BY id",
			arguments.firmId,
			arguments.importId,
			arguments.type
		);
	}

	/** Delete what the import made. Matters first, then clients: each cascades to its own parts only. */
	function deleteRecords( required numeric firmId, required numeric importId ){
		for ( var type in [ "matter", "client", "contact" ] ) {
			queryExecute(
				"
				DELETE t FROM `#variables.TABLES[ type ]#` t
				JOIN data_import_records r ON r.record_id = t.id AND r.record_type = :type
				WHERE r.import_id = :importId AND r.firm_id = :firmId AND t.firm_id = :firmId
				",
				{
					type     : { value : type, cfsqltype : "cf_sql_varchar" },
					importId : { value : arguments.importId, cfsqltype : "cf_sql_bigint" },
					firmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
				}
			);
		}

		return this;
	}

	/* ------------------------------------------------------------ internals */

	private function loadMatters( required struct found, required numeric firmId, required numeric viewerId ){
		var list = rows(
			"
			SELECT m.id, m.matter_number, m.title, cl.contact_id
			FROM matters m
			LEFT JOIN matter_clients mc ON mc.matter_id = m.id AND mc.firm_id = m.firm_id AND mc.is_primary = 1
			LEFT JOIN clients cl ON cl.id = mc.client_id AND cl.firm_id = m.firm_id
			WHERE m.firm_id = :firmId
			",
			arguments.firmId
		);
		var seen = {};

		for ( var id in variables.matters.visibleIds( arguments.firmId, arguments.viewerId, list.map( ( row ) => row.id ) ) ) {
			seen[ toString( id ) ] = true;
		}

		for ( var row in list ) {
			arguments.found.matterNumbers[ row.matter_number ] = true;

			if ( structKeyExists( seen, toString( row.id ) ) && val( row.contact_id ?: 0 ) > 0 ) {
				arguments.found.matterTitles[ "contact:#row.contact_id#|#variables.planner.plainName( row.title )#" ] = row.matter_number;
			}
		}
	}

	private function addTo( required struct index, required string text, required string id ){
		if ( !len( arguments.text ) ) {
			return;
		}

		var ids = structKeyExists( arguments.index, arguments.text ) ? arguments.index[ arguments.text ] : [];

		if ( !ids.find( arguments.id ) ) {
			ids.append( arguments.id );
		}

		arguments.index[ arguments.text ] = ids;
	}

	private array function rows( required string sql, required numeric firmId ){
		return queryExecute( arguments.sql, { firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" } }, { returntype : "array" } );
	}

	private array function forImport( required string sql, required numeric firmId, required numeric importId, required string type ){
		return queryExecute(
			arguments.sql,
			{
				firmId   : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				importId : { value : arguments.importId, cfsqltype : "cf_sql_bigint" },
				type     : { value : arguments.type, cfsqltype : "cf_sql_varchar" }
			},
			{ returntype : "array" }
		);
	}

}
