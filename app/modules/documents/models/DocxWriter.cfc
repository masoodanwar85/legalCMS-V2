/**
 * Writes paragraphs as a Word .docx, byte for byte the same each time for
 * the same paragraphs: every entry of the archive carries one fixed date
 * (the server runs in UTC, see server.json), is stored uncompressed, and the
 * entries are written in one fixed order. That is what lets a
 * regeneration prove it reproduced the document, by its SHA-256.
 *
 * Built with `java.util.zip` rather than `cfzip`, so it needs no ColdFusion
 * package and controls each entry's date.
 */
component singleton {

	// 1 January 2020, 00:00 UTC: the date on every entry.
	variables.ENTRY_TIME = 1577836800000;

	variables.CONTENT_TYPES = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
		& '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
		& '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
		& '<Default Extension="xml" ContentType="application/xml"/>'
		& '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
		& '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
		& '</Types>';

	variables.ROOT_RELS = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
		& '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
		& '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
		& '</Relationships>';

	variables.DOCUMENT_RELS = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
		& '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
		& '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
		& '</Relationships>';

	variables.STYLES = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
		& '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
		& '<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:cs="Calibri"/><w:sz w:val="22"/></w:rPr></w:rPrDefault>'
		& '<w:pPrDefault><w:pPr><w:spacing w:after="120" w:line="276" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>'
		& '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>'
		& '<w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="heading 1"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/>'
		& '<w:pPr><w:keepNext/><w:spacing w:before="240" w:after="120"/><w:outlineLvl w:val="0"/></w:pPr><w:rPr><w:b/><w:sz w:val="32"/></w:rPr></w:style>'
		& '<w:style w:type="paragraph" w:styleId="Heading2"><w:name w:val="heading 2"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/>'
		& '<w:pPr><w:keepNext/><w:spacing w:before="200" w:after="80"/><w:outlineLvl w:val="1"/></w:pPr><w:rPr><w:b/><w:sz w:val="26"/></w:rPr></w:style>'
		& '</w:styles>';

	/** @paragraphs [ { style : normal|heading1|heading2, text } ] */
	binary function write( required array paragraphs ){
		var body = createObject( "java", "java.lang.StringBuilder" ).init();

		body.append( '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' );
		body.append( '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>' );

		for ( var paragraph in arguments.paragraphs ) {
			body.append( "<w:p>" );

			if ( paragraph.style == "heading1" ) {
				body.append( '<w:pPr><w:pStyle w:val="Heading1"/></w:pPr>' );
			} else if ( paragraph.style == "heading2" ) {
				body.append( '<w:pPr><w:pStyle w:val="Heading2"/></w:pPr>' );
			}

			if ( len( paragraph.text ) ) {
				body.append( "<w:r>" );

				var pieces = listToArray( paragraph.text, chr( 9 ), true );

				for ( var i = 1; i <= pieces.len(); i++ ) {
					if ( i > 1 ) {
						body.append( "<w:tab/>" );
					}

					body.append( '<w:t xml:space="preserve">' & escapeXml( pieces[ i ] ) & "</w:t>" );
				}

				body.append( "</w:r>" );
			}

			body.append( "</w:p>" );
		}

		// A4, 2.5 cm margins.
		body.append( '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>' );
		body.append( '<w:pgMar w:top="1418" w:right="1418" w:bottom="1418" w:left="1418" w:header="709" w:footer="709" w:gutter="0"/></w:sectPr>' );
		body.append( "</w:body></w:document>" );

		var buffer = createObject( "java", "java.io.ByteArrayOutputStream" ).init();
		var zip    = createObject( "java", "java.util.zip.ZipOutputStream" ).init( buffer );

		try {
			addEntry( zip, "[Content_Types].xml", variables.CONTENT_TYPES );
			addEntry( zip, "_rels/.rels", variables.ROOT_RELS );
			addEntry( zip, "word/_rels/document.xml.rels", variables.DOCUMENT_RELS );
			addEntry( zip, "word/styles.xml", variables.STYLES );
			addEntry( zip, "word/document.xml", body.toString() );
		} finally {
			zip.close();
		}

		return buffer.toByteArray();
	}

	/**
	 * Stored, not deflated: compression output can change between Java
	 * versions, and a regeneration must give the same bytes on any of them.
	 * The parts are small text, so the cost is a few kilobytes.
	 */
	private function addEntry( required any zip, required string name, required string content ){
		var bytes = charsetDecode( arguments.content, "utf-8" );
		var crc   = createObject( "java", "java.util.zip.CRC32" ).init();
		var entry = createObject( "java", "java.util.zip.ZipEntry" ).init( arguments.name );

		crc.update( bytes );

		entry.setMethod( javacast( "int", 0 ) );
		entry.setSize( javacast( "long", arrayLen( bytes ) ) );
		entry.setCompressedSize( javacast( "long", arrayLen( bytes ) ) );
		entry.setCrc( javacast( "long", crc.getValue() ) );
		entry.setTime( javacast( "long", variables.ENTRY_TIME ) );
		arguments.zip.putNextEntry( entry );
		arguments.zip.write( bytes );
		arguments.zip.closeEntry();
	}

	/** XML text: escaped, and without the control characters XML cannot hold. */
	private string function escapeXml( required string text ){
		var clean = reReplace( arguments.text, "[\x00-\x08\x0B\x0C\x0E-\x1F]", "", "all" );

		clean = replace( clean, "&", "&amp;", "all" );
		clean = replace( clean, "<", "&lt;", "all" );
		clean = replace( clean, ">", "&gt;", "all" );

		return replace( clean, """", "&quot;", "all" );
	}

}
