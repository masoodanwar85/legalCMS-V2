component {

    function configure() {
        /**
         * Extension detection is off: a document named `brief.pdf` in a URL must
         * reach its handler intact, not be read as a request for PDF output.
         */
        setExtensionDetection( false );

        // Liveness probe for Docker and load balancers. Needs no firm and no token.
        route( "/healthcheck", function( event, rc, prc ) {
            return "Ok!";
        } );

        /**
         * --------------------------------------------------------------------------
         * The REST API
         * --------------------------------------------------------------------------
         * Versioned in the path, so every URL can be pasted into curl or a bug
         * report. Core claims `/api/v1` itself; each feature module registers its
         * own resources beneath it through ApiRouteRegistry, so
         * installing a module adds endpoints without a line changing here.
         *
         * The Vue app in /web is a client of this API like any other. There are
         * no server-rendered screens.
         */
        route( "/api/v1/health" ).to( "core:Health.index" );

        // Sign-in for the Vue app. Explicit routes rather than a registry
        // resource: these are actions, not a collection.
        route( "/api/v1/auth/login" ).withVerbs( "POST" ).to( "core:Auth.login" );
        route( "/api/v1/auth/logout" ).withVerbs( "POST" ).to( "core:Auth.logout" );
        route( "/api/v1/auth/me" ).withVerbs( "GET" ).to( "core:Auth.me" );
        route( "/api/v1/auth/two-step/setup" ).withVerbs( "POST" ).to( "core:Auth.twoStepSetup" );
        route( "/api/v1/auth/two-step/confirm" ).withVerbs( "POST" ).to( "core:Auth.twoStepConfirm" );
        route( "/api/v1/auth/two-step" ).withVerbs( "POST" ).to( "core:Auth.twoStep" );
        route( "/api/v1/auth/forgot-password" ).withVerbs( "POST" ).to( "core:Auth.forgotPassword" );
        route( "/api/v1/auth/reset-password" ).withVerbs( "POST" ).to( "core:Auth.resetPassword" );

        // The signed-in person's own account. No id: always the token's user.
        route( "/api/v1/profile/two-step/setup" ).withVerbs( "POST" ).to( "core:Profile.twoStepSetup" );
        route( "/api/v1/profile/two-step/confirm" ).withVerbs( "POST" ).to( "core:Profile.twoStepConfirm" );
        route( "/api/v1/profile/two-step/disable" ).withVerbs( "POST" ).to( "core:Profile.twoStepDisable" );
        route( "/api/v1/profile/password" ).withVerbs( "POST" ).to( "core:Profile.changePassword" );
        route( "/api/v1/profile/notifications" ).withVerbs( "PUT" ).to( "core:Profile.updateNotifications" );
        route( "/api/v1/profile" ).withVerbs( "GET" ).to( "core:Profile.show" );

        // One registration only: ColdBox normalises the trailing slash, so
        // `/api/v1` and `/api/v1/` registered separately merge into a single
        // malformed route.
        route( "/api/v1" ).to( "core:Api.index" );

        // @app_routes@
    }

}
