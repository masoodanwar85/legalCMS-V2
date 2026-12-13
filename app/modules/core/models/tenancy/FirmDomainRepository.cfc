/**
 * Persistence for the hostnames that map onto a firm.
 *
 * Exclusive ownership of a hostname is enforced by a unique index in the
 * database. This repository surfaces that collision as a typed error rather
 * than letting a raw driver exception escape.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	variables.TABLE   = "firm_domains";
	variables.COLUMNS = [
		"id",
		"firm_id",
		"domain",
		"is_primary",
		"is_active",
		"created_at",
		"updated_at"
	];

	/**
	 * Attach a hostname to a firm.
	 *
	 * @firmDomain A populated, unsaved FirmDomain carrying an already-normalised domain.
	 *
	 * @throws Tenancy.DomainAlreadyAssigned when the hostname belongs to any firm.
	 */
	core.models.tenancy.FirmDomain function create( required core.models.tenancy.FirmDomain firmDomain ){
		var stamp  = now();
		var result = "";

		try {
			result = variables.query
				.from( variables.TABLE )
				.insert( {
					"firm_id"    : arguments.firmDomain.getFirmId(),
					"domain"     : arguments.firmDomain.getDomain(),
					"is_primary" : arguments.firmDomain.getIsPrimary() ? 1 : 0,
					"is_active"  : arguments.firmDomain.getIsActive() ? 1 : 0,
					"created_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" },
					"updated_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" }
				} );
		} catch ( any e ) {
			// Guards the race the pre-check in FirmService cannot cover.
			if ( !isUniqueViolation( e ) ) {
				rethrow;
			}
			throw(
				type    = "Tenancy.DomainAlreadyAssigned",
				message = "The domain [#arguments.firmDomain.getDomain()#] is already assigned to a firm.",
				detail  = "A domain may belong to exactly one firm. #e.message#"
			);
		}

		arguments.firmDomain.setId( generatedKey( result, variables.TABLE ) );
		arguments.firmDomain.setCreatedAt( stamp );
		arguments.firmDomain.setUpdatedAt( stamp );

		return arguments.firmDomain;
	}

	/**
	 * @return FirmDomain, or null when the hostname is not registered.
	 */
	function findByDomain( required string domain ){
		return toDomainOrNull(
			variables.query
				.from( variables.TABLE )
				.select( variables.COLUMNS )
				.where( "domain", arguments.domain )
				.first()
		);
	}

	boolean function existsByDomain( required string domain ){
		return variables.query
			.from( variables.TABLE )
			.where( "domain", arguments.domain )
			.exists();
	}

	array function findByFirmId( required numeric firmId ){
		return variables.query
			.from( variables.TABLE )
			.select( variables.COLUMNS )
			.where( "firm_id", arguments.firmId )
			.orderBy( "is_primary", "desc" )
			.orderBy( "domain" )
			.get()
			.map( ( row ) => toDomain( row ) );
	}

	/**
	 * @return The firm's primary FirmDomain, or null when none is marked primary.
	 */
	function findPrimaryForFirm( required numeric firmId ){
		return toDomainOrNull(
			variables.query
				.from( variables.TABLE )
				.select( variables.COLUMNS )
				.where( "firm_id", arguments.firmId )
				.where( "is_primary", 1 )
				.first()
		);
	}

	/**
	 * Make one domain the firm's primary, demoting whichever currently holds it.
	 *
	 * Demote first: the database permits only one primary row per firm, so the
	 * reverse order would collide with the unique index.
	 */
	function makePrimary( required numeric firmId, required numeric domainId ){
		var stamp = now();

		variables.query
			.from( variables.TABLE )
			.where( "firm_id", arguments.firmId )
			.where( "id", "!=", arguments.domainId )
			.update( {
				"is_primary" : 0,
				"updated_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" }
			} );

		variables.query
			.from( variables.TABLE )
			.where( "id", arguments.domainId )
			.update( {
				"is_primary" : 1,
				"updated_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" }
			} );

		return this;
	}

	/**
	 * Set or clear the primary flag on a single domain row.
	 *
	 * Lower level than `makePrimary`: the caller owns the ordering, which
	 * matters because only one row per firm may hold the flag.
	 */
	function setPrimaryFlag( required numeric domainId, required boolean isPrimary ){
		variables.query
			.from( variables.TABLE )
			.where( "id", arguments.domainId )
			.update( {
				"is_primary" : arguments.isPrimary ? 1 : 0,
				"updated_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return this;
	}

	function setActive( required numeric domainId, required boolean isActive ){
		variables.query
			.from( variables.TABLE )
			.where( "id", arguments.domainId )
			.update( {
				"is_active"  : arguments.isActive ? 1 : 0,
				"updated_at" : { value : now(), cfsqltype : "cf_sql_timestamp" }
			} );

		return this;
	}

	function delete( required numeric domainId ){
		variables.query.from( variables.TABLE ).where( "id", arguments.domainId ).delete();
		return this;
	}

	core.models.tenancy.FirmDomain function toDomain( required struct row ){
		return wirebox
			.getInstance( "FirmDomain@core" )
			.setId( arguments.row.id )
			.setFirmId( arguments.row.firm_id )
			.setDomain( arguments.row.domain )
			.setIsPrimary( arguments.row.is_primary ? true : false )
			.setIsActive( arguments.row.is_active ? true : false )
			.setCreatedAt( arguments.row.created_at )
			.setUpdatedAt( arguments.row.updated_at );
	}

	private function toDomainOrNull( required struct row ){
		if ( arguments.row.isEmpty() ) {
			return;
		}
		return toDomain( arguments.row );
	}

}
