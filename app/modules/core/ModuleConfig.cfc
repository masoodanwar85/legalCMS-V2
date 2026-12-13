/**
 * LegalCMS Core Module
 *
 * Infrastructure every feature module depends on: tenancy (firms), users,
 * roles and permissions, authentication, the API boundary and the audit log.
 * Core must never depend on a feature module (matters, clients, documents,
 * billing, ...); the dependency arrow always points inwards, towards Core.
 *
 * Implemented so far (Group 1): the module shell and the health endpoint.
 * Tenancy, auth and the API boundary are ported from myCFCMS in later groups.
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
		settings = {};
	}

}
