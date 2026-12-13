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
         * own resources beneath it (ApiRouteRegistry, ported in a later group), so
         * installing a module adds endpoints without a line changing here.
         *
         * The Vue app in /web is a client of this API like any other. There are
         * no server-rendered screens.
         */
        route( "/api/v1/health" ).to( "core:Health.index" );

        // @app_routes@
    }

}
