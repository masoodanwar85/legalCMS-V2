# Every table in the plan, and where it stands

From the candidate inventory in [architecture/DATABASE_ARCHITECTURE.md](architecture/DATABASE_ARCHITECTURE.md):
203 tables across 50 modules. Group numbers follow the agreed order (setup data,
contacts and clients, intake and conflicts, matters, workflow, calendar and court,
documents, billing, trust) and are a proposal until each group is specified.

| | Tables |
| --- | ---: |
| Built | 42 |
| Not planned | 2 |
| In Groups 8 to 13 | 60 |
| Not scheduled yet (later modules) | 99 |
| **Total** | **203** |

Built tables the plan does not list: `firm_domains`, `api_tokens`, `api_change_log`,
`enquiry_parties`, `contact_verification_documents`, and from group 8 `matter_stages`,
`matter_custom_fields`, `matter_custom_values`, `matter_events` (the timeline) and
`matter_access` (ethical walls).

Tables named only in the knowledge chapters, to settle when their group is
specified: `contact_names` (historical names, A04, now built), `matter_type_jurisdictions`
and `matter_type_roles` (A06), `courts` and `court_locations` (A06 or B11),
`court_order_items` (B11), `staff_billing_rates` history (C01), and the platform
tables `modules`, `module_dependencies`, `firm_modules`, `entitlements`,
`domain_events` and `deliveries` (Core).

