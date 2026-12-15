/**
 * The one-to-one detail rows: `contact_individuals` for a person,
 * `contact_organisations` for an organisation. Keyed by contact id, so there
 * is no id or version of their own; the contact's version covers them.
 */
component singleton extends="core.models.persistence.BaseRepository" {

	variables.KINDS = {
		"individual" : {
			table  : "contact_individuals",
			fields : [
				{ column : "title",          key : "title",         type : "string" },
				{ column : "given_names",    key : "givenNames",    type : "string" },
				{ column : "middle_names",   key : "middleNames",   type : "string" },
				{ column : "family_name",    key : "familyName",    type : "string" },
				{ column : "preferred_name", key : "preferredName", type : "string" },
				{ column : "date_of_birth",  key : "dateOfBirth",   type : "date" },
				{ column : "date_of_death",  key : "dateOfDeath",   type : "date" },
				{ column : "occupation",     key : "occupation",    type : "string" }
			]
		},
		"organisation" : {
			table  : "contact_organisations",
			fields : [
				{ column : "legal_name",        key : "legalName",        type : "string" },
				{ column : "trading_name",      key : "tradingName",      type : "string" },
				{ column : "organisation_type", key : "organisationType", type : "string" },
				{ column : "abn",               key : "abn",              type : "string" },
				{ column : "acn",               key : "acn",              type : "string" }
			]
		}
	};

	/** The field keys a kind has, for the service's validation. */
	array function keysFor( required string kind ){
		return variables.KINDS[ arguments.kind ].fields.map( ( field ) => field.key );
	}

	/**
	 * Details for these contacts of one kind: contact id (as a string) -> struct.
	 */
	struct function detailsFor( required numeric firmId, required string kind, required array contactIds ){
		var found = {};

		if ( arguments.contactIds.isEmpty() ) {
			return found;
		}

		var definition = variables.KINDS[ arguments.kind ];
		var columns    = [ "contact_id" ];

		for ( var field in definition.fields ) {
			columns.append( field.column );
		}

		for ( var row in variables.query
			.from( definition.table )
			.select( columns )
			.where( "firm_id", arguments.firmId )
			.whereIn( "contact_id", arguments.contactIds )
			.get() ) {
			found[ toString( row.contact_id ) ] = toDetail( definition.fields, row );
		}

		return found;
	}

	/**
	 * Write the whole detail row: insert it for a new contact, else update it.
	 *
	 * @data every key of the kind; empty strings are stored as NULL.
	 */
	function save(
		required numeric firmId,
		required numeric contactId,
		required string kind,
		required struct data,
		required boolean isNew
	){
		var definition = variables.KINDS[ arguments.kind ];
		var stamp      = now();
		var columns    = { "updated_at" : { value : stamp, cfsqltype : "cf_sql_timestamp" } };

		for ( var field in definition.fields ) {
			var given = arguments.data[ field.key ] ?: "";

			columns[ field.column ] = {
				value     : given,
				cfsqltype : field.type == "date" ? "cf_sql_date" : "cf_sql_varchar",
				null      : !len( given )
			};
		}

		if ( arguments.isNew ) {
			columns[ "contact_id" ] = arguments.contactId;
			columns[ "firm_id" ]    = arguments.firmId;
			columns[ "created_at" ] = { value : stamp, cfsqltype : "cf_sql_timestamp" };

			variables.query.from( definition.table ).insert( columns );
		} else {
			variables.query
				.from( definition.table )
				.where( "contact_id", arguments.contactId )
				.where( "firm_id", arguments.firmId )
				.update( columns );
		}

		return this;
	}

	/* ----------------------------------------------------------- internals */

	private struct function toDetail( required array fields, required struct row ){
		var detail = {};

		for ( var field in arguments.fields ) {
			var raw = structKeyExists( arguments.row, field.column ) ? arguments.row[ field.column ] : "";

			if ( isNull( raw ) ) {
				raw = "";
			}

			detail[ field.key ] = field.type == "date" && len( raw ) ? dateFormat( raw, "yyyy-mm-dd" ) : raw;
		}

		return detail;
	}

}
