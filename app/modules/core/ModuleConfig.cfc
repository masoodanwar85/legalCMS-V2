/**
 * LegalCMS Core Module
 *
 * Infrastructure every feature module depends on: tenancy (firms), users,
 * roles and permissions, authentication, the API boundary and the audit log.
 * Core must never depend on a feature module (matters, clients, documents,
 * billing, ...); the dependency arrow always points inwards, towards Core.
 *
 * Implemented so far:
 *   Group 1: the module shell and the health endpoint.
 *   Group 2: tenancy (firms, firm domains, firm settings, host resolution and
 *            the request-scoped TenantContext), ported from myCFCMS.
 * Users, roles, auth and the API boundary follow in Group 3.
 */
component {

	this.title       = "LegalCMS Core";
	this.author      = "LegalCMS";
	this.description = "Core infrastructure for the legal practice management system.";
	this.version     = "0.1.0";

	// Gives us the `core.` mapping and `@core` WireBox namespace.
	this.cfmapping      = "core";
	this.modelNamespace = "core";
	this.autoMapModels  = true;

	// Core is infrastructure, not a routable area. Its routes are claimed in
	// app/config/Router.cfc under /api/v1.
	this.entryPoint        = "";
	this.inheritEntryPoint = false;

	this.dependencies = [ "qb" ];

	function configure(){
		settings = {
			// Hosts that are never a firm. A request on one resolves to no tenant
			// without touching the database, which is what lets the health check
			// answer on http://127.0.0.1:8600 before any migration has run.
			// Firms are reached on their own host, e.g. demo.localhost:8600.
			"ignoredDomains" : [ "127.0.0.1", "localhost", "::1" ]
		};

		/**
		 * Feature modules can listen to these instead of re-resolving the firm.
		 */
		interceptorSettings = {
			customInterceptionPoints : [ "onTenantResolved", "onTenantNotResolved" ]
		};

		interceptors = [
			{
				class : "#moduleMapping#.interceptors.TenantInterceptor",
				name  : "TenantInterceptor"
			}
		];
	}

}
