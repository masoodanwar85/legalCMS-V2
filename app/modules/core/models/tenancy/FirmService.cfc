/**
 * Tenant administration: the use cases that create and configure a firm.
 *
 * This is the layer handlers, API endpoints and CLI tasks call. It validates,
 * normalises and orchestrates; it renders nothing and knows no HTTP. Keeping
 * it free of presentation is what lets the same method back a REST endpoint,
 * a seed and a platform-admin task.
 */
component singleton accessors="true" {

	property name="firmRepository"         inject="FirmRepository@core";
	property name="slugifier"        inject="Slugifier@core";
	property name="firmDomainRepository"   inject="FirmDomainRepository@core";
	property name="firmSettingsRepository" inject="FirmSettingsRepository@core";
	property name="domainNormalizer"       inject="DomainNormalizer@core";
	property name="wirebox"                inject="wirebox";

	/**
	 * Create a tenant.
	 *
	 * @name     Human-readable firm name.
	 * @slug     Stable machine identifier. Derived from the name when omitted.
	 * @status   `active` or `inactive`.
	 * @timezone Olson timezone used when presenting this firm's content.
	 * @locale   Default locale for this firm.
	 *
	 * @throws Tenancy.InvalidFirm       when a required value is missing or malformed.
	 * @throws Tenancy.SlugAlreadyTaken  when the slug is in use.
	 */
	core.models.tenancy.Firm function createFirm(
		required string name,
		string slug     = "",
		string status   = "active",
		string timezone = "Australia/Sydney",
		string locale   = "en_AU"
	){
		var firmName = trim( arguments.name );

		if ( !len( firmName ) ) {
			throw( type = "Tenancy.InvalidFirm", message = "A firm requires a name.", extendedInfo = "name" );
		}

		var firmSlug = len( trim( arguments.slug ) ) ? slugify( arguments.slug ) : slugify( firmName );

		if ( !len( firmSlug ) ) {
			throw(
				type    = "Tenancy.InvalidFirm",
				message = "Could not derive a usable slug from [#firmName#]. Provide one explicitly.",
				extendedInfo = "slug"
			);
		}

		if ( !isValidStatus( arguments.status ) ) {
			throw(
				type    = "Tenancy.InvalidFirm",
				message = "Unknown firm status [#arguments.status#]. Expected `active` or `inactive`.",
				extendedInfo = "status"
			);
		}

		// Cheap, readable failure for the common case. The unique index in the
		// database is what actually guarantees it.
		if ( firmRepository.existsBySlug( firmSlug ) ) {
			throw(
				type    = "Tenancy.SlugAlreadyTaken",
				message = "The firm slug [#firmSlug#] is already in use."
			);
		}

		var firm = wirebox
			.getInstance( "Firm@core" )
			.setName( firmName )
			.setSlug( firmSlug )
			.setStatus( arguments.status )
			.setTimezone( trim( arguments.timezone ) )
			.setLocale( trim( arguments.locale ) );

		return firmRepository.create( firm );
	}

	/**
	 * Change what a firm may change about itself: its display name, timezone
	 * and locale. Slug and status are deliberately absent; see FirmApi.
	 *
	 * @throws Tenancy.FirmNotFound
	 * @throws Tenancy.InvalidFirm when a value is empty or not recognised.
	 */
	core.models.tenancy.Firm function updateFirmProfile(
		required numeric firmId,
		string name,
		string timezone,
		string locale
	){
		var firm = firmRepository.findById( arguments.firmId );

		if ( isNull( firm ) ) {
			throw( type = "Tenancy.FirmNotFound", message = "No firm with id [#arguments.firmId#]." );
		}

		if ( !isNull( arguments.name ) ) {
			if ( !len( trim( arguments.name ) ) ) {
				throw( type = "Tenancy.InvalidFirm", message = "A firm requires a name.", extendedInfo = "name" );
			}
			firm.setName( trim( arguments.name ) );
		}

		if ( !isNull( arguments.timezone ) ) {
			if ( !isKnownTimezone( trim( arguments.timezone ) ) ) {
				throw( type = "Tenancy.InvalidFirm", message = "[#arguments.timezone#] is not a known timezone, e.g. Australia/Sydney.", extendedInfo = "timezone" );
			}
			firm.setTimezone( trim( arguments.timezone ) );
		}

		if ( !isNull( arguments.locale ) ) {
			// Shape only. A full list would be the JVM's, which changes with it.
			if ( !reFind( "^[a-z]{2,3}(_[A-Z]{2})?$", trim( arguments.locale ) ) ) {
				throw( type = "Tenancy.InvalidFirm", message = "[#arguments.locale#] is not a locale, e.g. en_AU.", extendedInfo = "locale" );
			}
			firm.setLocale( trim( arguments.locale ) );
		}

		return firmRepository.update( firm );
	}

	/**
	 * An IANA zone the JVM knows, so a date can actually be shown in it.
	 */
	boolean function isKnownTimezone( required string zone ){
		return createObject( "java", "java.time.ZoneId" ).getAvailableZoneIds().contains( arguments.zone );
	}

	/**
	 * Attach a hostname to a firm.
	 *
	 * The first domain a firm receives becomes its primary automatically —
	 * a firm with domains but no primary has no canonical URL to build links from.
	 *
	 * @firmId    The owning firm.
	 * @domain    Hostname; normalised before it is stored.
	 * @isPrimary Force this domain to be the canonical one.
	 * @isActive  Whether the domain should serve traffic.
	 *
	 * @throws Tenancy.FirmNotFound          when the firm does not exist.
	 * @throws Tenancy.InvalidDomain         when the hostname is unusable.
	 * @throws Tenancy.DomainAlreadyAssigned when the hostname belongs to any firm.
	 */
	core.models.tenancy.FirmDomain function addDomain(
		required numeric firmId,
		required string domain,
		boolean isPrimary = false,
		boolean isActive  = true
	){
		var firm = firmRepository.findById( arguments.firmId );

		if ( isNull( firm ) ) {
			throw( type = "Tenancy.FirmNotFound", message = "No firm with id [#arguments.firmId#]." );
		}

		var host = domainNormalizer.normalize( arguments.domain );

		if ( !len( host ) ) {
			throw(
				type    = "Tenancy.InvalidDomain",
				message = "[#arguments.domain#] is not a usable hostname."
			);
		}

		if ( firmDomainRepository.existsByDomain( host ) ) {
			throw(
				type    = "Tenancy.DomainAlreadyAssigned",
				message = "The domain [#host#] is already assigned to a firm.",
				detail  = "A domain may belong to exactly one firm."
			);
		}

		var isFirstDomain = !firmDomainRepository.findByFirmId( arguments.firmId ).len();
		var makeItPrimary = arguments.isPrimary || isFirstDomain;

		// Clear the existing primary first; only one row per firm may hold the flag.
		if ( makeItPrimary ) {
			var current = firmDomainRepository.findPrimaryForFirm( arguments.firmId );
			if ( !isNull( current ) ) {
				firmDomainRepository.setPrimaryFlag( current.getId(), false );
			}
		}

		var firmDomain = wirebox
			.getInstance( "FirmDomain@core" )
			.setFirmId( arguments.firmId )
			.setDomain( host )
			.setIsPrimary( makeItPrimary )
			.setIsActive( arguments.isActive );

		return firmDomainRepository.create( firmDomain );
	}

	array function getDomains( required numeric firmId ){
		return firmDomainRepository.findByFirmId( arguments.firmId );
	}

	/**
	 * Promote an existing domain to be the firm's canonical hostname.
	 *
	 * @throws Tenancy.DomainNotFound when the domain is not owned by that firm.
	 */
	function makeDomainPrimary( required numeric firmId, required string domain ){
		var host       = domainNormalizer.normalize( arguments.domain );
		var firmDomain = firmDomainRepository.findByDomain( host );

		if ( isNull( firmDomain ) || firmDomain.getFirmId() != arguments.firmId ) {
			throw(
				type    = "Tenancy.DomainNotFound",
				message = "Firm [#arguments.firmId#] does not own the domain [#host#]."
			);
		}

		firmDomainRepository.makePrimary( arguments.firmId, firmDomain.getId() );

		return this;
	}

	/**
	 * Write one tenant setting.
	 *
	 * @throws Tenancy.FirmNotFound     when the firm does not exist.
	 * @throws Tenancy.InvalidSetting   when the key is empty.
	 */
	core.models.tenancy.FirmSetting function setSetting(
		required numeric firmId,
		required string key,
		string value = ""
	){
		var settingKey = trim( arguments.key );

		if ( !len( settingKey ) ) {
			throw( type = "Tenancy.InvalidSetting", message = "A setting requires a key." );
		}

		if ( isNull( firmRepository.findById( arguments.firmId ) ) ) {
			throw( type = "Tenancy.FirmNotFound", message = "No firm with id [#arguments.firmId#]." );
		}

		return firmSettingsRepository.put( arguments.firmId, settingKey, arguments.value );
	}

	string function getSetting(
		required numeric firmId,
		required string key,
		string defaultValue = ""
	){
		return firmSettingsRepository.getValue( arguments.firmId, trim( arguments.key ), arguments.defaultValue );
	}

	struct function getSettings( required numeric firmId ){
		return firmSettingsRepository.getAllForFirm( arguments.firmId );
	}

	array function getAllFirms(){
		return firmRepository.findAll();
	}

	function getFirmById( required numeric firmId ){
		return firmRepository.findById( arguments.firmId );
	}

	function getFirmBySlug( required string slug ){
		return firmRepository.findBySlug( arguments.slug );
	}

	boolean function isValidStatus( required string status ){
		// `listFindNoCase` rather than a member call on an array literal.
		// ColdFusion 2025 parses `[ "a", "b" ].findNoCase( x )`; 2023 does not,
		// and fails to compile the whole component with an error pointing at
		// whatever follows rather than at the literal.
		return listFindNoCase( "active,inactive", arguments.status ) > 0;
	}

	/**
	 * Lower-case, hyphen-separated, alphanumeric.
	 */
	string function slugify( required string value ){
		// Delegated: five copies of this each dropped accented
		// characters instead of transliterating them.
		return slugifier.slugify( arguments.value );
	}

}
