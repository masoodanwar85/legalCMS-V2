/**
 * The searches behind a conflict check. Each method looks for one kind of
 * likeness in the firm's own records and returns rows of
 * `{ contactId, matchedName, detail }` (or, for other enquiries,
 * `{ enquiryId, matchedName, detail }`). ConflictService decides what to
 * search for and records what was found.
 *
 * Matching is deliberately generous: a check that shows a lawyer too much is
 * reviewed; one that shows too little is trusted.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	/** Contacts whose current name is this name, ignoring case. */
	array function byName( required numeric firmId, required string name ){
		return run(
			"
			SELECT c.id AS contact_id, c.display_name AS matched_name, '' AS detail
			FROM contacts c
			WHERE c.firm_id = :firmId AND LOWER( c.display_name ) = LOWER( :name )
			",
			{ name : arguments.name },
			arguments.firmId
		);
	}

	/** Organisations whose legal or trading name contains this name. */
	array function byOrganisationName( required numeric firmId, required string name ){
		var like = "%" & escapeLike( arguments.name ) & "%";

		return run(
			"
			SELECT o.contact_id, c.display_name AS matched_name,
			       CONCAT( 'Trading as ', COALESCE( o.trading_name, '' ) ) AS detail
			FROM contact_organisations o
			JOIN contacts c ON c.id = o.contact_id
			WHERE o.firm_id = :firmId AND ( o.legal_name LIKE :legalName OR o.trading_name LIKE :tradingName )
			",
			{ legalName : like, tradingName : like },
			arguments.firmId
		);
	}

	/**
	 * Contacts who once had, or are also known by, this name.
	 *
	 * @kind "previous" or "alias"
	 */
	array function byOtherName( required numeric firmId, required string name, required string kind ){
		return run(
			"
			SELECT n.contact_id, c.display_name AS matched_name, CONCAT( 'Also recorded as ', n.name ) AS detail
			FROM contact_names n
			JOIN contacts c ON c.id = n.contact_id
			WHERE n.firm_id = :firmId AND n.kind = :kind AND LOWER( n.name ) = LOWER( :name )
			",
			{ name : arguments.name, kind : arguments.kind },
			arguments.firmId
		);
	}

	/**
	 * People with the same family name and, when one is given, the same first
	 * initial: "J Citizen" finds "Jane Citizen" and "John Citizen".
	 */
	array function bySimilarName( required numeric firmId, required string familyName, required string givenNames ){
		var sql = "
			SELECT i.contact_id, c.display_name AS matched_name, 'Same family name' AS detail
			FROM contact_individuals i
			JOIN contacts c ON c.id = i.contact_id
			WHERE i.firm_id = :firmId AND LOWER( i.family_name ) = LOWER( :family )";
		var params = { family : arguments.familyName };

		if ( len( arguments.givenNames ) ) {
			sql &= " AND LOWER( LEFT( COALESCE( i.given_names, '' ), 1 ) ) = LOWER( :initial )";
			params[ "initial" ] = left( arguments.givenNames, 1 );
		}

		return run( sql, params, arguments.firmId );
	}

	array function byEmail( required numeric firmId, required string email ){
		return run(
			"
			SELECT e.contact_id, c.display_name AS matched_name, CONCAT( 'Email ', e.email ) AS detail
			FROM contact_emails e
			JOIN contacts c ON c.id = e.contact_id
			WHERE e.firm_id = :firmId AND LOWER( e.email ) = LOWER( :email )
			",
			{ email : arguments.email },
			arguments.firmId
		);
	}

	/** Phone numbers with the same digits, however either was typed. */
	array function byPhoneDigits( required numeric firmId, required string digits ){
		return run(
			"
			SELECT p.contact_id, c.display_name AS matched_name, CONCAT( 'Phone ', p.number ) AS detail
			FROM contact_phones p
			JOIN contacts c ON c.id = p.contact_id
			WHERE p.firm_id = :firmId
			  AND REPLACE( REPLACE( REPLACE( REPLACE( REPLACE( p.number, ' ', '' ), '-', '' ), '(', '' ), ')', '' ), '+', '' ) = :digits
			",
			{ digits : arguments.digits },
			arguments.firmId
		);
	}

	array function byAbn( required numeric firmId, required string abn ){
		return run(
			"
			SELECT o.contact_id, c.display_name AS matched_name, CONCAT( 'ABN ', o.abn ) AS detail
			FROM contact_organisations o
			JOIN contacts c ON c.id = o.contact_id
			WHERE o.firm_id = :firmId AND o.abn = :abn
			",
			{ abn : arguments.abn },
			arguments.firmId
		);
	}

	/**
	 * Contacts related to any of these, in either direction: the spouse of a
	 * matched client, the company a matched person directs.
	 */
	array function relatedTo( required numeric firmId, required array contactIds ){
		if ( arguments.contactIds.isEmpty() ) {
			return [];
		}

		return run(
			"
			SELECT r.related_contact_id AS contact_id, rc.display_name AS matched_name,
			       CONCAT( c.display_name, ' is ', REPLACE( r.relationship, '_', ' ' ), ' of ', rc.display_name ) AS detail
			FROM contact_relationships r
			JOIN contacts c ON c.id = r.contact_id
			JOIN contacts rc ON rc.id = r.related_contact_id
			WHERE r.firm_id = :firmId AND r.contact_id IN ( :ids )
			UNION
			SELECT r.contact_id, c.display_name AS matched_name,
			       CONCAT( c.display_name, ' is ', REPLACE( r.relationship, '_', ' ' ), ' of ', rc.display_name ) AS detail
			FROM contact_relationships r
			JOIN contacts c ON c.id = r.contact_id
			JOIN contacts rc ON rc.id = r.related_contact_id
			WHERE r.firm_id = :sameFirmId AND r.related_contact_id IN ( :relatedIds )
			",
			{
				ids        : { value : arguments.contactIds.toList(), cfsqltype : "cf_sql_bigint", list : true },
				relatedIds : { value : arguments.contactIds.toList(), cfsqltype : "cf_sql_bigint", list : true },
				sameFirmId : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
			},
			arguments.firmId
		);
	}

	/**
	 * Parties of the firm's other enquiries with this name, email or phone:
	 * someone who asked about the other side last month is a conflict too.
	 */
	array function inOtherEnquiries(
		required numeric firmId,
		required numeric enquiryId,
		required string name,
		required string email
	){
		var rows = queryExecute(
			"
			SELECT p.enquiry_id,
			       COALESCE( p.organisation_name, CONCAT_WS( ' ', p.given_names, p.family_name ) ) AS matched_name,
			       CONCAT( 'Named as ', REPLACE( p.role, '_', ' ' ), ' in an enquiry of ', DATE_FORMAT( e.received_at, '%Y-%m-%d' ) ) AS detail
			FROM enquiry_parties p
			JOIN enquiries e ON e.id = p.enquiry_id
			WHERE p.firm_id = :firmId AND p.enquiry_id <> :enquiryId
			  AND ( LOWER( CONCAT_WS( ' ', p.given_names, p.family_name ) ) = LOWER( :personName )
			        OR LOWER( COALESCE( p.organisation_name, '' ) ) = LOWER( :orgName )
			        OR ( :emailGiven = 1 AND LOWER( COALESCE( p.email, '' ) ) = LOWER( :email ) ) )
			",
			{
				firmId    : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" },
				enquiryId : { value : arguments.enquiryId, cfsqltype : "cf_sql_bigint" },
				personName : { value : arguments.name, cfsqltype : "cf_sql_varchar" },
				orgName    : { value : arguments.name, cfsqltype : "cf_sql_varchar" },
				emailGiven : { value : len( arguments.email ) ? 1 : 0, cfsqltype : "cf_sql_integer" },
				email      : { value : arguments.email, cfsqltype : "cf_sql_varchar" }
			},
			{ returntype : "array" }
		);
		var found = [];

		for ( var row in rows ) {
			found.append( {
				"enquiryId"   : val( row.enquiry_id ),
				"matchedName" : row.matched_name,
				"detail"      : row.detail
			} );
		}

		return found;
	}

	/**
	 * The client standing of these contacts, as it is now:
	 * contact id (as a string) -> { clientNumber, status }.
	 */
	struct function clientStanding( required numeric firmId, required array contactIds ){
		var found = {};

		if ( arguments.contactIds.isEmpty() ) {
			return found;
		}

		for ( var row in variables.query
			.from( "clients" )
			.select( [ "contact_id", "client_number", "status" ] )
			.where( "firm_id", arguments.firmId )
			.whereIn( "contact_id", arguments.contactIds )
			.get() ) {
			found[ toString( row.contact_id ) ] = { "clientNumber" : row.client_number, "status" : row.status };
		}

		return found;
	}

	/* ----------------------------------------------------------- internals */

	/**
	 * Run a contact search. The firm id is bound here, so no search can
	 * forget it.
	 */
	private array function run( required string sql, required struct params, required numeric firmId ){
		var bound = {};

		for ( var key in arguments.params ) {
			bound[ key ] = isStruct( arguments.params[ key ] )
				? arguments.params[ key ]
				: { value : arguments.params[ key ], cfsqltype : "cf_sql_varchar" };
		}

		bound[ "firmId" ] = { value : arguments.firmId, cfsqltype : "cf_sql_bigint" };

		var found = [];

		for ( var row in queryExecute( arguments.sql, bound, { returntype : "array" } ) ) {
			found.append( {
				"contactId"   : val( row.contact_id ),
				"matchedName" : row.matched_name,
				"detail"      : structKeyExists( row, "detail" ) && !isNull( row.detail ) ? row.detail : ""
			} );
		}

		return found;
	}

	private string function escapeLike( required string text ){
		return replace( replace( replace( arguments.text, "\", "\\", "all" ), "%", "\%", "all" ), "_", "\_", "all" );
	}

}
