/**
 * The SQL of a merge: finding likely duplicates, moving what points at one
 * contact to another, and the record that it happened. Table and column names
 * come from ContactMergeRegistry, which only module code can write to.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	property name="registry" inject="ContactMergeRegistry@clients";

	variables.TABLES = { "contact" : "contacts", "client" : "clients" };

	// A contact's own parts, which the merge copies across before they go with it.
	variables.OWN_PARTS = [ "contact_individuals", "contact_organisations", "contact_names", "contact_addresses", "contact_emails", "contact_phones" ];

	/* ----------------------------------------------------------- duplicates */

	/**
	 * Pairs that may be one contact recorded twice: the same name (or a former
	 * name or alias), ABN or ACN. Not a pair whose dates of birth, ABNs or ACNs
	 * differ, or who are recorded as related to each other: those are two.
	 *
	 * @return `[ { lowId, highId, reason } ]`, by name; `reason` is "number" or "name"
	 */
	array function likelyPairs( required numeric firmId, required numeric limit ){
		var params = { limit : { value : arguments.limit, cfsqltype : "cf_sql_integer" } };

		for ( var name in [ "a", "b", "c", "d", "e", "f" ] ) {
			params[ "firm_" & name ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };
		}

		// Letters and digits only, so "J. Smith-Lee" is "J Smith Lee", and a
		// company is itself however its "Pty Ltd" was typed.
		return queryExecute(
			"
			WITH spelt AS (
				SELECT c.id, c.display_name AS name FROM contacts c WHERE c.firm_id = :firm_a
				UNION ALL
				SELECT n.contact_id, n.name FROM contact_names n WHERE n.firm_id = :firm_b
				UNION ALL
				SELECT i.contact_id, CONCAT_WS( ' ', i.given_names, i.family_name ) FROM contact_individuals i WHERE i.firm_id = :firm_c
			),
			plain AS (
				SELECT DISTINCT id, REGEXP_REPLACE( REGEXP_REPLACE( LOWER( name ), '[^[:alnum:]]+', '' ), '(proprietary|pty)?(limited|ltd)$', '' ) AS known_as FROM spelt
			),
			numbered AS (
				SELECT o.contact_id AS id, CONCAT( 'abn', o.abn ) AS known_as FROM contact_organisations o WHERE o.firm_id = :firm_d AND o.abn <> ''
				UNION ALL
				SELECT o.contact_id, CONCAT( 'acn', o.acn ) FROM contact_organisations o WHERE o.firm_id = :firm_e AND o.acn <> ''
			),
			paired AS (
				SELECT x.id AS low_id, y.id AS high_id, 'name' AS reason FROM plain x JOIN plain y ON y.known_as = x.known_as AND y.id > x.id WHERE x.known_as <> ''
				UNION ALL
				SELECT x.id, y.id, 'number' FROM numbered x JOIN numbered y ON y.known_as = x.known_as AND y.id > x.id
			)
			SELECT p.low_id, p.high_id, MAX( p.reason ) AS reason, MIN( low.sort_name ) AS sort_name
			FROM paired p
			JOIN contacts low ON low.id = p.low_id AND low.firm_id = :firm_f
			JOIN contacts high ON high.id = p.high_id AND high.firm_id = low.firm_id AND high.kind = low.kind
			LEFT JOIN contact_individuals li ON li.contact_id = low.id
			LEFT JOIN contact_individuals hi ON hi.contact_id = high.id
			LEFT JOIN contact_organisations lo ON lo.contact_id = low.id
			LEFT JOIN contact_organisations ho ON ho.contact_id = high.id
			WHERE ( li.date_of_birth IS NULL OR hi.date_of_birth IS NULL OR li.date_of_birth = hi.date_of_birth )
			  AND ( COALESCE( lo.abn, '' ) = '' OR COALESCE( ho.abn, '' ) = '' OR lo.abn = ho.abn )
			  AND ( COALESCE( lo.acn, '' ) = '' OR COALESCE( ho.acn, '' ) = '' OR lo.acn = ho.acn )
			  AND NOT EXISTS ( SELECT 1 FROM contact_relationships r
			                   WHERE r.firm_id = low.firm_id
			                     AND ( ( r.contact_id = low.id AND r.related_contact_id = high.id ) OR ( r.contact_id = high.id AND r.related_contact_id = low.id ) ) )
			GROUP BY p.low_id, p.high_id
			ORDER BY sort_name, p.low_id, p.high_id
			LIMIT :limit
			",
			params,
			{ returntype : "array" }
		).map( function( row ){
			return { "lowId" : javacast( "long", row.low_id ), "highId" : javacast( "long", row.high_id ), "reason" : row.reason };
		} );
	}

	/* ---------------------------------------------------------------- moving */

	/**
	 * Lock both contacts, their client records, and what those clients may have
	 * that can become unchangeable (a draft bill being issued right now), until
	 * the transaction ends. Nothing new can be attached to either meanwhile.
	 */
	function lock( required numeric firmId, required array contactIds ){
		lockRows( "contacts", "id", arguments.firmId, arguments.contactIds );

		var clientIds = lockRows( "clients", "contact_id", arguments.firmId, arguments.contactIds );

		if ( clientIds.len() ) {
			for ( var link in registry.linksTo( "client" ) ) {
				if ( len( link.fixedWhen ) ) {
					lockRows( link.table, link.column, arguments.firmId, clientIds );
				}
			}
		}

		return this;
	}

	/** Whether anything that may never change names this client: an issued bill, a payment, a trust ledger. */
	boolean function hasFixedRecords( required numeric firmId, required numeric clientId ){
		for ( var link in registry.linksTo( "client" ) ) {
			if ( len( link.fixedWhen ) && countWhere( link, "x.`#link.column#` = :fromId AND ( #link.fixedWhen# )", arguments.firmId, arguments.clientId ) > 0 ) {
				return true;
			}
		}

		return false;
	}

	/**
	 * Whether both are named in the same place, so that one of the two would
	 * be left over, or would end up opposite itself, once they are one.
	 *
	 * @type "contact" or "client"
	 */
	boolean function wouldCollide( required numeric firmId, required string type, required numeric fromId, required numeric intoId ){
		for ( var link in registry.linksTo( arguments.type ) ) {
			if ( !link.onceIn.isEmpty() ) {
				var same = link.onceIn.map( ( column ) => "y.`#column#` = x.`#column#`" ).toList( " AND " );

				if ( countWhere( link, "x.`#link.column#` = :fromId AND EXISTS ( SELECT 1 FROM `#link.table#` y WHERE y.firm_id = x.firm_id AND y.`#link.column#` = :intoId AND #same# )", arguments.firmId, arguments.fromId, arguments.intoId ) > 0 ) {
					return true;
				}
			}

			if ( len( link.apart ) && countWhere( link, "( x.`#link.column#` = :fromId AND x.`#link.apart#` = :intoId ) OR ( x.`#link.column#` = :intoId AND x.`#link.apart#` = :fromId )", arguments.firmId, arguments.fromId, arguments.intoId ) > 0 ) {
				return true;
			}
		}

		return false;
	}

	/** Whether they are on opposite sides of something, by the rules other modules registered. */
	boolean function areOpposed( required numeric firmId, required numeric contactId, required numeric otherId ){
		for ( var sql in registry.clashQueries() ) {
			for ( var pair in [ [ arguments.contactId, arguments.otherId ], [ arguments.otherId, arguments.contactId ] ] ) {
				var found = queryExecute(
					sql & " LIMIT 1",
					{
						firmId  : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
						oneId   : { value : pair[ 1 ], cfsqltype : "cf_sql_bigint" },
						otherId : { value : pair[ 2 ], cfsqltype : "cf_sql_bigint" }
					}
				);

				if ( found.recordCount ) {
					return true;
				}
			}
		}

		return false;
	}

	/**
	 * Point everything registered at `intoId` instead of `fromId`.
	 *
	 * @return the ids of the rows changed: `{ "table.column" : [ ids ] }`
	 */
	struct function move( required numeric firmId, required string type, required numeric fromId, required numeric intoId ){
		var moved = {};

		for ( var link in registry.linksTo( arguments.type ) ) {
			var ids = lockRows( link.table, link.column, arguments.firmId, [ arguments.fromId ] );

			if ( ids.isEmpty() ) {
				continue;
			}

			queryExecute(
				"UPDATE `#link.table#` SET `#link.column#` = :intoId WHERE firm_id = :firmId AND `#link.column#` = :fromId",
				{
					intoId : { value : arguments.intoId, cfsqltype : "cf_sql_bigint" },
					firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
					fromId : { value : arguments.fromId, cfsqltype : "cf_sql_bigint" }
				}
			);
			moved[ link.table & "." & link.column ] = ids;
		}

		return moved;
	}

	/**
	 * Drop the relationships and authorities of the contact going that the
	 * one staying already has, word for word: the pair may only be recorded once.
	 * Call only when `repeatsDiffer` is false.
	 */
	function dropRepeats( required numeric firmId, required numeric fromId, required numeric intoId ){
		for ( var repeat in repeatable() ) {
			queryExecute( "DELETE x " & repeatSql( repeat ), repeatParams( arguments.firmId, arguments.fromId, arguments.intoId ) );
		}

		return this;
	}

	/** Whether both have the same relationship or authority with different details, of which only one could be kept. */
	boolean function repeatsDiffer( required numeric firmId, required numeric fromId, required numeric intoId ){
		for ( var repeat in repeatable() ) {
			var same = repeat.details.map( ( column ) => "x.`#column#` <=> y.`#column#`" ).toList( " AND " );

			if ( queryExecute( "SELECT 1 #repeatSql( repeat )# AND NOT ( #same# ) LIMIT 1", repeatParams( arguments.firmId, arguments.fromId, arguments.intoId ) ).recordCount ) {
				return true;
			}
		}

		return false;
	}

	/**
	 * What still points at a record, from the database's own foreign keys:
	 * `[ "table.column" ]`. Deleting it would silently delete or blank these.
	 */
	array function stillPointingAt( required numeric firmId, required string type, required numeric id ){
		var left = [];

		for ( var link in foreignKeysTo( arguments.type ) ) {
			if ( arguments.type == "contact" && variables.OWN_PARTS.find( link.table ) ) {
				continue;
			}

			if ( countWhere( link, "x.`#link.column#` = :fromId", arguments.firmId, arguments.id ) > 0 ) {
				left.append( link.table & "." & link.column );
			}
		}

		return left;
	}

	/** Every foreign key to `contacts` or `clients` but a contact's own parts: `[ { table, column } ]`. */
	array function foreignKeysTo( required string type ){
		var target = variables.TABLES[ arguments.type ];
		var parts  = variables.OWN_PARTS;

		return queryExecute(
			"SELECT table_name AS from_table, column_name AS from_column
			 FROM information_schema.key_column_usage
			 WHERE table_schema = DATABASE() AND referenced_table_schema = DATABASE()
			   AND referenced_table_name = :target AND referenced_column_name = 'id'
			 ORDER BY table_name, column_name",
			{ target : { value : target, cfsqltype : "cf_sql_varchar" } },
			{ returntype : "array" }
		).map( function( row ){
			return { "table" : row.from_table, "column" : row.from_column };
		} ).filter( ( link ) => !parts.find( link.table ) );
	}

	/* --------------------------------------------------------------- history */

	function record( required numeric firmId, required numeric keptId, required struct gone, required string clientNumber, required struct user ){
		variables.query
			.from( "contact_merges" )
			.insert( {
				"firm_id"            : arguments.firmId,
				"kept_contact_id"    : arguments.keptId,
				"gone_contact_id"    : arguments.gone.id,
				"gone_name"          : arguments.gone.displayName,
				"gone_client_number" : { value : arguments.clientNumber, cfsqltype : "cf_sql_varchar", null : !len( arguments.clientNumber ) },
				"merged_by_user_id"  : arguments.user.id,
				"merged_by_name"     : left( arguments.user.name, 150 ),
				"created_at"         : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return this;
	}

	/** The contacts folded into this one, oldest first. */
	array function mergedInto( required numeric firmId, required numeric contactId ){
		return variables.query
			.from( "contact_merges" )
			.select( [ "gone_name", "gone_client_number", "merged_by_name", "created_at" ] )
			.where( "firm_id", arguments.firmId )
			.where( "kept_contact_id", arguments.contactId )
			.orderBy( "id" )
			.get()
			.map( function( row ){
				return {
					"name"         : row.gone_name,
					"clientNumber" : row.gone_client_number ?: "",
					"mergedBy"     : row.merged_by_name,
					"mergedAt"     : dateTimeFormat( row.created_at, "iso" )
				};
			} );
	}

	/** Whether a merged-away client had this number: it must keep leading to them. */
	boolean function isRetiredNumber( required numeric firmId, required string clientNumber ){
		return variables.query
			.from( "contact_merges" )
			.where( "firm_id", arguments.firmId )
			.where( "gone_client_number", arguments.clientNumber )
			.count() > 0;
	}

	/* ------------------------------------------------------------- internals */

	/** What the database allows once per pair of contacts and kind, and the details a repeat may differ in. */
	private array function repeatable(){
		var relationship = [ "description" ];
		var authority    = [ "evidence", "valid_from", "valid_to" ];

		return [
			{ table : "contact_relationships", mine : "contact_id", other : "related_contact_id", kind : "relationship", details : relationship },
			{ table : "contact_relationships", mine : "related_contact_id", other : "contact_id", kind : "relationship", details : relationship },
			{ table : "contact_authorities", mine : "organisation_contact_id", other : "person_contact_id", kind : "authority_type", details : authority },
			{ table : "contact_authorities", mine : "person_contact_id", other : "organisation_contact_id", kind : "authority_type", details : authority }
		];
	}

	private string function repeatSql( required struct repeat ){
		var its = arguments.repeat;

		return "FROM `#its.table#` x
			JOIN `#its.table#` y ON y.firm_id = x.firm_id AND y.`#its.mine#` = :intoId
			     AND y.`#its.other#` = x.`#its.other#` AND y.`#its.kind#` = x.`#its.kind#`
			WHERE x.firm_id = :firmId AND x.`#its.mine#` = :fromId";
	}

	private struct function repeatParams( required numeric firmId, required numeric fromId, required numeric intoId ){
		return {
			intoId : { value : arguments.intoId, cfsqltype : "cf_sql_bigint" },
			firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
			fromId : { value : arguments.fromId, cfsqltype : "cf_sql_bigint" }
		};
	}

	/** Lock the firm's rows whose column holds one of these ids. @return their own ids */
	private array function lockRows( required string table, required string column, required numeric firmId, required array ids ){
		return queryExecute(
			"SELECT id FROM `#arguments.table#` WHERE firm_id = :firmId AND `#arguments.column#` IN ( :ids ) ORDER BY id FOR UPDATE",
			{
				firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				ids    : { value : arguments.ids.toList(), cfsqltype : "cf_sql_bigint", list : true }
			},
			{ returntype : "array" }
		).map( ( row ) => javacast( "long", row.id ) );
	}

	private numeric function countWhere( required struct link, required string where, required numeric firmId, required numeric fromId, numeric intoId = 0 ){
		if ( !reFind( "^[a-z0-9_]+$", arguments.link.table ) || !reFind( "^[a-z0-9_]+$", arguments.link.column ) ) {
			throw( type = "ContactMerge.UnknownTable", message = "Unexpected table name [#arguments.link.table#]." );
		}

		var params = {
			firmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
			fromId : { value : arguments.fromId, cfsqltype : "cf_sql_bigint" }
		};

		if ( arguments.intoId ) {
			params[ "intoId" ] = { value : arguments.intoId, cfsqltype : "cf_sql_bigint" };
		}

		return val( queryExecute( "SELECT COUNT(*) AS n FROM `#arguments.link.table#` x WHERE x.firm_id = :firmId AND ( #arguments.where# )", params ).n );
	}

}
