/**
 * The firm the request is for, as its own administrators see it.
 *
 *     GET   /api/v1/firm    firm.view
 *     PATCH /api/v1/firm    firm.update   { name?, timezone?, locale? }
 *
 * Singular: there is no id in the URL, because the firm is the one the host
 * resolved to. A firm cannot reach another firm through this endpoint even in
 * principle. Status and slug are not editable here; a firm deactivating itself
 * or renaming its own identifier is a platform-admin job.
 */
component extends="core.models.api.ApiHandler" {

	property name="firms" inject="FirmService@core";

	variables.permissions = {
		"show"   : "firm.view",
		"update" : "firm.update"
	};

	function show( event, rc, prc ){
		return respond( event = event, data = present( prc.currentFirm ) );
	}

	function update( event, rc, prc ){
		// `prc.currentFirm` is read fresh on every request, so its version is
		// the one in the database now.
		if ( refuseIfStale( event, rc, prc.currentFirm.getVersion() ) ) {
			return;
		}

		var before  = present( prc.currentFirm );
		var changes = { firmId : prc.currentFirm.getId() };

		for ( var field in [ "name", "timezone", "locale" ] ) {
			if ( structKeyExists( rc, field ) ) {
				changes[ field ] = rc[ field ];
			}
		}

		try {
			var updated = firms.updateFirmProfile( argumentCollection = changes );
		} catch ( any e ) {
			return failFromException( event, e );
		}

		var after = present( updated );

		recordChange( prc, "update", "firm", updated.getId(), before, after );

		return respond( event = event, data = after );
	}

	private struct function present( required core.models.tenancy.Firm firm ){
		var memento = arguments.firm.getMemento();

		memento[ "domains" ] = firms
			.getDomains( arguments.firm.getId() )
			.map( ( d ) => {
				return { "domain" : d.getDomain(), "isPrimary" : d.getIsPrimary(), "isActive" : d.getIsActive() };
			} );

		return memento;
	}

}