| Module | Table | Status |
| --- | --- | --- |
| A01 Firm Management | `firms` | Built |
| A01 Firm Management | `firm_offices` | Built |
| A01 Firm Management | `departments` | Built |
| A01 Firm Management | `firm_settings` | Built |
| A02 Staff Management | `staff` | Built |
| A02 Staff Management | `job_titles` | Built |
| A02 Staff Management | `staff_offices` | Built |
| A02 Staff Management | `staff_departments` | Built |
| A02 Staff Management | `practising_certificates` | Built |
| A03 User and Access Management | `users` | Built |
| A03 User and Access Management | `firm_users` | Not planned: one firm per user (decision in group 3) |
| A03 User and Access Management | `roles` | Built |
| A03 User and Access Management | `permissions` | Built |
| A03 User and Access Management | `user_roles` | Built |
| A03 User and Access Management | `role_permissions` | Built |
| A04 Contact Management | `contacts` | Built |
| A04 Contact Management | `contact_individuals` | Built |
| A04 Contact Management | `contact_organisations` | Built |
| A04 Contact Management | `contact_addresses` | Built |
| A04 Contact Management | `contact_emails` | Built |
| A04 Contact Management | `contact_phones` | Built |
| A04 Contact Management | `contact_relationships` | Built |
| A04 Contact Management | `contact_verifications` | Built |
| A04 Contact Management | `contact_authorities` | Built |
| A05 Client Management | `clients` | Built |
| A06 System Configuration | `jurisdictions` | Built |
| A06 System Configuration | `practice_areas` | Built |
| A06 System Configuration | `matter_types` | Built |
| A06 System Configuration | `matter_subtypes` | Built |
| A06 System Configuration | `number_sequences` | Built |
| A07 Notification Management | `notifications` | Not scheduled |
| A07 Notification Management | `notification_preferences` | Not scheduled |
| A07 Notification Management | `notification_deliveries` | Not scheduled |
| A08 Integration Management | `integration_connections` | Not scheduled |
| A08 Integration Management | `integration_jobs` | Not scheduled |
| A08 Integration Management | `external_references` | Not scheduled |
| B01 Client Intake | `enquiries` | Built |
| B01 Client Intake | `consultations` | Built |
| B01 Client Intake | `intake_answers` | Not scheduled yet: waits for intake questions per matter type |
| B02 Conflict Management | `conflict_checks` | Built |
| B02 Conflict Management | `conflict_matches` | Built |
| B02 Conflict Management | `conflict_decisions` | Built |
| B02 Conflict Management | `conflict_consents` | Built |
| B03 Engagement Management | `engagements` | Group 8, held back: engagement and costs disclosure |
| B03 Engagement Management | `engagement_matters` | Group 8, held back: engagement and costs disclosure |
| B03 Engagement Management | `instructions` | Group 8, held back: engagement and costs disclosure |
| B03 Engagement Management | `engagement_acceptances` | Group 8, held back: engagement and costs disclosure |
| B04 Matter Management | `matters` | Built |
| B04 Matter Management | `matter_clients` | Built |
| B04 Matter Management | `matter_participants` | Built |
| B04 Matter Management | `matter_participant_roles` | Not planned: a fixed list of roles on `matter_participants` (decision in group 8) |
| B04 Matter Management | `matter_team_members` | Built |
| B04 Matter Management | `matter_relationships` | Built |
| B04 Matter Management | `matter_groups` | Built |
| B05 Workflow Management | `workflow_templates` | Group 9 workflow and tasks |
| B05 Workflow Management | `workflow_versions` | Group 9 workflow and tasks |
| B05 Workflow Management | `workflow_instances` | Group 9 workflow and tasks |
| B05 Workflow Management | `workflow_stages` | Group 9 workflow and tasks |
| B05 Workflow Management | `workflow_dependencies` | Group 9 workflow and tasks |
| B06 Task Management | `tasks` | Group 9 workflow and tasks |
| B06 Task Management | `task_assignments` | Group 9 workflow and tasks |
| B06 Task Management | `task_dependencies` | Group 9 workflow and tasks |
| B06 Task Management | `task_checklists` | Group 9 workflow and tasks |
| B07 Calendar and Deadlines | `calendar_events` | Group 10 calendar and court |
| B07 Calendar and Deadlines | `deadlines` | Group 10 calendar and court |
| B07 Calendar and Deadlines | `deadline_revisions` | Group 10 calendar and court |
| B08 Document Management | `documents` | Group 11 documents |
| B08 Document Management | `document_versions` | Group 11 documents |
| B08 Document Management | `document_version_files` | Group 11 documents |
| B08 Document Management | `stored_files` | Group 11 documents |
| B09 Document Automation | `document_templates` | Group 11 documents |
| B09 Document Automation | `template_versions` | Group 11 documents |
| B09 Document Automation | `clauses` | Group 11 documents |
| B09 Document Automation | `clause_versions` | Group 11 documents |
| B09 Document Automation | `generation_runs` | Group 11 documents |
| B10 Communication Management | `communications` | Not scheduled |
| B10 Communication Management | `communication_participants` | Not scheduled |
| B10 Communication Management | `communication_threads` | Not scheduled |
| B10 Communication Management | `communication_documents` | Not scheduled |
| B10 Communication Management | `file_notes` | Not scheduled |
| B11 Court Proceedings | `proceedings` | Group 10 calendar and court |
| B11 Court Proceedings | `matter_proceedings` | Group 10 calendar and court |
| B11 Court Proceedings | `proceeding_participants` | Group 10 calendar and court |
| B11 Court Proceedings | `hearings` | Group 10 calendar and court |
| B11 Court Proceedings | `court_orders` | Group 10 calendar and court |
| B11 Court Proceedings | `court_order_obligations` | Group 10 calendar and court |
| B11 Court Proceedings | `document_filings` | Group 10 calendar and court |
| B11 Court Proceedings | `document_services` | Group 10 calendar and court |
| B12 Matter Closure and Archiving | `closure_requests` | Group 8, held back: closure with retention and holds |
| B12 Matter Closure and Archiving | `closure_checks` | Group 8, held back: closure with retention and holds |
| B12 Matter Closure and Archiving | `matter_closure_cycles` | Group 8, held back: closure with retention and holds |
| C01 Legal Costs and Agreements | `cost_estimates` | Group 12 billing |
| C01 Legal Costs and Agreements | `cost_disclosures` | Group 12 billing |
| C01 Legal Costs and Agreements | `cost_agreements` | Group 12 billing |
| C01 Legal Costs and Agreements | `charging_rules` | Group 12 billing |
| C01 Legal Costs and Agreements | `staff_billing_rates` | Group 12 billing |
| C02 Time Recording | `time_entries` | Group 12 billing |
| C02 Time Recording | `timer_sessions` | Group 12 billing |
| C02 Time Recording | `time_adjustments` | Group 12 billing |
| C03 Disbursement Management | `disbursements` | Group 12 billing |
| C03 Disbursement Management | `disbursement_documents` | Group 12 billing |
| C04 Billing and Receivables | `invoices` | Group 12 billing |
| C04 Billing and Receivables | `invoice_lines` | Group 12 billing |
| C04 Billing and Receivables | `invoice_time_allocations` | Group 12 billing |
| C04 Billing and Receivables | `invoice_disbursement_allocations` | Group 12 billing |
| C04 Billing and Receivables | `payments` | Group 12 billing |
| C04 Billing and Receivables | `payment_allocations` | Group 12 billing |
| C04 Billing and Receivables | `credit_notes` | Group 12 billing |
| C05 Trust Accounting | `trust_accounts` | Group 13 trust accounting |
| C05 Trust Accounting | `trust_ledgers` | Group 13 trust accounting |
| C05 Trust Accounting | `trust_transactions` | Group 13 trust accounting |
| C05 Trust Accounting | `trust_entries` | Group 13 trust accounting |
| C05 Trust Accounting | `trust_reconciliations` | Group 13 trust accounting |
| C05 Trust Accounting | `trust_authorities` | Group 13 trust accounting |
| C05 Trust Accounting | `trust_statements` | Group 13 trust accounting |
| C06 Office Accounting | `office_accounts` | Not scheduled |
| C06 Office Accounting | `office_journals` | Not scheduled |
| C06 Office Accounting | `office_journal_lines` | Not scheduled |
| C06 Office Accounting | `accounting_sync_records` | Not scheduled |
| D01 Legal Compliance | `compliance_requirements` | Not scheduled |
| D01 Legal Compliance | `compliance_versions` | Not scheduled |
| D01 Legal Compliance | `compliance_assessments` | Not scheduled |
| D01 Legal Compliance | `compliance_evidence` | Not scheduled |
| D02 Risk Management | `risks` | Not scheduled |
| D02 Risk Management | `risk_assessments` | Not scheduled |
| D02 Risk Management | `incidents` | Not scheduled |
| D02 Risk Management | `undertakings` | Not scheduled |
| D02 Risk Management | `corrective_actions` | Not scheduled |
| D03 Audit Management | `audit_logs` | Built as `api_change_log` |
| D04 Records Governance | `retention_policies` | Not scheduled |
| D04 Records Governance | `legal_holds` | Not scheduled |
| D04 Records Governance | `legal_hold_records` | Not scheduled |
| D04 Records Governance | `disposal_reviews` | Not scheduled |
| E01 Wills and Estate Planning | `will_details` | Not scheduled |
| E01 Wills and Estate Planning | `will_appointments` | Not scheduled |
| E01 Wills and Estate Planning | `will_gifts` | Not scheduled |
| E01 Wills and Estate Planning | `will_residue_shares` | Not scheduled |
| E01 Wills and Estate Planning | `custody_records` | Not scheduled |
| E02 Probate | `estates` | Not scheduled |
| E02 Probate | `estate_matters` | Not scheduled |
| E02 Probate | `probate_applications` | Not scheduled |
| E02 Probate | `probate_grants` | Not scheduled |
| E02 Probate | `probate_requisitions` | Not scheduled |
| E03 Estate Administration | `estate_assets` | Not scheduled |
| E03 Estate Administration | `estate_valuations` | Not scheduled |
| E03 Estate Administration | `estate_liabilities` | Not scheduled |
| E03 Estate Administration | `estate_realisations` | Not scheduled |
| E03 Estate Administration | `estate_income` | Not scheduled |
| E03 Estate Administration | `estate_expenses` | Not scheduled |
| E03 Estate Administration | `estate_entitlements` | Not scheduled |
| E03 Estate Administration | `estate_distribution_plans` | Not scheduled |
| E03 Estate Administration | `estate_distributions` | Not scheduled |
| E03 Estate Administration | `estate_journals` | Not scheduled |
| E03 Estate Administration | `estate_journal_lines` | Not scheduled |
| E04 Conveyancing and Property | `properties` | Not scheduled |
| E04 Conveyancing and Property | `conveyancing_details` | Not scheduled |
| E04 Conveyancing and Property | `settlement_adjustments` | Not scheduled |
| E05 Family Law | `family_matter_details` | Not scheduled |
| E05 Family Law | `family_relationships` | Not scheduled |
| E05 Family Law | `parenting_arrangements` | Not scheduled |
| E06 Litigation and Dispute Resolution | `litigation_details` | Not scheduled |
| E06 Litigation and Dispute Resolution | `claims` | Not scheduled |
| E06 Litigation and Dispute Resolution | `issues` | Not scheduled |
| E06 Litigation and Dispute Resolution | `evidence_items` | Not scheduled |
| E06 Litigation and Dispute Resolution | `chronology_events` | Not scheduled |
| E06 Litigation and Dispute Resolution | `settlement_offers` | Not scheduled |
| E07 Commercial and Corporate Law | `corporate_matter_details` | Not scheduled |
| E07 Commercial and Corporate Law | `due_diligence_items` | Not scheduled |
| E07 Commercial and Corporate Law | `completion_conditions` | Not scheduled |
| E08 Employment Law | `employment_matter_details` | Not scheduled |
| E08 Employment Law | `employment_claims` | Not scheduled |
| E09 Immigration Law | `immigration_matter_details` | Not scheduled |
| E09 Immigration Law | `immigration_applications` | Not scheduled |
| F01 Client Portal | `portal_users` | Not scheduled |
| F01 Client Portal | `portal_publications` | Not scheduled |
| F01 Client Portal | `portal_messages` | Not scheduled |
| F02 CRM and Business Development | `leads` | Not scheduled |
| F02 CRM and Business Development | `opportunities` | Not scheduled |
| F02 CRM and Business Development | `referral_sources` | Not scheduled |
| F03 Reporting and Analytics | `report_definitions` | Not scheduled |
| F03 Reporting and Analytics | `report_runs` | Not scheduled |
| F04 Legal Research and Knowledge Management | `knowledge_items` | Not scheduled |
| F04 Legal Research and Knowledge Management | `research_references` | Not scheduled |
| F05 Management Dashboard | `dashboard_preferences` | Not scheduled |
| G01 AI Foundation | `ai_providers` | Not scheduled |
| G01 AI Foundation | `ai_models` | Not scheduled |
| G01 AI Foundation | `ai_prompt_versions` | Not scheduled |
| G01 AI Foundation | `ai_runs` | Not scheduled |
| G01 AI Foundation | `ai_usage` | Not scheduled |
| G02 Document Intelligence | `extraction_schemas` | Not scheduled |
| G02 Document Intelligence | `extraction_runs` | Not scheduled |
| G02 Document Intelligence | `extraction_fields` | Not scheduled |
| G02 Document Intelligence | `extraction_reviews` | Not scheduled |
| G03 Legal AI Assistant | `assistant_sessions` | Not scheduled |
| G03 Legal AI Assistant | `assistant_messages` | Not scheduled |
| G03 Legal AI Assistant | `ai_tool_runs` | Not scheduled |
| G04 Knowledge Retrieval | `knowledge_indexes` | Not scheduled |
| G04 Knowledge Retrieval | `indexed_document_versions` | Not scheduled |
| G05 AI Agents and Automation | `agent_definitions` | Not scheduled |
| G05 AI Agents and Automation | `agent_runs` | Not scheduled |
| G05 AI Agents and Automation | `agent_action_proposals` | Not scheduled |
| G06 AI Communication | `voice_sessions` | Not scheduled |
| G06 AI Communication | `transcription_reviews` | Not scheduled |
