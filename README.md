# WASIL (واصل) — Native iOS Field Sales & Visits CRM

A native, offline-first iPhone application built with **SwiftUI** and **SwiftData** for managing B2B field visits, client accounts, GPS route planning, weighted SAR sales pipelines, universal product catalog imports, and official company-template PDF quotations.

Built as a personal field operations workspace by [Abdullah Almuhaya](https://aalmuhaya.com).

---

## Key Features

- **Executive Home Dashboard** — Monthly visit & SAR sales targets, live timed visit check-in, quick actions, and real-time pipeline & follow-up counters.
- **Field Visits & Unified Client Timeline** — Log meetings, demos, negotiations, outcomes, and next steps with a unified chronological history per organization.
- **One-Tap GPS & Google Maps Route Planner** — Capture client coordinates & addresses via `CoreLocation`, arrange multi-stop daily routes, and launch directly in Google Maps.
- **Direct Client Outreach** — One-tap WhatsApp & phone actions with automatic Saudi phone formatting.
- **Weighted Deal Pipeline (SAR)** — Track opportunities by stage, probability, expected close date, and weighted revenue forecast.
- **Universal Offline Product Catalog Importer** — Import products (name, unit price, SKU, category, and embedded product photos) directly from **PDF** (with Vision OCR fallback), **Excel (`.xlsx`)**, **Word (`.docx`)**, **CSV/TSV**, **JSON**, or **price-list photos** — 100% offline with zero third-party dependencies.
- **Official Company Quotation Form Filler** — Upload your company's official PDF quotation form or letterhead image (plus optional company stamp/signature) once; WASIL automatically fills interactive AcroForm fields or overlays a calibrated bilingual quotation table + 15% VAT on your company letterhead.
- **Smart Follow-Ups & Custom Date-Range Reports** — Exact-time local reminders, quick snooze actions, and instant PDF & CSV visit reports.
- **Private & Local-First** — Local `SwiftData` storage, optional Face ID / Passcode app lock, CloudKit-ready optional iCloud Sync, and timestamped JSON backup/restore via iCloud Drive, Google Drive, or Files.
- **Full Bilingual Support** — Complete Arabic (RTL) and English (LTR) localization (`Localizable.xcstrings`) with Dark and Light modes and a custom **Obsidian & Burnished Copper** Liquid-Glass Floating Tab Bar.

---

## Tech Stack

- **UI:** SwiftUI (iOS 18.0+)
- **Persistence & Sync:** SwiftData (CloudKit-compatible schema)
- **Documents & OCR:** PDFKit, CoreGraphics, Apple Vision (`VNRecognizeTextRequest`), Compression (native OOXML `.xlsx`/`.docx` reader)
- **System Frameworks:** CoreLocation, LocalAuthentication (Face ID), UserNotifications, ContactsUI, PhotosUI

---

## Getting Started

1. Open `FieldTrack.xcodeproj` in **Xcode 16+**.
2. Select the `FieldTrack` target → **Signing & Capabilities** → choose your Apple Developer Team.
   - *(Note: If building with a free Personal Team, temporarily remove the `iCloud` capability in Signing & Capabilities, as CloudKit requires a paid Apple Developer membership.)*
3. Select an iPhone simulator or connected iPhone running **iOS 18.0+** and press **Run (`⌘R`)**.

---

## Project Structure

```text
WASIL/
├── Config/
│   ├── Info.plist                 # Background remote-notification mode for CloudKit
│   └── FieldTrack.entitlements    # iCloud / CloudKit entitlements
├── FieldTrack/
│   ├── FieldTrackApp.swift        # App entry point, SwiftData container & Face ID lock
│   ├── Models.swift               # Core SwiftData models (Organization, Contact, Visit, FollowUp, Product)
│   ├── ContentView.swift          # Home hub, Floating Tab Bar, Settings & Company Profile
│   ├── VisitsView.swift           # Visits log, Check-In timer & Visit → Deal/Quote conversion
│   ├── ContactsView.swift         # Accounts, Contacts & Multi-stop GPS Route Planner
│   ├── ProductsView.swift         # Product catalog with prices, photos & importer trigger
│   ├── FollowUpsView.swift        # Scheduled follow-ups, notifications & snooze
│   ├── WASILExpansion.swift       # Sales Hub & weighted deal pipeline
│   ├── WASILPhase2.swift          # Quotations, Tasks Hub, Date Reports & JSON Backup/Restore
│   ├── WASILFinalFeatures.swift   # Attachments & Quotation PDF Builder
│   ├── WASILCatalogImporter.swift # Universal offline PDF/Word/Excel/CSV/Photo catalog parser
│   ├── WASILQuoteTemplate.swift   # Company PDF/letterhead quotation template filler & live calibration
│   ├── WASILDesignSystem.swift    # Obsidian & Burnished Copper tokens, Field Pulse icons & Floating Pill Bar
│   ├── WASILServices.swift        # GPS capture, WhatsApp quick actions, Face ID & numeric parsing
│   ├── PrivacyInfo.xcprivacy      # Apple Privacy Manifest
│   └── Localizable.xcstrings      # Full Arabic & English localization catalog
└── design-system/wasil/MASTER.md  # Design system documentation
```
