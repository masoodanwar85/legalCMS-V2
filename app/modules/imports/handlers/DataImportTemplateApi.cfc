/**
 * The spreadsheet to fill in.
 *
 *     GET /api/v1/data-import-template   data.import   an .xlsx with this firm's matter types and staff to pick from
 */
component extends="core.models.api.ApiHandler" {

	property name="importService" inject="ImportService@imports";

	variables.permissions = { "show" : "data.import" };

	function show( event, rc, prc ){
		var bytes = importService.blankTemplate( prc.currentFirm.getId() );

		event.setHTTPHeader( name = "Content-Disposition", value = "attachment; filename=""legalcms-import.xlsx""" );
		event.noLayout().noRender();

		cfcontent( variable = bytes, type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" );
	}

}
