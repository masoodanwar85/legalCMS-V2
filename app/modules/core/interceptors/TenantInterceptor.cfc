/**
 * Establishes the tenant for every request, once, before any handler runs.
 *
 *   Request → resolve domain → find firm → TenantContext → execute request
 *
 * This is the only place tenant resolution is triggered. Handlers never look at
 * the host, and no feature module needs to know how a tenant is identified.
 *
 * An unresolved domain is not an error here. Some endpoints (the health
 * check) need no firm, so the request continues with an empty context and announces
 * `onTenantNotResolved`; refusing firm-scoped API calls on an unknown host is
 * the API boundary's job (Group 3), not this interceptor's.
 */
component extends="coldbox.system.Interceptor" {

	property name="tenantResolver" inject="TenantResolver@core";
	property name="tenantContext"  inject="TenantContext@core";

	function configure(){
	}

	/**
	 * Runs before the executing event, so `prc.currentFirm` and TenantContext
	 * are already populated by the time any handler or view is reached.
	 */
	function preProcess( event, interceptData, rc, prc ){
		// Threads are pooled and `request` is not guaranteed clean; never let a
		// previous request's tenant leak into this one.
		tenantContext.clear();

		var firm = tenantResolver.resolveFromEvent( arguments.event );

		if ( isNull( firm ) ) {
			announce( "onTenantNotResolved", { domain : tenantResolver.getRequestDomain( arguments.event ) } );
			return;
		}

		tenantContext.setCurrentTenant( firm );

		// Convenience for views and handlers; TenantContext stays the source of truth.
		arguments.prc.currentFirm = firm;

		announce( "onTenantResolved", { firm : firm } );
	}

}
