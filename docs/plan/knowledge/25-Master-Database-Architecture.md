# Step 25 — Master Database Architecture

## Concepts and business rules

MySQL 8+ shared schema initially; tenant commercial customer versus firm legal entity. BIGINT internal IDs, ULID public IDs, DECIMAL(19,4) money, UTC timestamps; local legal deadline context. Composite tenant-safe foreign keys plus scoped reads.

## Practical example and follow-up

Matter has no single client or editable balance. Contact identity independent; invoice/payment allocations many-to-many. Posted journals immutable, aggregate balance validation transactional.

## Software design and implementation

Incremental migrations; candidate inventory roughly 500 tables not final schema. Deduplicate names, specify constraints/indexes, version rules and templates. Private storage metadata, encrypted offsite backups and restore tests.

## Prior project specification (supplement)

# Database baseline
MySQL 8+ (exact supported release pending). Shared schema, firm_id on tenant-owned rows; separate subscription tenant if multi-firm customers approved. BIGINT UNSIGNED PK, optional ULID public ID, UTC DATETIME(6), local date/timezone for deadlines, DECIMAL(19,4) money/rates with explicit rounding, CHAR(3) currency. Composite unique (firm_id,id) and matching foreign keys prevent cross-firm references; authorization still required for reads. RESTRICT historical records; no cascade deletion of financial/legal history. JSON only for flexible metadata, not core financial relationships. Version workflows, agreements, templates and policies. Use migrations and test upgrades/restores.

## Core relationship baseline
- firms(id, tenant_id if approved, name, status); firm_users(firm_id,user_id,status) unique pair.
- contacts(id,firm_id,type,display_name,status); individual/organisation detail tables one-to-one; addresses/emails/phones one-to-many.
- clients(id,firm_id,contact_id,client_number,status) unique firm/contact and firm/client_number.
- matters(id,firm_id,matter_number,name,matter_type_id,jurisdiction_id,office_id,status,priority,opened_at,closed_at) unique firm/number.
- matter_clients(firm_id,matter_id,client_id) unique association; matter_participants links contact; participant roles separate junction; team members link staff and role with effective dates.
- matter_relationships(source_matter_id,target_matter_id,type) reject self/cycles for parent links.
- documents→document_versions→document_version_files→stored_files; private storage key, hash, size, scan status.
- invoice_lines and allocations link charges; payments allocated many-to-many to invoices.
- trust_transactions→trust_entries; separate office and estate journals; balances derived from postings.

## Candidate table inventory by owner
### A01 Firm Management
firms, firm_offices, departments, firm_settings

### A02 Staff Management
staff, job_titles, staff_offices, staff_departments, practising_certificates

### A03 User and Access Management
users, firm_users, roles, permissions, user_roles, role_permissions

### A04 Contact Management
contacts, contact_individuals, contact_organisations, contact_addresses, contact_emails, contact_phones, contact_relationships, contact_verifications, contact_authorities

### A05 Client Management
clients

### A06 System Configuration
jurisdictions, practice_areas, matter_types, matter_subtypes, number_sequences

### A07 Notification Management
notifications, notification_preferences, notification_deliveries

### A08 Integration Management
integration_connections, integration_jobs, external_references

### B01 Client Intake
enquiries, consultations, intake_answers

### B02 Conflict Management
conflict_checks, conflict_matches, conflict_decisions, conflict_consents

### B03 Engagement Management
engagements, engagement_matters, instructions, engagement_acceptances

### B04 Matter Management
matters, matter_clients, matter_participants, matter_participant_roles, matter_team_members, matter_relationships, matter_groups

### B05 Workflow Management
workflow_templates, workflow_versions, workflow_instances, workflow_stages, workflow_dependencies

### B06 Task Management
tasks, task_assignments, task_dependencies, task_checklists

### B07 Calendar and Deadlines
calendar_events, deadlines, deadline_revisions

### B08 Document Management
documents, document_versions, document_version_files, stored_files

### B09 Document Automation
document_templates, template_versions, clauses, clause_versions, generation_runs

### B10 Communication Management
communications, communication_participants, communication_threads, communication_documents, file_notes

### B11 Court Proceedings
proceedings, matter_proceedings, proceeding_participants, hearings, court_orders, court_order_obligations, document_filings, document_services

### B12 Matter Closure and Archiving
closure_requests, closure_checks, matter_closure_cycles

### C01 Legal Costs and Agreements
cost_estimates, cost_disclosures, cost_agreements, charging_rules, staff_billing_rates

### C02 Time Recording
time_entries, timer_sessions, time_adjustments

### C03 Disbursement Management
disbursements, disbursement_documents

### C04 Billing and Receivables
invoices, invoice_lines, invoice_time_allocations, invoice_disbursement_allocations, payments, payment_allocations, credit_notes

### C05 Trust Accounting
trust_accounts, trust_ledgers, trust_transactions, trust_entries, trust_reconciliations, trust_authorities, trust_statements

### C06 Office Accounting
office_accounts, office_journals, office_journal_lines, accounting_sync_records

### D01 Legal Compliance
compliance_requirements, compliance_versions, compliance_assessments, compliance_evidence

### D02 Risk Management
risks, risk_assessments, incidents, undertakings, corrective_actions

### D03 Audit Management
audit_logs

### D04 Records Governance
retention_policies, legal_holds, legal_hold_records, disposal_reviews

### E01 Wills and Estate Planning
will_details, will_appointments, will_gifts, will_residue_shares, custody_records

### E02 Probate
estates, estate_matters, probate_applications, probate_grants, probate_requisitions

### E03 Estate Administration
estate_assets, estate_valuations, estate_liabilities, estate_realisations, estate_income, estate_expenses, estate_entitlements, estate_distribution_plans, estate_distributions, estate_journals, estate_journal_lines

### E04 Conveyancing and Property
properties, conveyancing_details, settlement_adjustments

### E05 Family Law
family_matter_details, family_relationships, parenting_arrangements

### E06 Litigation and Dispute Resolution
litigation_details, claims, issues, evidence_items, chronology_events, settlement_offers

### E07 Commercial and Corporate Law
corporate_matter_details, due_diligence_items, completion_conditions

### E08 Employment Law
employment_matter_details, employment_claims

### E09 Immigration Law
immigration_matter_details, immigration_applications

### F01 Client Portal
portal_users, portal_publications, portal_messages

### F02 CRM and Business Development
leads, opportunities, referral_sources

### F03 Reporting and Analytics
report_definitions, report_runs

### F04 Legal Research and Knowledge Management
knowledge_items, research_references

### F05 Management Dashboard
dashboard_preferences

### G01 AI Foundation
ai_providers, ai_models, ai_prompt_versions, ai_runs, ai_usage

### G02 Document Intelligence
extraction_schemas, extraction_runs, extraction_fields, extraction_reviews

### G03 Legal AI Assistant
assistant_sessions, assistant_messages, ai_tool_runs

### G04 Knowledge Retrieval
knowledge_indexes, indexed_document_versions

### G05 AI Agents and Automation
agent_definitions, agent_runs, agent_action_proposals

### G06 AI Communication
voice_sessions, transcription_reviews

Physical column definitions, exact constraints, indexes and migration SQL beyond the core outline are pending module design. Do not generate all tables now.
