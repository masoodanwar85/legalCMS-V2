/**
 * What every report's handler shares: a report as JSON, or as an Excel file
 * with `?file=xlsx`. One action for both, so the file cannot end up with
 * weaker permissions than the screen. Kept out of `handlers/` so it is never
 * routed to itself.
 */
component extends="core.models.api.ApiHandler" {

	property name="reports"   inject="ReportService@reports";
	property name="workbooks" inject="ReportWorkbooks@reports";

	/**
	 * @name  The file's name, without its date or extension.
	 * @read  A closure taking no arguments, returning the report.
	 * @write A closure taking the report, returning the workbook's bytes.
	 */
	private function answer( event, rc, required string name, required any read, required any write ){
		var asFile = structKeyExists( arguments.rc, "file" );
		var report = {};
		var bytes  = "";

		if ( asFile && !( isSimpleValue( arguments.rc.file ) && arguments.rc.file == "xlsx" ) ) {
			return fail( arguments.event, 422, "invalid", "A report can be downloaded as xlsx only.", { "file" : "Must be xlsx." } );
		}

		try {
			report = arguments.read();

			if ( asFile ) {
				bytes = arguments.write( report );
			}
		} catch ( any e ) {
			return failFromException( arguments.event, e );
		}

		if ( !asFile ) {
			return respond( event = arguments.event, data = report );
		}

		arguments.event.setHTTPHeader( name = "Content-Disposition", value = "attachment; filename=""#arguments.name#-#report.today#.xlsx""" );
		arguments.event.noLayout().noRender();

		cfcontent( variable = bytes, type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" );
	}

	private struct function currentUser( prc ){
		return { "id" : prc.currentUser.getId(), "name" : prc.currentUser.getName() };
	}

}
