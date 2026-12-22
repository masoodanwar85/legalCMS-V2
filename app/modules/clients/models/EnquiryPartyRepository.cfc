/**
 * The people and organisations named in an enquiry, as typed. Replaced as a
 * list while the enquiry is open; conversion then records the contact and
 * client each prospective client became.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	variables.COLUMNS = [
		{ column : "role",              key : "role" },
		{ column : "kind",              key : "kind" },
		{ column : "given_names",       key : "givenNames" },
		{ column : "family_name",       key : "familyName" },
		{ column : "organisation_name", key : "organisationName" },
		{ column : "date_of_birth",     key : "dateOfBirth", date : true },
		{ column : "email",             key : "email" },
		{ column : "phone",             key : "phone" },
		{ column : "abn",               key : "abn" }
	];

	/** enquiry id (as a string) -> array of parties, in the order given. */
	struct function listFor( required numeric firmId, required array enquiryIds ){
		var found = {};

		if ( arguments.enquiryIds.isEmpty() ) {
			return found;
		}

		var columns = [ "id", "enquiry_id", "contact_id", "client_id" ];

		for ( var definition in variables.COLUMNS ) {
			columns.append( definition.column );
		}

		for ( var row in variables.query
			.from( "enquiry_parties" )
			.select( columns )
			.where( "firm_id", arguments.firmId )
			.whereIn( "enquiry_id", arguments.enquiryIds )
			.orderBy( "id" )
			.get() ) {
			var key = toString( row.enquiry_id );

			if ( !structKeyExists( found, key ) ) {
				found[ key ] = [];
			}

			var list = found[ key ];
			list.append( toParty( row ) );
			found[ key ] = list;
		}

		return found;
	}

	/** Set the enquiry's parties to exactly these. */
	function replaceFor( required numeric firmId, required numeric enquiryId, required array parties ){
		variables.query
			.from( "enquiry_parties" )
			.where( "firm_id", arguments.firmId )
			.where( "enquiry_id", arguments.enquiryId )
			.delete();

		var stamp = now();

		for ( var party in arguments.parties ) {
			var columns = {
				"firm_id"    : arguments.firmId,
				"enquiry_id" : arguments.enquiryId,
				"contact_id" : {
					value     : val( party.contactId ?: 0 ),
					cfsqltype : "cf_sql_bigint",
					null      : val( party.contactId ?: 0 ) <= 0
				},
				"created_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" },
				"updated_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" }
			};

			for ( var definition in variables.COLUMNS ) {
				var text = structKeyExists( party, definition.key ) ? party[ definition.key ] : "";

				columns[ definition.column ] = {
					value     : text,
					cfsqltype : ( definition.date ?: false ) ? "cf_sql_date" : "cf_sql_varchar",
					null      : !len( text )
				};
			}

			variables.query.from( "enquiry_parties" ).insert( columns );
		}

		return this;
	}

	/** Say which existing contact a party is; 0 says none. */
	function setContact( required numeric firmId, required numeric partyId, required numeric contactId ){
		queryExecute(
			"
			UPDATE `enquiry_parties`
			SET `contact_id` = :contactId, `updated_at` = :stamp
			WHERE `id` = :id AND `firm_id` = :firmId
			",
			{
				contactId : { value : arguments.contactId, cfsqltype : "cf_sql_bigint", null : arguments.contactId <= 0 },
				stamp     : { value : now(), cfsqltype : "cf_sql_timestamp" },
				id        : { value : arguments.partyId, cfsqltype : "cf_sql_bigint" },
				firmId    : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
			}
		);

		return this;
	}

	/** Record what a prospective client became on conversion. */
	function setConverted(
		required numeric firmId,
		required numeric partyId,
		required numeric contactId,
		required numeric clientId
	){
		queryExecute(
			"
			UPDATE `enquiry_parties`
			SET `contact_id` = :contactId, `client_id` = :clientId, `updated_at` = :stamp
			WHERE `id` = :id AND `firm_id` = :firmId
			",
			{
				contactId : { value : arguments.contactId, cfsqltype : "cf_sql_bigint" },
				clientId  : { value : arguments.clientId, cfsqltype : "cf_sql_bigint" },
				stamp     : { value : now(), cfsqltype : "cf_sql_timestamp" },
				id        : { value : arguments.partyId, cfsqltype : "cf_sql_bigint" },
				firmId    : { value : arguments.firmId, cfsqltype : "cf_sql_bigint" }
			}
		);

		return this;
	}

	/** How a party is named in a list or a conflict match. */
	string function labelOf( required struct party ){
		if ( arguments.party.kind == "organisation" ) {
			return arguments.party.organisationName;
		}

		return trim( arguments.party.givenNames & " " & arguments.party.familyName );
	}

	private struct function toParty( required struct row ){
		var party = {
			"id"        : javacast( "long", arguments.row.id ),
			"contactId" : textOf( arguments.row, "contact_id" ),
			"clientId"  : textOf( arguments.row, "client_id" )
		};

		for ( var definition in variables.COLUMNS ) {
			var raw = textOf( arguments.row, definition.column );

			party[ definition.key ] = structKeyExists( definition, "date" ) && len( raw ) ? dateFormat( raw, "yyyy-mm-dd" ) : raw;
		}

		party[ "contactId" ] = len( party.contactId ) ? javacast( "long", party.contactId ) : "";
		party[ "clientId" ]  = len( party.clientId ) ? javacast( "long", party.clientId ) : "";
		party[ "label" ]     = labelOf( party );

		return party;
	}

	private string function textOf( required struct row, required string column ){
		var raw = structKeyExists( arguments.row, arguments.column ) ? arguments.row[ arguments.column ] : "";

		if ( isNull( raw ) ) {
			return "";
		}

		return raw;
	}

}
