/** Receiving and sending files over the API, shared by the documents and communications handlers. */
component extends="core.models.api.ApiHandler" {

	property name="fileStore" inject="FileStore@documents";

	/**
	 * The uploaded `file` part, landed in a staging folder of this request's
	 * own and renamed `upload`, so neither another upload nor the uploader's
	 * file name is ever part of what is checked or scanned.
	 *
	 * @return { folder, path, clientFile }, or { problem } when there is no usable file
	 */
	private struct function stageUpload(){
		if ( !structKeyExists( form, "file" ) || !isSimpleValue( form.file ) || !len( form.file ) ) {
			return { "problem" : "Choose a file to upload." };
		}

		var folder = fileStore.newStagingDirectory();

		try {
			var landed = fileUpload( folder, "file", "", "makeunique" );
			var path   = folder & "/upload";

			fileMove( landed.serverDirectory & "/" & landed.serverFile, path );

			return { "folder" : folder, "path" : path, "clientFile" : landed.clientFile };
		} catch ( any e ) {
			fileStore.removeStaging( folder );
			log.warn( "An upload could not be received: #e.message#" );

			return { "problem" : "That file could not be received. Check its type and size, and try again." };
		}
	}

	/** Send a stored file, always to be saved and never shown inline. @file { path, name, mimeType } */
	private function sendAttachment( event, required struct file ){
		// A plain-ASCII name for old clients, and the real one (RFC 6266/5987).
		var plain = reReplace( arguments.file.name, "[^A-Za-z0-9 ._()-]", "_", "all" );

		event.setHTTPHeader(
			name  = "Content-Disposition",
			value = "attachment; filename=""#plain#""; filename*=UTF-8''#urlEncodedFormat( arguments.file.name )#"
		);
		event.noLayout().noRender();

		// `cfcontent(...)`, not the tag-in-script form: `content file=...`
		// parses as a reference to a variable called `content`.
		cfcontent( file = arguments.file.path, type = arguments.file.mimeType );
	}

}
