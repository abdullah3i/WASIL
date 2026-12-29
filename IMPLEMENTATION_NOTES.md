# WASIL implementation update

This source package builds on the user's latest `FieldTrack_Dark_Theme.zip` archive and the first WASIL expansion package.

## Added in this update
- Sales quotation records with quotation number, organization, subtotal, tax rate, status, validity date, and notes.
- Customer timeline accessible from an organization detail page, aggregating visits, follow-ups, opportunities, and quotations.
- Full JSON backup and restore for organizations, contacts, organization-contact links, visits, follow-ups, products, visit-product links, sales opportunities, and quotations. UUIDs are retained. Restore validates foreign-key references before replacing local records and requires explicit confirmation.
- Date-range reports for today, two days, week, month, or a custom period, with visit/follow-up summaries and CSV/PDF export.
- Follow-up notifications are scheduled when a follow-up is created or edited, rescheduled when reopened, and cancelled when completed or deleted. Notifications require the user's iOS permission; reminders are scheduled for 9:00 AM on the selected due date.
- English/Arabic language selection, right-to-left layout switching, an initial Arabic string catalog, and WASIL display name.
- The selected WASIL app icon is installed in the asset catalog.

## Carried forward from the first expansion
- Sales opportunities / pipeline.
- Google Maps multi-stop route handoff using saved organization addresses.
- iPhone contact picker import and Excel-compatible CSV contact export.
- Organization latitude/longitude fields.

## Known limitations still requiring work
- Arabic translation is partial. The language switch and RTL direction are wired, but not every screen string has an Arabic translation yet.
- Contact export and report export use CSV, which Excel can open; they are not native `.xlsx` workbooks.
- Google Maps opens routes externally. Embedded Google Maps, geocoding, and in-app route calculations require a Google Cloud project, enabled APIs, billing, and an API key.
- Quotation-to-order conversion is not implemented.
- Full UI and data-migration testing must be performed in Xcode on a duplicate of the user's existing app data before replacing a production installation. This environment can parse Swift syntax but does not include Xcode/iOS SDKs, so no iOS build or runtime test was performed.


## Final feature expansion
- Added a local attachment vault. Users can attach files (up to 25 MB each) to organizations or visits; file bytes are stored locally in SwiftData and included in full JSON backups/restores.
- Added quotation line items with quantity, unit price, discount percentage, computed subtotal/VAT/total, and branded PDF generation/share.
- Added a Files tab for viewing, sharing, and deleting attachments.
- Added quotation line-item and attachment records to JSON backup/restore while retaining compatibility with earlier version-1 backups that do not contain these optional arrays.

## Remaining external / validation requirements
- Embedded Google Maps, geocoding, and in-app route calculation still require the user's Google Cloud project, enabled APIs, billing and API key. The current route workflow intentionally opens Google Maps externally.
- Native `.xlsx` export is not included; CSV remains Excel-compatible. Native `.xlsx` requires a maintained workbook-generation implementation or library and additional testing.
- Arabic localization remains partial across legacy screens and some newly added controls.
- No Xcode/iOS SDK is available in this environment. Swift syntax parsing and JSON/archive checks are not substitutes for a full Xcode build, simulator/device testing, or SwiftData migration testing.
