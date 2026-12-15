/**
 * Setting up workflow templates: the template, its versions, and a draft
 * version's stages, steps and dependencies.
 *
 * Only a draft can be changed. Publishing a draft makes it the version new
 * workflows start from and retires the one before; matters already running
 * an older version keep it (their tasks were copied when they started).
 */
component singleton {

	property name="templates"    inject="WorkflowTemplateRepository@workflow";
	property name="versions"     inject="WorkflowVersionRepository@workflow";
	property name="stages"       inject="WorkflowStageRepository@workflow";
	property name="steps"        inject="WorkflowStepRepository@workflow";
	property name="links"        inject="TaskLinkRepository@workflow";
	property name="matterTypes"  inject="MatterTypeRepository@setup";
	property name="fieldRecords" inject="CustomFieldRepository@matters";
	property name="reader"       inject="ValueReader@clients";

	variables.ERROR      = "Workflow.InvalidTemplate";
	variables.TEAM_ROLES = [ "responsible", "supervisor", "lawyer", "paralegal", "assistant", "other" ];

	/* ------------------------------------------------------------ templates */

	/** Every template, each with its published and draft version ids. */
	array function listTemplates( required numeric firmId ){
		var shown = [];

		for ( var template in variables.templates.listForFirm( arguments.firmId ) ) {
			shown.append( describeTemplate( arguments.firmId, template, false ) );
		}

		return shown;
	}

	/** @return {} when the firm has no such template */
	struct function getTemplate( required numeric firmId, required numeric id ){
		var template = variables.templates.findInFirm( arguments.firmId, arguments.id );

		return template.isEmpty() ? {} : describeTemplate( arguments.firmId, template, true );
	}

	/** A template with an empty first draft to fill in. */
	struct function createTemplate( required numeric firmId, required struct input ){
		var data = cleanTemplate( arguments.firmId, arguments.input, true );
		var made = {};

		transaction {
			made = variables.templates.insert( arguments.firmId, data );
			variables.versions.insert( arguments.firmId, { templateId : made.id, versionNumber : 1, status : "draft" } );
		}

		return getTemplate( arguments.firmId, made.id );
	}

	struct function updateTemplate( required numeric firmId, required numeric id, required numeric version, required struct input ){
		variables.templates.updateInFirm( arguments.firmId, arguments.id, arguments.version, cleanTemplate( arguments.firmId, arguments.input, false ) );

		return getTemplate( arguments.firmId, arguments.id );
	}

	/**
	 * Only a template no matter has started. One that has been used is
	 * switched off instead, so its history stays readable.
	 *
	 * @throws Workflow.TemplateInUse
	 */
	function deleteTemplate( required numeric firmId, required numeric id ){
		if ( variables.versions.templateInUse( arguments.firmId, arguments.id ) ) {
			throw(
				type    = "Workflow.TemplateInUse",
				message = "Matters have started this workflow. Switch it off instead of deleting it."
			);
		}

		variables.templates.deleteInFirm( arguments.firmId, arguments.id );

		return this;
	}

	/* ------------------------------------------------------------- versions */

	/** A version with its stages, steps (each with what it waits for) and dependencies. */
	struct function getVersion( required numeric firmId, required numeric id ){
		var found = variables.versions.findInFirm( arguments.firmId, arguments.id );

		if ( found.isEmpty() ) {
			return {};
		}

		var edges = variables.links.stepEdges( arguments.firmId, found.id );

		found[ "stages" ]       = variables.stages.forVersion( arguments.firmId, found.id );
		found[ "steps" ]        = [];
		found[ "dependencies" ] = edges;

		for ( var step in variables.steps.forVersion( arguments.firmId, found.id ) ) {
			step[ "checklist" ] = checklistOf( step );
			step[ "dependsOn" ] = [];

			for ( var edge in edges ) {
				if ( edge.stepId == step.id ) {
					step.dependsOn.append( edge.dependsOnStepId );
				}
			}

			found.steps.append( step );
		}

		return found;
	}

	/**
	 * A new draft, copied from the published version (or empty when there is
	 * none).
	 *
	 * @throws Workflow.DraftExists when the template already has a draft
	 */
	struct function newDraft( required numeric firmId, required numeric templateId ){
		var template = variables.templates.findInFirm( arguments.firmId, arguments.templateId );

		if ( template.isEmpty() ) {
			throw( type = variables.ERROR, message = "Choose a workflow template of this firm.", extendedInfo = "templateId" );
		}

		var all    = variables.versions.forTemplate( arguments.firmId, template.id );
		var number = 0;
		var source = {};

		for ( var candidate in all ) {
			if ( candidate.status == "draft" ) {
				throw( type = "Workflow.DraftExists", message = "This workflow already has a draft. Change that one." );
			}
			number = max( number, candidate.versionNumber );
			if ( candidate.status == "published" ) {
				source = candidate;
			}
		}

		var draft = {};

		transaction {
			draft = variables.versions.insert( arguments.firmId, { templateId : template.id, versionNumber : number + 1, status : "draft" } );

			if ( !source.isEmpty() ) {
				copyVersion( arguments.firmId, source.id, draft.id );
			}
		}

		return getVersion( arguments.firmId, draft.id );
	}

	/**
	 * Make the draft the version new workflows start from. The version it
	 * replaces is retired; matters running it are not touched.
	 *
	 * @throws Workflow.InvalidVersion when it is not a draft or has no steps
	 */
	struct function publish( required numeric firmId, required struct user, required numeric id, required numeric version ){
		var draft = requireDraft( arguments.firmId, arguments.id );

		if ( variables.steps.forVersion( arguments.firmId, draft.id ).isEmpty() ) {
			throw( type = "Workflow.InvalidVersion", message = "Add at least one step before publishing." );
		}

		transaction {
			for ( var other in variables.versions.forTemplate( arguments.firmId, draft.templateId ) ) {
				if ( other.status == "published" ) {
					variables.versions.updateInFirm( arguments.firmId, other.id, other.version, { status : "retired" } );
				}
			}

			variables.versions.updateInFirm(
				arguments.firmId,
				draft.id,
				arguments.version,
				{
					status      : "published",
					publishedAt : now(),
					publishedBy : left( arguments.user.name, 150 )
				}
			);
		}

		return getVersion( arguments.firmId, draft.id );
	}

	/** Only a draft can be thrown away. */
	function deleteDraft( required numeric firmId, required numeric id ){
		var draft = requireDraft( arguments.firmId, arguments.id );

		variables.versions.deleteInFirm( arguments.firmId, draft.id );

		return this;
	}

	/* --------------------------------------------------- stages and steps */

	struct function getStage( required numeric firmId, required numeric id ){
		return variables.stages.findInFirm( arguments.firmId, arguments.id );
	}

	/** @input workflowVersionId, name, sortOrder? */
	struct function createStage( required numeric firmId, required struct input ){
		var draft = requireDraft( arguments.firmId, reader.readId( reader.valueOf( arguments.input, "workflowVersionId" ), "workflowVersionId", variables.ERROR ) );
		var data  = cleanStage( arguments.input, true );

		data[ "workflowVersionId" ] = draft.id;

		return variables.stages.insert( arguments.firmId, data );
	}

	struct function updateStage( required numeric firmId, required numeric id, required numeric version, required struct input ){
		var stage = variables.stages.findInFirm( arguments.firmId, arguments.id );

		requireDraft( arguments.firmId, stage.workflowVersionId );

		return variables.stages.updateInFirm( arguments.firmId, stage.id, arguments.version, cleanStage( arguments.input, false ) );
	}

	/** Its steps stay, with no stage. */
	function deleteStage( required numeric firmId, required numeric id ){
		var stage = variables.stages.findInFirm( arguments.firmId, arguments.id );

		requireDraft( arguments.firmId, stage.workflowVersionId );
		variables.stages.deleteInFirm( arguments.firmId, stage.id );

		return this;
	}

	struct function getStep( required numeric firmId, required numeric id ){
		var step = variables.steps.findInFirm( arguments.firmId, arguments.id );

		if ( !step.isEmpty() ) {
			step[ "checklist" ] = checklistOf( step );
		}

		return step;
	}

	/**
	 * @input workflowVersionId, title, and optionally stageId, description,
	 *        dueOffsetDays, remindBeforeDays, escalateAfterDays, assignRole,
	 *        needsApproval, conditionFieldKey, conditionValue, checklist [],
	 *        sortOrder
	 */
	struct function createStep( required numeric firmId, required struct input ){
		var draft = requireDraft( arguments.firmId, reader.readId( reader.valueOf( arguments.input, "workflowVersionId" ), "workflowVersionId", variables.ERROR ) );
		var data  = cleanStep( arguments.firmId, draft.id, arguments.input, true );

		data[ "workflowVersionId" ] = draft.id;

		return getStep( arguments.firmId, variables.steps.insert( arguments.firmId, data ).id );
	}

	struct function updateStep( required numeric firmId, required numeric id, required numeric version, required struct input ){
		var step  = variables.steps.findInFirm( arguments.firmId, arguments.id );
		var draft = requireDraft( arguments.firmId, step.workflowVersionId );

		variables.steps.updateInFirm( arguments.firmId, step.id, arguments.version, cleanStep( arguments.firmId, draft.id, arguments.input, false ) );

		return getStep( arguments.firmId, step.id );
	}

	/** Its dependencies go with it. */
	function deleteStep( required numeric firmId, required numeric id ){
		var step = variables.steps.findInFirm( arguments.firmId, arguments.id );

		requireDraft( arguments.firmId, step.workflowVersionId );
		variables.steps.deleteInFirm( arguments.firmId, step.id );

		return this;
	}

	/* -------------------------------------------------------- dependencies */

	struct function getDependency( required numeric firmId, required numeric id ){
		var row = variables.links.findLink( "workflow_dependencies", arguments.firmId, arguments.id );

		if ( row.isEmpty() ) {
			return {};
		}

		return { "id" : javacast( "long", row.id ), "stepId" : javacast( "long", row.step_id ), "dependsOnStepId" : javacast( "long", row.depends_on_step_id ) };
	}

	/**
	 * Make one step wait for another of the same draft.
	 *
	 * @input stepId, dependsOnStepId
	 * @throws Workflow.CircularDependency when it would close a loop
	 * @return the version as it now stands
	 */
	struct function addDependency( required numeric firmId, required struct input ){
		var error   = "Workflow.InvalidDependency";
		var stepId  = reader.readId( reader.valueOf( arguments.input, "stepId" ), "stepId", error );
		var otherId = reader.readId( reader.valueOf( arguments.input, "dependsOnStepId" ), "dependsOnStepId", error );
		var step    = stepId > 0 ? variables.steps.findInFirm( arguments.firmId, stepId ) : {};
		var other   = otherId > 0 ? variables.steps.findInFirm( arguments.firmId, otherId ) : {};

		if ( step.isEmpty() ) {
			throw( type = error, message = "Choose a step of this workflow.", extendedInfo = "stepId" );
		}

		if ( other.isEmpty() || other.workflowVersionId != step.workflowVersionId ) {
			throw( type = error, message = "Choose another step of the same version.", extendedInfo = "dependsOnStepId" );
		}

		requireDraft( arguments.firmId, step.workflowVersionId );

		var edges = [];

		for ( var edge in variables.links.stepEdges( arguments.firmId, step.workflowVersionId ) ) {
			edges.append( { "from" : edge.stepId, "to" : edge.dependsOnStepId } );
		}

		if ( stepId == otherId || reaches( edges, otherId, stepId ) ) {
			throw(
				type         = "Workflow.CircularDependency",
				message      = "That would make the steps wait for each other in a loop.",
				extendedInfo = "dependsOnStepId"
			);
		}

		variables.links.addStepEdge( arguments.firmId, stepId, otherId );

		return getVersion( arguments.firmId, step.workflowVersionId );
	}

	function removeDependency( required numeric firmId, required numeric id ){
		var found = getDependency( arguments.firmId, arguments.id );

		if ( found.isEmpty() ) {
			return this;
		}

		requireDraft( arguments.firmId, variables.steps.findInFirm( arguments.firmId, found.stepId ).workflowVersionId );
		variables.links.deleteLink( "workflow_dependencies", arguments.firmId, found.id );

		return this;
	}

	/* ------------------------------------------------------------ helpers */

	/**
	 * Whether `start` can reach `target` by following edges `{ from, to }`
	 * (from waits for to). Used for both step and task dependencies.
	 */
	boolean function reaches( required array edges, required numeric start, required numeric target ){
		var seen    = {};
		var pending = [ arguments.start ];

		while ( !pending.isEmpty() ) {
			var current = pending[ pending.len() ];

			pending.deleteAt( pending.len() );

			if ( current == arguments.target ) {
				return true;
			}

			if ( structKeyExists( seen, toString( current ) ) ) {
				continue;
			}

			seen[ toString( current ) ] = true;

			for ( var edge in arguments.edges ) {
				if ( edge.from == current ) {
					pending.append( edge.to );
				}
			}
		}

		return false;
	}

	/** The step's checklist as a list of labels. */
	array function checklistOf( required struct step ){
		if ( !len( arguments.step.checklist ) || !isJSON( arguments.step.checklist ) ) {
			return [];
		}

		var parsed = deserializeJSON( arguments.step.checklist );

		return isArray( parsed ) ? parsed : [];
	}

	/* ----------------------------------------------------------- internals */

	private struct function describeTemplate( required numeric firmId, required struct template, required boolean withVersions ){
		var shown     = duplicate( arguments.template );
		var published = "";
		var draft     = "";
		var list      = [];

		for ( var candidate in variables.versions.forTemplate( arguments.firmId, arguments.template.id ) ) {
			if ( candidate.status == "published" ) {
				published = candidate.id;
			}
			if ( candidate.status == "draft" ) {
				draft = candidate.id;
			}
			list.append( {
				"id"            : candidate.id,
				"versionNumber" : candidate.versionNumber,
				"status"        : candidate.status,
				"publishedAt"   : candidate.publishedAt,
				"publishedBy"   : candidate.publishedBy
			} );
		}

		shown[ "publishedVersionId" ] = published;
		shown[ "draftVersionId" ]     = draft;
		shown[ "matterTypeName" ]     = len( arguments.template.matterTypeId )
			? reader.valueOf( variables.matterTypes.findInFirm( arguments.firmId, arguments.template.matterTypeId ), "name" )
			: "";

		if ( arguments.withVersions ) {
			shown[ "versions" ] = list;
		}

		return shown;
	}

	/** The version, if it belongs to the firm and is a draft. */
	private struct function requireDraft( required numeric firmId, required any id ){
		var found = val( arguments.id ) > 0 ? variables.versions.findInFirm( arguments.firmId, val( arguments.id ) ) : {};

		if ( found.isEmpty() ) {
			throw( type = "Workflow.NotFound", message = "No such workflow version." );
		}

		if ( found.status != "draft" ) {
			throw(
				type    = "Workflow.InvalidVersion",
				message = "Only a draft can be changed. Start a new draft to change this workflow."
			);
		}

		return found;
	}

	private function copyVersion( required numeric firmId, required numeric fromId, required numeric toId ){
		var stageMap = {};
		var stepMap  = {};

		for ( var stage in variables.stages.forVersion( arguments.firmId, arguments.fromId ) ) {
			stageMap[ toString( stage.id ) ] = variables.stages.insert(
				arguments.firmId,
				{ workflowVersionId : arguments.toId, name : stage.name, sortOrder : stage.sortOrder }
			).id;
		}

		for ( var step in variables.steps.forVersion( arguments.firmId, arguments.fromId ) ) {
			var copied = duplicate( step );

			structDelete( copied, "id" );
			copied[ "workflowVersionId" ] = arguments.toId;
			copied[ "stageId" ]           = len( step.stageId ) ? stageMap[ toString( step.stageId ) ] : 0;

			stepMap[ toString( step.id ) ] = variables.steps.insert( arguments.firmId, copied ).id;
		}

		for ( var edge in variables.links.stepEdges( arguments.firmId, arguments.fromId ) ) {
			variables.links.addStepEdge( arguments.firmId, stepMap[ toString( edge.stepId ) ], stepMap[ toString( edge.dependsOnStepId ) ] );
		}
	}

	private struct function cleanTemplate( required numeric firmId, required struct input, required boolean isCreate ){
		var data = {};

		if ( arguments.isCreate || structKeyExists( arguments.input, "name" ) ) {
			data[ "name" ] = reader.readText( reader.valueOf( arguments.input, "name" ), "name", 150, variables.ERROR, true );
		}

		if ( structKeyExists( arguments.input, "description" ) ) {
			data[ "description" ] = reader.readText( arguments.input.description, "description", 1000, variables.ERROR );
		}

		if ( structKeyExists( arguments.input, "matterTypeId" ) ) {
			var typeId = reader.readId( arguments.input.matterTypeId, "matterTypeId", variables.ERROR );

			if ( typeId > 0 && variables.matterTypes.findInFirm( arguments.firmId, typeId ).isEmpty() ) {
				throw( type = variables.ERROR, message = "Choose a matter type of this firm.", extendedInfo = "matterTypeId" );
			}

			data[ "matterTypeId" ] = typeId;
		}

		if ( structKeyExists( arguments.input, "isActive" ) ) {
			data[ "isActive" ] = isBoolean( arguments.input.isActive ) && arguments.input.isActive;
		}

		return data;
	}

	private struct function cleanStage( required struct input, required boolean isCreate ){
		var data = {};

		if ( arguments.isCreate || structKeyExists( arguments.input, "name" ) ) {
			data[ "name" ] = reader.readText( reader.valueOf( arguments.input, "name" ), "name", 150, variables.ERROR, true );
		}

		if ( structKeyExists( arguments.input, "sortOrder" ) ) {
			data[ "sortOrder" ] = readWhole( arguments.input.sortOrder, "sortOrder", -100000, 100000 );
		}

		return data;
	}

	private struct function cleanStep(
		required numeric firmId,
		required numeric versionId,
		required struct input,
		required boolean isCreate
	){
		var data  = {};
		var given = arguments.input;

		if ( arguments.isCreate || structKeyExists( given, "title" ) ) {
			data[ "title" ] = reader.readText( reader.valueOf( given, "title" ), "title", 255, variables.ERROR, true );
		}

		if ( structKeyExists( given, "description" ) ) {
			data[ "description" ] = reader.readText( given.description, "description", 20000, variables.ERROR );
		}

		if ( structKeyExists( given, "stageId" ) ) {
			var stageId = reader.readId( given.stageId, "stageId", variables.ERROR );

			if ( stageId > 0 ) {
				var stage = variables.stages.findInFirm( arguments.firmId, stageId );

				if ( stage.isEmpty() || stage.workflowVersionId != arguments.versionId ) {
					throw( type = variables.ERROR, message = "Choose a stage of this version.", extendedInfo = "stageId" );
				}
			}

			data[ "stageId" ] = stageId;
		}

		// Days are counted from the day the workflow starts on a matter.
		for ( var key in [ "dueOffsetDays", "remindBeforeDays", "escalateAfterDays" ] ) {
			if ( structKeyExists( given, key ) ) {
				data[ key ] = isSimpleValue( given[ key ] ) && !len( trim( given[ key ] ) )
					? ""
					: readWhole( given[ key ], key, key == "dueOffsetDays" ? -3650 : 0, 3650 );
			}
		}

		if ( structKeyExists( given, "assignRole" ) ) {
			data[ "assignRole" ] = isSimpleValue( given.assignRole ) && !len( trim( given.assignRole ) )
				? ""
				: reader.readChoice( given.assignRole, variables.TEAM_ROLES, "assignRole", variables.ERROR );
		}

		if ( structKeyExists( given, "needsApproval" ) ) {
			data[ "needsApproval" ] = isBoolean( given.needsApproval ) && given.needsApproval;
		}

		if ( structKeyExists( given, "conditionFieldKey" ) ) {
			var fieldKey = reader.readText( given.conditionFieldKey, "conditionFieldKey", 50, variables.ERROR );

			if ( len( fieldKey ) ) {
				var known = false;

				for ( var field in variables.fieldRecords.listForFirm( arguments.firmId ) ) {
					if ( field.fieldKey == fieldKey ) {
						known = true;
					}
				}

				if ( !known ) {
					throw( type = variables.ERROR, message = "Choose one of the firm's custom fields.", extendedInfo = "conditionFieldKey" );
				}
			}

			data[ "conditionFieldKey" ] = fieldKey;
		}

		if ( structKeyExists( given, "conditionValue" ) ) {
			data[ "conditionValue" ] = reader.readText( given.conditionValue, "conditionValue", 255, variables.ERROR );
		}

		if ( structKeyExists( given, "checklist" ) ) {
			data[ "checklist" ] = cleanChecklist( given.checklist );
		}

		if ( structKeyExists( given, "sortOrder" ) ) {
			data[ "sortOrder" ] = readWhole( given.sortOrder, "sortOrder", -100000, 100000 );
		}

		return data;
	}

	private string function cleanChecklist( required any given ){
		var items = isSimpleValue( arguments.given ) && isJSON( arguments.given ) ? deserializeJSON( arguments.given ) : arguments.given;

		if ( isSimpleValue( items ) && !len( trim( items ) ) ) {
			return "";
		}

		if ( !isArray( items ) || items.len() > 50 ) {
			throw( type = variables.ERROR, message = "A checklist is a list of up to 50 items.", extendedInfo = "checklist" );
		}

		var labels = [];

		for ( var item in items ) {
			var label = reader.readText( item, "checklist", 255, variables.ERROR );

			if ( len( label ) ) {
				labels.append( label );
			}
		}

		return labels.isEmpty() ? "" : serializeJSON( labels );
	}

	private numeric function readWhole( required any given, required string field, required numeric low, required numeric high ){
		if ( !isSimpleValue( arguments.given ) || !reFind( "^-?[0-9]+$", trim( arguments.given ) ) ) {
			throw( type = variables.ERROR, message = "Must be a whole number.", extendedInfo = arguments.field );
		}

		var number = val( trim( arguments.given ) );

		if ( number < arguments.low || number > arguments.high ) {
			throw( type = variables.ERROR, message = "Must be between #arguments.low# and #arguments.high#.", extendedInfo = arguments.field );
		}

		return number;
	}

}
