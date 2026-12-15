/**
 * Persistence for tenant firms.
 *
 * The repository is the only place that knows the `firms` table exists.
 * It speaks entities in and entities out, so the service layer above it can be
 * reused unchanged by the REST API, scheduled tasks and tests.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	variables.TABLE   = "firms";
	variables.COLUMNS = [
		"id",
		"name",
		"slug",
		"status",
		"timezone",
		"locale",
		"version",
		"created_at",
		"updated_at"
	];

	/**
	 * Insert a new firm and return it with its generated id.
	 *
	 * @firm A populated, unsaved Firm.
	 *
	 * @throws Tenancy.SlugAlreadyTaken when another firm already uses the slug.
	 */
	core.models.tenancy.Firm function create( required core.models.tenancy.Firm firm ){
		var stamp  = now();
		var result = "";

		try {
			result = variables.query
				.from( variables.TABLE )
				.insert( {
					"name"       : arguments.firm.getName(),
					"slug"       : arguments.firm.getSlug(),
					"status"     : arguments.firm.getStatus(),
					"timezone"   : arguments.firm.getTimezone(),
					"locale"     : arguments.firm.getLocale(),
					"created_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" },
					"updated_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" }
				} );
		} catch ( any e ) {
			// Guards the race the pre-check in FirmService cannot cover.
			if ( !isUniqueViolation( e ) ) {
				rethrow;
			}
			throw(
				type    = "Tenancy.SlugAlreadyTaken",
				message = "The firm slug [#arguments.firm.getSlug()#] is already in use.",
				detail  = e.message
			);
		}

		arguments.firm.setId( generatedKey( result, variables.TABLE ) );
		arguments.firm.setCreatedAt( stamp );
		arguments.firm.setUpdatedAt( stamp );

		return arguments.firm;
	}

	/**
	 * Persist changes to an existing firm.
	 */
	core.models.tenancy.Firm function update( required core.models.tenancy.Firm firm ){
		var stamp = now();

		// Refused as `Persistence.Stale` if the row moved on since it was read.
		var version = updateVersioned(
			table   = variables.TABLE,
			id      = arguments.firm.getId(),
			version = arguments.firm.getVersion(),
			values  = {
				"name"       : arguments.firm.getName(),
				"slug"       : arguments.firm.getSlug(),
				"status"     : arguments.firm.getStatus(),
				"timezone"   : arguments.firm.getTimezone(),
				"locale"     : arguments.firm.getLocale(),
				"updated_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" }
			}
		);

		arguments.firm.setVersion( version );
		arguments.firm.setUpdatedAt( stamp );

		return arguments.firm;
	}

	/**
	 * @return Firm, or null when no firm has that id.
	 */
	function findById( required numeric id ){
		return toFirmOrNull(
			variables.query
				.from( variables.TABLE )
				.select( variables.COLUMNS )
				.where( "id", arguments.id )
				.first()
		);
	}

	/**
	 * @return Firm, or null when no firm has that slug.
	 */
	function findBySlug( required string slug ){
		return toFirmOrNull(
			variables.query
				.from( variables.TABLE )
				.select( variables.COLUMNS )
				.where( "slug", arguments.slug )
				.first()
		);
	}

	boolean function existsBySlug( required string slug ){
		return variables.query
			.from( variables.TABLE )
			.where( "slug", arguments.slug )
			.exists();
	}

	/**
	 * The lookup behind tenant resolution.
	 *
	 * Both the domain and the firm must be usable: an inactive domain, or a
	 * domain on an inactive firm, resolves to nothing. That is what lets an
	 * operator take a client offline without deleting any data.
	 *
	 * @domain An already-normalised hostname.
	 *
	 * @return Firm, or null.
	 */
	function findActiveByDomain( required string domain ){
		return toFirmOrNull(
			variables.query
				.from( "firm_domains AS d" )
				.join( "firms AS s", "s.id", "d.firm_id" )
				.select( variables.COLUMNS.map( ( c ) => "s.#c#" ) )
				.where( "d.domain", arguments.domain )
				.where( "d.is_active", 1 )
				.where( "s.status", "active" )
				.first()
		);
	}

	array function findAll(){
		return variables.query
			.from( variables.TABLE )
			.select( variables.COLUMNS )
			.orderBy( "name" )
			.get()
			.map( ( row ) => toFirm( row ) );
	}

	/**
	 * Map a result row onto a Firm entity.
	 */
	core.models.tenancy.Firm function toFirm( required struct row ){
		return wirebox
			.getInstance( "Firm@core" )
			.setId( arguments.row.id )
			.setName( arguments.row.name )
			.setSlug( arguments.row.slug )
			.setStatus( arguments.row.status )
			.setTimezone( arguments.row.timezone )
			.setLocale( arguments.row.locale )
			.setVersion( arguments.row.version )
			.setCreatedAt( arguments.row.created_at )
			.setUpdatedAt( arguments.row.updated_at );
	}

	private function toFirmOrNull( required struct row ){
		if ( arguments.row.isEmpty() ) {
			return;
		}
		return toFirm( arguments.row );
	}

}
