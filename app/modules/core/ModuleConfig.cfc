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
 *   Group 3: users, roles and permissions, token sign-in, the API boundary
 *            (ApiHandler), the change log and the API route registry.
 *   Group 4: the endpoints the Vue admin screens need: roles, the permission
 *            catalogue, a user's roles, and the current firm.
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

	this.dependencies = [ "qb", "BCrypt" ];

	function configure(){
		settings = {
			// Hosts that are never a firm. A request on one resolves to no tenant
			// without touching the database, which is what lets the health check
			// answer on http://127.0.0.1:8600 before any migration has run.
			// Firms are reached on their own host, e.g. demo.localhost:8600.
			"ignoredDomains" : [ "127.0.0.1", "localhost", "::1" ],

			// BCrypt cost for new password hashes. Raise as hardware improves.
			"passwordWorkFactor" : 12,

			// Lifetime of a token issued by POST /api/v1/auth/login. Integration
			// tokens set their own expiry, or none.
			"signInTokenMinutes" : 720,

			// 32 random bytes as Base64. Encrypts two-step secrets at rest.
			// Without it, nobody can turn two-step on (see SecretBox).
			"twoStepKey" : getSystemSetting( "TWO_STEP_ENCRYPTION_KEY", "" ),

			// Reminder emails (ReminderEmailService). Sent from this hour of
			// the firm's own day, so nobody is emailed at midnight.
			"reminders" : {
				"sendFromHour" : getSystemSetting( "REMINDER_EMAIL_HOUR", "7" )
			},

			// Proxies whose X-Forwarded-For we believe (ClientAddress). Empty: none.
			"trustedProxies" : getSystemSetting( "TRUSTED_PROXIES", "" ),

			// Outgoing mail (MailService). See docs/setup.md.
			"mail" : {
				"environment" : lCase( getSystemSetting( "ENVIRONMENT", "production" ) ),
				"host"        : getSystemSetting( "SMTP_HOST", "" ),
				"port"        : getSystemSetting( "SMTP_PORT", "587" ),
				"username"    : getSystemSetting( "SMTP_USERNAME", "" ),
				"password"    : getSystemSetting( "SMTP_PASSWORD", "" ),
				"tls"         : lCase( getSystemSetting( "SMTP_TLS", "true" ) ),
				"ssl"         : lCase( getSystemSetting( "SMTP_SSL", "false" ) ),
				"from"        : getSystemSetting( "MAIL_FROM", "" ),
				// The scheme of links in emails. The host is the firm's own
				// address the request came in on.
				"linkScheme"  : lCase( getSystemSetting( "MAIL_LINK_SCHEME", lCase( getSystemSetting( "ENVIRONMENT", "production" ) ) == "development" ? "http" : "https" ) )
			}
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
			},
			{
				class : "#moduleMapping#.interceptors.ApiRouteInterceptor",
				name  : "ApiRouteInterceptor"
			}
		];
	}

	/**
	 * Core's own API resources go through the same registry a feature module
	 * uses, so there is one way to add an endpoint.
	 */
	function onLoad(){
		wirebox
			.getInstance( "ReminderRegistry@core" )
			.register( "certificates", wirebox.getInstance( "CertificateReminders@core" ), true );

		wirebox
			.getInstance( "ChangeLogAccess@core" )
			.registerOpen( [ "user", "user_two_step", "role", "firm", "security_settings", "office", "department", "job_title", "staff", "practising_certificate", "firm_export", "notification_preference" ] );

		wirebox
			.getInstance( "ApiRouteRegistry@core" )
			.resource( name = "users", module = "core", handler = "UsersApi", only = "index,show,create,update", memberActions = "reset-two-step:resetTwoStep" )
			.resource( name = "roles", module = "core", handler = "RolesApi" )
			.resource( name = "permissions", module = "core", handler = "PermissionsApi", only = "index" )
			.resource( name = "firm", module = "core", handler = "FirmApi", singular = true )
			.resource( name = "firm-exports", module = "core", handler = "FirmExportsApi", only = "index,show,create" )
			.resource( name = "firm-export-files", module = "core", handler = "FirmExportFilesApi", only = "show" )
			.resource( name = "security-settings", module = "core", handler = "SecuritySettingsApi", singular = true, only = "show,update" )
			.resource( name = "offices", module = "core", handler = "OfficesApi" )
			.resource( name = "departments", module = "core", handler = "DepartmentsApi" )
			.resource( name = "job-titles", module = "core", handler = "JobTitlesApi" )
			.resource( name = "staff", module = "core", handler = "StaffApi", only = "index,show,create,update" )
			.resource( name = "practising-certificates", module = "core", handler = "PractisingCertificatesApi", only = "index,show,create,update" )
			.resource( name = "change-log", module = "core", handler = "ChangeLogApi", only = "index,show" )
			.resource( name = "change-log-choices", module = "core", handler = "ChangeLogChoicesApi", singular = true, only = "show" )
			.resource( name = "renewals", module = "core", handler = "RenewalsApi", only = "index" );
	}

}
