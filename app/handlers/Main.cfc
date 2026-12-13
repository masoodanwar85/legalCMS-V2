/**
 * Application-level implicit events.
 *
 * Kept deliberately thin: request work belongs to modules, and the API's
 * response shape belongs to Core.
 */
component extends="coldbox.system.EventHandler" {

    function onAppInit( event, rc, prc ) {
    }

    function onRequestStart( event, rc, prc ) {
    }

    /**
     * Log every unhandled exception.
     *
     * Registered as ColdBox's `exceptionHandler`. When an exception handler is
     * configured and returns without throwing, ColdBox skips its own
     * `appLogger.error()` call, so an empty handler would mean the error is
     * written nowhere. Logging here is what puts it back.
     */
    function onException( event, rc, prc ) {
        event.setHTTPHeader( statusCode = 500 );

        var exception = prc.exception;

        // A trace with no URL or host is harder to act on, and on a multi-tenant
        // application the host is also which firm hit it.
        var context = ( cgi.request_method ?: "" ) & " " & ( cgi.http_host ?: "" ) & ( cgi.path_info ?: "" );

        if ( len( cgi.query_string ?: "" ) ) {
            context &= "?" & cgi.query_string;
        }

        log.error(
            "Unhandled #exception.getType()#: #exception.getMessage()# #exception.getDetail()# [#trim( context )#]",
            exception.getExceptionStruct()
        );
    }

}
