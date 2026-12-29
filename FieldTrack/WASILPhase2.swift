import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import PDFKit
import UIKit

// MARK: - Tasks Hub (Follow-ups + Reports + Files)

struct TasksHubView: View {
    enum Section: String, CaseIterable, Identifiable {
        case followUps
        case reports
        case files

        var id: String { rawValue }

        var titleKey: LocalizedStringKey {
            switch self {
            case .followUps: return "Follow-ups"
            case .reports: return "Reports"
            case .files: return "Files"
            }
        }

        var icon: String {
            switch self {
            case .followUps: return "checklist"
            case .reports: return "chart.bar.xaxis"
            case .files: return "paperclip"
            }
        }
    }

    @Binding var selectedSection: Section
    @State private var showAddFollowUp = false
    @State private var showAddAttachment = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                WASILSegmentedBar(
                    items: Section.allCases,
                    selection: $selectedSection,
                    title: \.titleKey,
                    icon: \.icon
                )
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 10)

                switch selectedSection {
                case .followUps:
                    FollowUpsContentView(showAddFollowUp: $showAddFollowUp)
                case .reports:
                    WASILDateReportsView()
                case .files:
                    WASILAttachmentsContentView(showingAddSheet: $showAddAttachment)
                }
            }
            .background(WASILTheme.canvas.ignoresSafeArea())
            .navigationTitle("Tasks")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if selectedSection == .followUps {
                        Button { showAddFollowUp = true } label: {
                            Image(systemName: "plus").fontWeight(.semibold)
                        }
                    } else if selectedSection == .files {
                        Button { showAddAttachment = true } label: {
                            Image(systemName: "plus").fontWeight(.semibold)
                        }
                    }
                }
            }
            .sheet(isPresented: $showAddFollowUp) { AddFollowUpView() }
            .sheet(isPresented: $showAddAttachment) { AddAttachmentSheet() }
        }
    }
}

// MARK: - Quotations Model & Views

@Model
final class SalesQuotation {
    var id: UUID = UUID()
    var number: String = ""
    var organizationID: UUID = UUID()
    var contactID: UUID?
    var issueDate: Date = Date()
    var validUntil: Date?
    var status: String = "Draft"
    var currencyCode: String = "SAR"
    var subtotal: Double = 0
    var taxRate: Double = 15
    var notes: String = ""
    var createdAt: Date = Date()

    init(number: String, organizationID: UUID) {
        self.number = number
        self.organizationID = organizationID
    }

    var total: Double { subtotal * (1 + taxRate / 100) }
    static let statuses = ["Draft", "Sent", "Accepted", "Rejected", "Expired"]
}

struct QuotationsView: View {
    @State private var showingAdd = false
    var body: some View {
        NavigationStack {
            QuotationsContentView(showingAdd: $showingAdd)
                .navigationTitle("Quotations")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showingAdd = true } label: { Image(systemName: "plus") }
                    }
                }
                .sheet(isPresented: $showingAdd) { AddQuotationView() }
        }
    }
}

struct QuotationsContentView: View {
    @Environment(\.modelContext) private var context
    @Binding var showingAdd: Bool

    @Query(sort: \SalesQuotation.issueDate, order: .reverse) private var quotations: [SalesQuotation]
    @Query private var organizations: [Organization]
    @Query private var allLineItems: [QuotationLineItem]

    @State private var selectedStatus = "All"
    @State private var quoteToDelete: SalesQuotation?

    private var filteredQuotations: [SalesQuotation] {
        selectedStatus == "All" ? quotations : quotations.filter { $0.status == selectedStatus }
    }

    private var acceptedTotal: Double {
        quotations.filter { $0.status == "Accepted" }.reduce(0) { $0 + $1.total }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if !quotations.isEmpty {
                    WASILCard(padding: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Accepted Quotations")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(WASILTheme.inkSecondary)
                                Text(acceptedTotal, format: .currency(code: "SAR").precision(.fractionLength(0)))
                                    .font(.system(.title3, design: .rounded, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(WASILTheme.success)
                            }
                            Spacer()
                            WASILPillBadge(
                                text: LocalizedStringKey("\(quotations.count) total"),
                                icon: "doc.text.fill",
                                color: WASILTheme.indigo
                            )
                        }
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        WASILFilterChip(
                            title: "All",
                            count: quotations.count,
                            isSelected: selectedStatus == "All"
                        ) {
                            withAnimation(.snappy) { selectedStatus = "All" }
                        }

                        ForEach(SalesQuotation.statuses, id: \.self) { status in
                            let count = quotations.filter { $0.status == status }.count
                            WASILFilterChip(
                                title: LocalizedStringKey(status),
                                count: count > 0 ? count : nil,
                                isSelected: selectedStatus == status
                            ) {
                                withAnimation(.snappy) { selectedStatus = status }
                            }
                        }
                    }
                }

                if filteredQuotations.isEmpty {
                    WASILEmptyState(
                        icon: "doc.text.fill",
                        title: "No Quotations",
                        subtitle: "Create a quotation for an organization and export it as a branded PDF.",
                        actionTitle: "New Quotation"
                    ) {
                        showingAdd = true
                    }
                    .padding(.top, 8)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredQuotations) { quote in
                            let orgName = organizations.first { $0.id == quote.organizationID }?.name ?? String(localized: "Unknown organization")
                            let statusColor = WASILTheme.quoteStatusColor(quote.status)

                            NavigationLink {
                                QuotationDetailView(quotation: quote)
                            } label: {
                                WASILCard(padding: 14) {
                                    HStack(spacing: 12) {
                                        WASILIconTile(systemImage: "doc.text.fill", color: statusColor, size: 42)
                                        VStack(alignment: .leading, spacing: 5) {
                                            HStack {
                                                Text(quote.number)
                                                    .font(.system(.headline, design: .rounded, weight: .semibold))
                                                    .foregroundStyle(WASILTheme.inkPrimary)
                                                    .lineLimit(1)
                                                Spacer()
                                                WASILPillBadge(text: LocalizedStringKey(quote.status), color: statusColor)
                                            }
                                            Text(orgName)
                                                .font(.caption)
                                                .foregroundStyle(WASILTheme.inkSecondary)
                                                .lineLimit(1)
                                            HStack {
                                                Text(quote.issueDate.formatted(date: .abbreviated, time: .omitted))
                                                    .font(.caption2)
                                                    .foregroundStyle(WASILTheme.inkTertiary)
                                                Spacer()
                                                Text(quote.total, format: .currency(code: quote.currencyCode))
                                                    .font(.subheadline.weight(.bold))
                                                    .monospacedDigit()
                                                    .foregroundStyle(WASILTheme.inkPrimary)
                                            }
                                        }
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) {
                                    quoteToDelete = quote
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 104)
            .wasilReadableWidth()
        }
        .background(WASILTheme.canvas)
        .confirmationDialog(
            "Delete Quotation?",
            isPresented: Binding(
                get: { quoteToDelete != nil },
                set: { if !$0 { quoteToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let quote = quoteToDelete {
                    for line in allLineItems where line.quotationID == quote.id {
                        context.delete(line)
                    }
                    context.delete(quote)
                    try? context.save()
                    quoteToDelete = nil
                }
            }
            Button("Cancel", role: .cancel) { quoteToDelete = nil }
        } message: {
            Text("This quotation and its line items will be permanently deleted.")
        }
    }
}

struct QuotationPrefillItem: Identifiable {
    let id = UUID()
    let title: String
    let sku: String
    let quantity: Double
}

struct AddQuotationView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Organization.name) private var organizations: [Organization]

    @State private var number = ""
    @State private var organizationID: UUID?
    @State private var subtotal = "0"
    @State private var tax = 15.0
    @State private var status = "Draft"
    @State private var notes = ""

    private let preselectedItems: [QuotationPrefillItem]

    init(preselectedOrganizationID: UUID? = nil, preselectedItems: [QuotationPrefillItem] = []) {
        _organizationID = State(initialValue: preselectedOrganizationID)
        self.preselectedItems = preselectedItems
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Quotation") {
                    TextField("Quotation number", text: $number)
                    Picker("Organization", selection: $organizationID) {
                        Text("Select organization").tag(UUID?.none)
                        ForEach(organizations) { Text($0.name).tag(Optional($0.id)) }
                    }
                    TextField("Subtotal (SAR)", text: $subtotal).keyboardType(.decimalPad)
                    if !subtotal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && WASILNumberParser.parse(subtotal) == nil {
                        Text("Enter a valid number.")
                            .font(.caption)
                            .foregroundStyle(WASILTheme.danger)
                    }
                    Slider(value: $tax, in: 0...25, step: 0.5)
                    LabeledContent("Tax", value: "\(tax.formatted())%")
                    Picker("Status", selection: $status) {
                        ForEach(SalesQuotation.statuses, id: \.self) { Text(LocalizedStringKey($0)).tag($0) }
                    }
                }
                if !preselectedItems.isEmpty {
                    Section("Products from Visit") {
                        ForEach(preselectedItems) { item in
                            HStack {
                                Text(item.title)
                                Spacer()
                                Text("×\(item.quantity.formatted(.number.precision(.fractionLength(0...2))))")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Text("Line items will be added automatically; edit their unit prices inside the quotation.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Section("Notes") { TextEditor(text: $notes).frame(minHeight: 90) }
            }
            .navigationTitle("New Quotation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(number.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || organizationID == nil || WASILNumberParser.parse(subtotal) == nil)
                }
            }
        }
    }

    private func save() {
        guard let organizationID, let amount = WASILNumberParser.parse(subtotal) else { return }
        let item = SalesQuotation(number: number.trimmingCharacters(in: .whitespacesAndNewlines), organizationID: organizationID)
        item.subtotal = max(0, amount)
        item.taxRate = tax
        item.status = status
        item.notes = notes
        context.insert(item)
        for (idx, pre) in preselectedItems.enumerated() {
            let line = QuotationLineItem(quotationID: item.id, title: pre.title, quantity: pre.quantity, unitPrice: 0)
            line.sku = pre.sku
            line.sortOrder = idx
            context.insert(line)
        }
        try? context.save()
        dismiss()
    }
}

struct QuotationDetailView: View {
    @Bindable var quotation: SalesQuotation
    @Query private var organizations: [Organization]
    @Query private var allLineItems: [QuotationLineItem]
    @Environment(\.modelContext) private var context
    @State private var showingAddLine = false
    @State private var pdfURL: URL?
    @State private var previewPDFData: Data?
    @State private var showingPDFPreview = false

    private var lineItems: [QuotationLineItem] {
        allLineItems.filter { $0.quotationID == quotation.id }.sorted { $0.sortOrder < $1.sortOrder }
    }
    private var calculatedSubtotal: Double {
        lineItems.isEmpty ? quotation.subtotal : lineItems.reduce(0) { $0 + $1.lineTotal }
    }
    private var calculatedTotal: Double {
        calculatedSubtotal * (1 + quotation.taxRate / 100)
    }

    var body: some View {
        Form {
            Section("Quotation") {
                TextField("Number", text: $quotation.number)
                LabeledContent("Organization", value: organizations.first { $0.id == quotation.organizationID }?.name ?? String(localized: "Unknown"))
                TextField("Tax %", value: $quotation.taxRate, format: .number).keyboardType(.decimalPad)
                Picker("Status", selection: $quotation.status) {
                    ForEach(SalesQuotation.statuses, id: \.self) { Text(LocalizedStringKey($0)).tag($0) }
                }
                LabeledContent("Subtotal", value: calculatedSubtotal.formatted(.currency(code: quotation.currencyCode)))
                LabeledContent("Total", value: calculatedTotal.formatted(.currency(code: quotation.currencyCode)))
                DatePicker("Issue date", selection: $quotation.issueDate, displayedComponents: .date)
                DatePicker("Valid until", selection: Binding(get: { quotation.validUntil ?? .now }, set: { quotation.validUntil = $0 }), displayedComponents: .date)
            }
            Section {
                if lineItems.isEmpty {
                    Text("No line items. Add products or services to calculate the quotation total.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ForEach(lineItems) { line in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(line.title).font(.headline)
                        Text("\(line.quantity.formatted()) × \(line.unitPrice.formatted(.currency(code: quotation.currencyCode))) · \(String(localized: "Discount")) \(line.discountPercent.formatted())%")
                            .font(.caption).foregroundStyle(.secondary)
                        HStack {
                            Spacer()
                            Text(line.lineTotal, format: .currency(code: quotation.currencyCode)).fontWeight(.semibold)
                        }
                    }
                }.onDelete { offsets in
                    let deletedSet = Set(offsets.map { lineItems[$0].id })
                    let remainingTotal = lineItems
                        .filter { !deletedSet.contains($0.id) }
                        .reduce(0) { $0 + $1.lineTotal }
                    offsets.map { lineItems[$0] }.forEach(context.delete)
                    quotation.subtotal = remainingTotal
                    try? context.save()
                }
                Button { showingAddLine = true } label: { Label("Add line item", systemImage: "plus") }
            } header: { Text("Products and services") }
            Section("Notes") { TextEditor(text: $quotation.notes).frame(minHeight: 90) }
            Section("Export & Company Form") {
                NavigationLink {
                    WASILQuoteTemplateSettingsView()
                } label: {
                    HStack {
                        Label("Company Quotation Form", systemImage: "doc.badge.gearshape")
                        Spacer()
                        Text(WASILQuoteTemplateStore.isActive ? "Active" : "Default")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(WASILQuoteTemplateStore.isActive ? WASILTheme.success : WASILTheme.inkSecondary)
                    }
                }
                Button { exportPDF(openPreview: true) } label: {
                    Label("Generate & Preview Quotation PDF", systemImage: "doc.richtext")
                }
                if let pdfURL { ShareLink(item: pdfURL) { Label("Share PDF", systemImage: "square.and.arrow.up") } }
                if let org = organizations.first(where: { $0.id == quotation.organizationID }),
                   let waURL = WASILQuickActions.whatsAppURL(
                    phone: org.phone,
                    message: "\(WASILCompanyProfile.current.name) — \(String(localized: "Quotation")) \(quotation.number) (\(calculatedTotal.formatted(.currency(code: quotation.currencyCode))))"
                   ) {
                    Link(destination: waURL) {
                        Label("Message Client on WhatsApp", systemImage: "message.fill")
                            .foregroundStyle(WASILTheme.success)
                    }
                }
            }
        }
        .navigationTitle("Quotation")
        .navigationBarTitleDisplayMode(.inline)
        .wasilHidesTabBar()
        .sheet(isPresented: $showingAddLine) {
            AddQuotationLineItemView(
                quotation: quotation,
                nextSortOrder: lineItems.count,
                currentItemsTotal: lineItems.reduce(0) { $0 + $1.lineTotal }
            )
        }
        .sheet(isPresented: $showingPDFPreview) {
            if let previewPDFData {
                WASILPDFPreviewSheet(title: "Quotation Preview", pdfData: previewPDFData, shareURL: pdfURL)
            }
        }
        .onDisappear { quotation.subtotal = calculatedSubtotal; try? context.save() }
    }

    private func exportPDF(openPreview: Bool = false) {
        guard let organization = organizations.first(where: { $0.id == quotation.organizationID }) else { return }
        let data = QuotationPDFBuilder.make(quotation: quotation, organization: organization, items: lineItems)
        let safeNumber = quotation.number.replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("WASIL-Quotation-\(safeNumber).pdf")
        do {
            try data.write(to: url, options: .atomic)
            pdfURL = url
            previewPDFData = data
            if openPreview { showingPDFPreview = true }
        } catch {
            pdfURL = nil
        }
    }
}

struct AddQuotationLineItemView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Product.name) private var products: [Product]

    let quotation: SalesQuotation
    let nextSortOrder: Int
    let currentItemsTotal: Double

    @State private var selectedCatalogProductID: UUID?
    @State private var title = ""
    @State private var sku = ""
    @State private var quantity = "1"
    @State private var unitPrice = ""
    @State private var discount = "0"

    private var activeProducts: [Product] {
        products.filter(\.isActive)
    }

    var body: some View {
        NavigationStack {
            Form {
                if !activeProducts.isEmpty {
                    Section("Pick from Catalog") {
                        Picker("Product", selection: $selectedCatalogProductID) {
                            Text("Custom item").tag(UUID?.none)
                            ForEach(activeProducts) { product in
                                Text(product.sku.isEmpty ? product.name : "\(product.name) (\(product.sku))")
                                    .tag(Optional(product.id))
                            }
                        }
                        .onChange(of: selectedCatalogProductID) { _, newID in
                            if let newID, let product = activeProducts.first(where: { $0.id == newID }) {
                                title = product.name
                                sku = product.sku
                                if product.unitPrice > 0 {
                                    unitPrice = product.unitPrice.truncatingRemainder(dividingBy: 1) == 0
                                        ? String(format: "%.0f", product.unitPrice)
                                        : String(format: "%.2f", product.unitPrice)
                                }
                            }
                        }
                    }
                }

                Section("Line Item Details") {
                    TextField("Product or service", text: $title)
                    TextField("SKU / Reference (optional)", text: $sku)
                    TextField("Quantity", text: $quantity).keyboardType(.decimalPad)
                    TextField("Unit price (SAR)", text: $unitPrice).keyboardType(.decimalPad)
                    if (!quantity.isEmpty && WASILNumberParser.parse(quantity) == nil) ||
                        (!unitPrice.isEmpty && WASILNumberParser.parse(unitPrice) == nil) {
                        Text("Enter a valid number.")
                            .font(.caption)
                            .foregroundStyle(WASILTheme.danger)
                    }
                    TextField("Discount %", text: $discount).keyboardType(.decimalPad)
                }
            }
            .navigationTitle("Add Line Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(
                            title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                            WASILNumberParser.parse(quantity) == nil ||
                            WASILNumberParser.parse(unitPrice) == nil
                        )
                }
            }
        }
    }

    private func save() {
        let item = QuotationLineItem(
            quotationID: quotation.id,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            quantity: max(0, WASILNumberParser.parse(quantity) ?? 1),
            unitPrice: max(0, WASILNumberParser.parse(unitPrice) ?? 0)
        )
        item.sku = sku
        item.discountPercent = min(100, max(0, WASILNumberParser.parse(discount) ?? 0))
        item.sortOrder = nextSortOrder
        context.insert(item)
        quotation.subtotal = currentItemsTotal + item.lineTotal
        try? context.save()
        dismiss()
    }
}

// MARK: - Backup and restore. IDs are preserved so references remain connected.

struct WASILBackup: Codable {
    var formatVersion = 1
    var createdAt = Date()
    var organizations: [OrganizationRecord]
    var contacts: [ContactRecord]
    var links: [OrganizationContactRecord]
    var visits: [VisitRecord]
    var followUps: [FollowUpRecord]
    var products: [ProductRecord]
    var visitProducts: [VisitProductRecord]
    var opportunities: [OpportunityRecord]
    var quotations: [QuotationRecord]
    var quotationLineItems: [QuotationLineItemRecord]? = []
    var attachments: [AttachmentRecord]? = []

    @MainActor
    init(context: ModelContext) throws {
        organizations = try context.fetch(FetchDescriptor<Organization>()).map(OrganizationRecord.init)
        contacts = try context.fetch(FetchDescriptor<Contact>()).map(ContactRecord.init)
        links = try context.fetch(FetchDescriptor<OrganizationContact>()).map(OrganizationContactRecord.init)
        visits = try context.fetch(FetchDescriptor<Visit>()).map(VisitRecord.init)
        followUps = try context.fetch(FetchDescriptor<FollowUp>()).map(FollowUpRecord.init)
        products = try context.fetch(FetchDescriptor<Product>()).map(ProductRecord.init)
        visitProducts = try context.fetch(FetchDescriptor<VisitProduct>()).map(VisitProductRecord.init)
        opportunities = try context.fetch(FetchDescriptor<SalesOpportunity>()).map(OpportunityRecord.init)
        quotations = try context.fetch(FetchDescriptor<SalesQuotation>()).map(QuotationRecord.init)
        quotationLineItems = try context.fetch(FetchDescriptor<QuotationLineItem>()).map(QuotationLineItemRecord.init)
        attachments = try context.fetch(FetchDescriptor<WASILAttachment>()).map(AttachmentRecord.init)
    }

    @MainActor
    func restore(into context: ModelContext) throws {
        guard formatVersion == 1 else { throw BackupError.unsupportedVersion }
        let orgIDs = Set(organizations.map(\.id))
        let contactIDs = Set(contacts.map(\.id))
        let visitIDs = Set(visits.map(\.id))
        let productIDs = Set(products.map(\.id))
        let quotationIDs = Set(quotations.map(\.id))
        guard links.allSatisfy({ orgIDs.contains($0.organizationID) && contactIDs.contains($0.contactID) }),
              visits.allSatisfy({ orgIDs.contains($0.organizationID) && ($0.contactID == nil || contactIDs.contains($0.contactID!)) }),
              followUps.allSatisfy({ orgIDs.contains($0.organizationID) && ($0.contactID == nil || contactIDs.contains($0.contactID!)) && ($0.visitID == nil || visitIDs.contains($0.visitID!)) }),
              opportunities.allSatisfy({ orgIDs.contains($0.organizationID) && ($0.contactID == nil || contactIDs.contains($0.contactID!)) && ($0.productID == nil || productIDs.contains($0.productID!)) }),
              quotations.allSatisfy({ orgIDs.contains($0.organizationID) && ($0.contactID == nil || contactIDs.contains($0.contactID!)) }),
              visitProducts.allSatisfy({ visitIDs.contains($0.visitID) && productIDs.contains($0.productID) }),
              (quotationLineItems ?? []).allSatisfy({ quotationIDs.contains($0.quotationID) }),
              (attachments ?? []).allSatisfy({ $0.ownerType == "Organization" ? orgIDs.contains($0.ownerID) : ($0.ownerType == "Visit" && visitIDs.contains($0.ownerID)) })
              else { throw BackupError.invalidReferences }

        try deleteAll(context, Organization.self); try deleteAll(context, Contact.self); try deleteAll(context, OrganizationContact.self)
        try deleteAll(context, Visit.self); try deleteAll(context, FollowUp.self); try deleteAll(context, Product.self)
        try deleteAll(context, VisitProduct.self); try deleteAll(context, SalesOpportunity.self); try deleteAll(context, SalesQuotation.self)
        try deleteAll(context, QuotationLineItem.self); try deleteAll(context, WASILAttachment.self)
        organizations.forEach { context.insert($0.make()) }; contacts.forEach { context.insert($0.make()) }
        links.forEach { context.insert($0.make()) }; visits.forEach { context.insert($0.make()) }
        followUps.forEach { context.insert($0.make()) }; products.forEach { context.insert($0.make()) }
        visitProducts.forEach { context.insert($0.make()) }; opportunities.forEach { context.insert($0.make()) }
        quotations.forEach { context.insert($0.make()) }
        (quotationLineItems ?? []).forEach { context.insert($0.make()) }
        (attachments ?? []).forEach { context.insert($0.make()) }
        try context.save()
    }

    private func deleteAll<T: PersistentModel>(_ context: ModelContext, _ type: T.Type) throws {
        for item in try context.fetch(FetchDescriptor<T>()) { context.delete(item) }
    }

    enum BackupError: LocalizedError {
        case unsupportedVersion
        case invalidReferences

        var errorDescription: String? {
            switch self {
            case .unsupportedVersion:
                return String(localized: "This backup file version is not supported by this version of WASIL.")
            case .invalidReferences:
                return String(localized: "This backup file contains invalid or broken links between records.")
            }
        }
    }
}

struct OrganizationRecord: Codable { var id: UUID; var name: String; var type: String; var city: String; var address: String; var latitude: Double?; var longitude: Double?; var phone: String; var website: String; var notes: String; var createdAt: Date
    @MainActor init(_ x: Organization) { id=x.id; name=x.name; type=x.type; city=x.city; address=x.address; latitude=x.latitude; longitude=x.longitude; phone=x.phone; website=x.website; notes=x.notes; createdAt=x.createdAt }
    @MainActor func make() -> Organization { let x=Organization(name:name,type:type); x.id=id; x.city=city; x.address=address; x.latitude=latitude; x.longitude=longitude; x.phone=phone; x.website=website; x.notes=notes; x.createdAt=createdAt; return x }
}
struct ContactRecord: Codable { var id:UUID; var firstName:String; var lastName:String; var phone:String; var email:String; var notes:String; var createdAt:Date
    @MainActor init(_ x:Contact) { id=x.id; firstName=x.firstName; lastName=x.lastName; phone=x.phone; email=x.email; notes=x.notes; createdAt=x.createdAt }
    @MainActor func make()->Contact { let x=Contact(firstName:firstName,lastName:lastName); x.id=id; x.phone=phone; x.email=email; x.notes=notes; x.createdAt=createdAt; return x }
}
struct OrganizationContactRecord: Codable { var id:UUID; var organizationID:UUID; var contactID:UUID; var jobTitle:String; var department:String; var isPrimary:Bool
    @MainActor init(_ x:OrganizationContact) { id=x.id; organizationID=x.organizationID; contactID=x.contactID; jobTitle=x.jobTitle; department=x.department; isPrimary=x.isPrimary }
    @MainActor func make()->OrganizationContact { let x=OrganizationContact(organizationID:organizationID,contactID:contactID,jobTitle:jobTitle,department:department); x.id=id; x.isPrimary=isPrimary; return x }
}
struct VisitRecord: Codable { var id:UUID; var organizationID:UUID; var contactID:UUID?; var startTime:Date; var endTime:Date?; var visitType:String; var notes:String; var outcome:String; var nextStep:String; var followUpDate:Date?; var createdAt:Date
    @MainActor init(_ x:Visit) { id=x.id; organizationID=x.organizationID; contactID=x.contactID; startTime=x.startTime; endTime=x.endTime; visitType=x.visitType; notes=x.notes; outcome=x.outcome; nextStep=x.nextStep; followUpDate=x.followUpDate; createdAt=x.createdAt }
    @MainActor func make()->Visit { let x=Visit(organizationID:organizationID,contactID:contactID,startTime:startTime,visitType:visitType); x.id=id; x.endTime=endTime; x.notes=notes; x.outcome=outcome; x.nextStep=nextStep; x.followUpDate=followUpDate; x.createdAt=createdAt; return x }
}
struct FollowUpRecord: Codable { var id:UUID; var organizationID:UUID; var contactID:UUID?; var visitID:UUID?; var title:String; var dueDate:Date; var status:String; var notes:String; var createdAt:Date
    @MainActor init(_ x:FollowUp) { id=x.id; organizationID=x.organizationID; contactID=x.contactID; visitID=x.visitID; title=x.title; dueDate=x.dueDate; status=x.status; notes=x.notes; createdAt=x.createdAt }
    @MainActor func make()->FollowUp { let x=FollowUp(organizationID:organizationID,title:title,dueDate:dueDate); x.id=id; x.contactID=contactID; x.visitID=visitID; x.status=status; x.notes=notes; x.createdAt=createdAt; return x }
}
struct ProductRecord: Codable { var id:UUID; var name:String; var category:String; var sku:String; var unitPrice:Double?; var imageData:Data?; var notes:String; var isActive:Bool
    @MainActor init(_ x:Product) { id=x.id; name=x.name; category=x.category; sku=x.sku; unitPrice=x.unitPrice; imageData=x.imageData; notes=x.notes; isActive=x.isActive }
    @MainActor func make()->Product { let x=Product(name:name,category:category,unitPrice:unitPrice ?? 0); x.id=id; x.sku=sku; x.imageData=imageData; x.notes=notes; x.isActive=isActive; return x }
}
struct VisitProductRecord: Codable { var id:UUID; var visitID:UUID; var productID:UUID; var notes:String; var quantity:Double; var interestLevel:String
    @MainActor init(_ x:VisitProduct) { id=x.id; visitID=x.visitID; productID=x.productID; notes=x.notes; quantity=x.quantity; interestLevel=x.interestLevel }
    @MainActor func make()->VisitProduct { let x=VisitProduct(visitID:visitID,productID:productID); x.id=id; x.notes=notes; x.quantity=quantity; x.interestLevel=interestLevel; return x }
}
struct OpportunityRecord: Codable { var id:UUID; var title:String; var organizationID:UUID; var contactID:UUID?; var productID:UUID?; var estimatedValue:Double; var currencyCode:String; var stage:String; var probability:Int; var expectedCloseDate:Date?; var notes:String; var lossReason:String; var createdAt:Date; var updatedAt:Date
    @MainActor init(_ x:SalesOpportunity) { id=x.id; title=x.title; organizationID=x.organizationID; contactID=x.contactID; productID=x.productID; estimatedValue=x.estimatedValue; currencyCode=x.currencyCode; stage=x.stage; probability=x.probability; expectedCloseDate=x.expectedCloseDate; notes=x.notes; lossReason=x.lossReason; createdAt=x.createdAt; updatedAt=x.updatedAt }
    @MainActor func make()->SalesOpportunity { let x=SalesOpportunity(title:title,organizationID:organizationID); x.id=id; x.contactID=contactID; x.productID=productID; x.estimatedValue=estimatedValue; x.currencyCode=currencyCode; x.stage=stage; x.probability=probability; x.expectedCloseDate=expectedCloseDate; x.notes=notes; x.lossReason=lossReason; x.createdAt=createdAt; x.updatedAt=updatedAt; return x }
}
struct QuotationRecord: Codable { var id:UUID; var number:String; var organizationID:UUID; var contactID:UUID?; var issueDate:Date; var validUntil:Date?; var status:String; var currencyCode:String; var subtotal:Double; var taxRate:Double; var notes:String; var createdAt:Date
    @MainActor init(_ x:SalesQuotation) { id=x.id; number=x.number; organizationID=x.organizationID; contactID=x.contactID; issueDate=x.issueDate; validUntil=x.validUntil; status=x.status; currencyCode=x.currencyCode; subtotal=x.subtotal; taxRate=x.taxRate; notes=x.notes; createdAt=x.createdAt }
    @MainActor func make()->SalesQuotation { let x=SalesQuotation(number:number,organizationID:organizationID); x.id=id; x.contactID=contactID; x.issueDate=issueDate; x.validUntil=validUntil; x.status=status; x.currencyCode=currencyCode; x.subtotal=subtotal; x.taxRate=taxRate; x.notes=notes; x.createdAt=createdAt; return x }
}
struct QuotationLineItemRecord: Codable { var id: UUID; var quotationID: UUID; var title: String; var sku: String; var quantity: Double; var unitPrice: Double; var discountPercent: Double; var sortOrder: Int
    @MainActor init(_ x: QuotationLineItem) { id=x.id; quotationID=x.quotationID; title=x.title; sku=x.sku; quantity=x.quantity; unitPrice=x.unitPrice; discountPercent=x.discountPercent; sortOrder=x.sortOrder }
    @MainActor func make() -> QuotationLineItem { let x=QuotationLineItem(quotationID:quotationID,title:title,quantity:quantity,unitPrice:unitPrice); x.id=id; x.sku=sku; x.discountPercent=discountPercent; x.sortOrder=sortOrder; return x }
}
struct AttachmentRecord: Codable { var id: UUID; var title: String; var fileName: String; var contentType: String; var ownerType: String; var ownerID: UUID; var fileData: Data; var createdAt: Date
    @MainActor init(_ x: WASILAttachment) { id=x.id; title=x.title; fileName=x.fileName; contentType=x.contentType; ownerType=x.ownerType; ownerID=x.ownerID; fileData=x.fileData; createdAt=x.createdAt }
    @MainActor func make() -> WASILAttachment { let x=WASILAttachment(title:title,fileName:fileName,contentType:contentType,ownerType:ownerType,ownerID:ownerID,fileData:fileData); x.id=id; x.createdAt=createdAt; return x }
}

struct WASILBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

// MARK: - Executive Date-Range Reporting

struct WASILDateReportsView: View {
    @Query(sort: \Visit.startTime, order: .reverse) private var visits: [Visit]
    @Query private var organizations: [Organization]
    @Query private var followUps: [FollowUp]
    @Query private var visitProducts: [VisitProduct]

    @State private var startDate = Calendar.current.date(byAdding: .day, value: -6, to: .now) ?? .now
    @State private var endDate = Date.now
    @State private var preset = "Week"
    @State private var pdfURL: URL?
    @State private var showingPDFShare = false
    @State private var csvDocument: WASILCSVDocument?
    @State private var showingCSVExporter = false

    private let presets = ["Today", "2 Days", "Week", "Month", "Custom"]

    private var rangeVisits: [Visit] {
        let start = Calendar.current.startOfDay(for: startDate)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: endDate)) ?? endDate
        return visits.filter { $0.startTime >= start && $0.startTime < end }
    }

    private var rangeFollowUps: [FollowUp] {
        let start = Calendar.current.startOfDay(for: startDate)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: endDate)) ?? endDate
        return followUps.filter { $0.dueDate >= start && $0.dueDate < end }
    }

    private var visitTypeBreakdown: [(String, Int)] {
        let grouped = Dictionary(grouping: rangeVisits, by: \.visitType)
        return grouped.map { ($0.key, $0.value.count) }.sorted { $0.1 > $1.1 }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Period Filter Chips
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(presets, id: \.self) { item in
                            WASILFilterChip(
                                title: LocalizedStringKey(item),
                                isSelected: preset == item
                            ) {
                                withAnimation(.snappy) {
                                    preset = item
                                    applyPreset(item)
                                }
                            }
                        }
                    }
                }

                // Date Range Card
                WASILCard(padding: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Reporting Period", systemImage: "calendar")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(WASILTheme.accent)
                            Spacer()
                            Text("\(startDate.formatted(date: .abbreviated, time: .omitted)) – \(endDate.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(WASILTheme.inkSecondary)
                        }

                        if preset == "Custom" {
                            Divider()
                            DatePicker("From", selection: $startDate, displayedComponents: .date)
                                .font(.subheadline)
                            DatePicker("To", selection: $endDate, in: startDate..., displayedComponents: .date)
                                .font(.subheadline)
                        }
                    }
                }

                // KPI Grid
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                    spacing: 10
                ) {
                    WASILStatTile(
                        title: "Visits",
                        value: "\(rangeVisits.count)",
                        subtitle: "In period",
                        icon: "location.fill",
                        color: WASILTheme.accent
                    )
                    WASILStatTile(
                        title: "Organizations",
                        value: "\(Set(rangeVisits.map(\.organizationID)).count)",
                        subtitle: "Visited",
                        icon: "building.2.fill",
                        color: WASILTheme.info
                    )
                    WASILStatTile(
                        title: "Follow-ups due",
                        value: "\(rangeFollowUps.count)",
                        subtitle: "Scheduled",
                        icon: "clock.fill",
                        color: WASILTheme.warning
                    )
                    WASILStatTile(
                        title: "Completed",
                        value: "\(rangeFollowUps.filter { $0.status == "Completed" }.count)",
                        subtitle: "Follow-ups",
                        icon: "checkmark.circle.fill",
                        color: WASILTheme.success
                    )
                }

                // Visit Type Breakdown Chart Card
                if !visitTypeBreakdown.isEmpty {
                    WASILCard(padding: 16) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Visits by Type")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(WASILTheme.inkPrimary)

                            let maxCount = max(1, visitTypeBreakdown.first?.1 ?? 1)
                            ForEach(visitTypeBreakdown, id: \.0) { type, count in
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text(LocalizedStringKey(type))
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(WASILTheme.inkPrimary)
                                        Spacer()
                                        Text("\(count)")
                                            .font(.caption.weight(.bold))
                                            .monospacedDigit()
                                            .foregroundStyle(WASILTheme.accent)
                                    }
                                    GeometryReader { proxy in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(WASILTheme.surfaceElevated).frame(height: 6)
                                            Capsule()
                                                .fill(WASILTheme.accent)
                                                .frame(width: proxy.size.width * CGFloat(count) / CGFloat(maxCount), height: 6)
                                        }
                                    }
                                    .frame(height: 6)
                                }
                            }
                        }
                    }
                }

                // Export Actions
                HStack(spacing: 10) {
                    Button {
                        generatePDF()
                    } label: {
                        Label("Export PDF", systemImage: "doc.richtext.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: WASILIconSize.touchTarget)
                            .background(WASILTheme.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    .buttonStyle(WASILPressButtonStyle())

                    Button {
                        csvDocument = WASILCSVDocument(data: Data(reportCSV.utf8))
                        showingCSVExporter = true
                    } label: {
                        Label("Export CSV", systemImage: "tablecells.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(WASILTheme.inkPrimary)
                            .frame(maxWidth: .infinity, minHeight: WASILIconSize.touchTarget)
                            .background(WASILTheme.surface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .strokeBorder(WASILTheme.border, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    .buttonStyle(WASILPressButtonStyle())
                }

                // Visit Log
                WASILSectionHeader(title: "Visit Log")

                if rangeVisits.isEmpty {
                    WASILEmptyState(
                        icon: "chart.bar.xaxis",
                        title: "No visits in this period",
                        subtitle: "Choose a wider period or record new field visits."
                    )
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(rangeVisits) { visit in
                            NavigationLink {
                                VisitDetailView(visit: visit)
                            } label: {
                                WASILCard(padding: 14) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack {
                                            Text(organizations.first { $0.id == visit.organizationID }?.name ?? String(localized: "Unknown organization"))
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(WASILTheme.inkPrimary)
                                            Spacer()
                                            Text(visit.startTime.formatted(date: .abbreviated, time: .shortened))
                                                .font(.caption2)
                                                .foregroundStyle(WASILTheme.inkTertiary)
                                        }
                                        WASILPillBadge(text: LocalizedStringKey(visit.visitType), color: WASILTheme.accent)
                                        if !visit.outcome.isEmpty {
                                            Text(visit.outcome)
                                                .font(.caption)
                                                .foregroundStyle(WASILTheme.inkSecondary)
                                                .lineLimit(2)
                                        }
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 104)
            .wasilReadableWidth()
        }
        .background(WASILTheme.canvas)
        .fileExporter(isPresented: $showingCSVExporter, document: csvDocument, contentType: .commaSeparatedText, defaultFilename: "WASIL-Visit-Report") { _ in }
        .sheet(isPresented: $showingPDFShare) {
            NavigationStack {
                VStack(spacing: 16) {
                    WASILIconTile(systemImage: "doc.richtext.fill", color: WASILTheme.accent, size: 58)
                    Text("Your PDF report is ready.")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                    if let pdfURL {
                        ShareLink(item: pdfURL) {
                            Label("Share PDF", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding()
                .navigationTitle("Export Report")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showingPDFShare = false }
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }

    private func applyPreset(_ value: String) {
        let today = Calendar.current.startOfDay(for: .now)
        switch value {
        case "Today": startDate = today; endDate = today
        case "2 Days": startDate = Calendar.current.date(byAdding: .day, value: -1, to: today) ?? today; endDate = today
        case "Week": startDate = Calendar.current.date(byAdding: .day, value: -6, to: today) ?? today; endDate = today
        case "Month": startDate = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: today)) ?? today; endDate = today
        default: break
        }
    }

    private func generatePDF() {
        let pageBounds = CGRect(x: 0, y: 0, width: 595, height: 842)
        let renderer = UIGraphicsPDFRenderer(bounds: pageBounds)
        let data = renderer.pdfData { pdf in
            var y: CGFloat = 48
            let left: CGFloat = 42
            let profile = WASILCompanyProfile.current
            let logo = WASILCompanyProfile.loadLogo()
            func drawFooter() {
                "\(profile.name) · WASIL Field CRM".draw(
                    at: CGPoint(x: left, y: 810),
                    withAttributes: [.font: UIFont.italicSystemFont(ofSize: 8), .foregroundColor: UIColor.gray]
                )
            }
            func beginPage() {
                pdf.beginPage()
                y = 48
                drawFooter()
            }
            func draw(_ text: String, size: CGFloat = 10, bold: Bool = false, color: UIColor = .darkGray) {
                let font = bold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size)
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                let bounding = (text as NSString).boundingRect(
                    with: CGSize(width: CGFloat(510), height: CGFloat.greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: attributes,
                    context: nil
                )
                let height = max(16, ceil(bounding.height) + 4)
                if y + height > 790 { beginPage() }
                let rect = CGRect(x: left, y: y, width: 510, height: height)
                (text as NSString).draw(in: rect, withAttributes: attributes)
                y += height + 2
            }
            beginPage()
            if let logo {
                let logoRect = CGRect(x: 485, y: 42, width: 68, height: 68)
                logo.draw(in: logoRect)
            }
            draw(profile.name, size: 22, bold: true, color: UIColor(red: 0.77, green: 0.49, blue: 0.33, alpha: 1))
            if !profile.vatNumber.isEmpty { draw("VAT: \(profile.vatNumber)", size: 9) }
            let contactLine = [profile.phone, profile.email].filter { !$0.isEmpty }.joined(separator: " · ")
            if !contactLine.isEmpty { draw(contactLine, size: 9) }
            y += 4
            draw("VISIT ACTIVITY REPORT", size: 13, bold: true)
            draw("Period: \(startDate.formatted(date: .abbreviated, time: .omitted)) - \(endDate.formatted(date: .abbreviated, time: .omitted))")
            y += 10
            draw("Summary", size: 12, bold: true)
            draw("Visits: \(rangeVisits.count)")
            draw("Organizations: \(Set(rangeVisits.map(\.organizationID)).count)")
            draw("Follow-ups due: \(rangeFollowUps.count)")
            draw("Completed follow-ups: \(rangeFollowUps.filter { $0.status == "Completed" }.count)")
            y += 10
            draw("Visit log", size: 12, bold: true)
            for visit in rangeVisits {
                if y > 740 { beginPage() }
                let organizationName = organizations.first { $0.id == visit.organizationID }?.name ?? "Unknown organization"
                draw(organizationName, size: 11, bold: true)
                draw("\(visit.startTime.formatted(date: .abbreviated, time: .shortened)) · \(visit.visitType)", size: 9)
                if !visit.outcome.isEmpty { draw("Outcome: \(visit.outcome)", size: 9) }
                if !visit.nextStep.isEmpty { draw("Next step: \(visit.nextStep)", size: 9) }
                if !visit.notes.isEmpty { draw("Notes: \(visit.notes)", size: 9) }
                y += 6
            }
            if rangeVisits.isEmpty { draw("No visits recorded in this period.") }
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("WASIL-Visit-Report-\(UUID().uuidString).pdf")
        do {
            try data.write(to: url, options: .atomic)
            pdfURL = url
            showingPDFShare = true
        } catch {
            pdfURL = nil
        }
    }

    private var reportCSV: String {
        let rows = ["Date,Organization,Visit Type,Notes,Outcome,Next Step"] + rangeVisits.map { v in
            [v.startTime.ISO8601Format(), organizations.first { $0.id == v.organizationID }?.name ?? "", v.visitType, v.notes, v.outcome, v.nextStep].map(csv).joined(separator: ",")
        }
        return "\u{FEFF}" + rows.joined(separator: "\n")
    }

    private func csv(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
}

// MARK: - Backup & Restore Settings

struct WASILDataSettingsView: View {
    @Environment(\.modelContext) private var context
    @AppStorage("wasilLastBackupTimestamp") private var lastBackupTimestamp: Double = 0
    @State private var backupDocument: WASILBackupDocument?
    @State private var showingBackupExporter = false
    @State private var shareBackupURL: IdentifiableURL?
    @State private var showingRestoreImporter = false
    @State private var showingRestoreConfirmation = false
    @State private var pendingBackup: WASILBackup?
    @State private var statusMessage = ""
    @State private var showingStatus = false

    private struct IdentifiableURL: Identifiable {
        let id = UUID()
        let url: URL
    }

    private var backupFilename: String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return "WASIL-Backup-\(formatter.string(from: Date()))"
    }

    var body: some View {
        List {
            Section("Cloud & Local Backup") {
                Button { createBackupForFiles() } label: {
                    Label("Save to iCloud Drive, Google Drive or Files", systemImage: "icloud.and.arrow.up")
                }

                Button { createBackupForShare() } label: {
                    Label("Send Backup to Google Drive / Share", systemImage: "square.and.arrow.up")
                }

                if lastBackupTimestamp > 0 {
                    HStack {
                        Text("Last Backup")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(Date(timeIntervalSince1970: lastBackupTimestamp).formatted(date: .abbreviated, time: .shortened))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(WASILTheme.success)
                    }
                }

                Text("Exports a complete JSON backup of all organizations, contacts, visits, follow-ups, products, deals, quotations, and attachments. Choose Google Drive, iCloud Drive, or any cloud folder directly from iOS Files or Share.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Restore") {
                Button { showingRestoreImporter = true } label: {
                    Label("Restore from Cloud or Files", systemImage: "arrow.counterclockwise.icloud")
                }
                Text("Select a WASIL JSON backup from iCloud Drive, Google Drive, or Files. Restoring replaces the current local database—export a fresh backup first.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Privacy") {
                Label("Private on-device & personal cloud", systemImage: "lock.shield")
                Text("WASIL does not use third-party servers. Your data stays on your device, in your personal iCloud account, or in backup files you save yourself.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Data & Backup")
        .navigationBarTitleDisplayMode(.inline)
        .wasilHidesTabBar()
        .fileExporter(isPresented: $showingBackupExporter, document: backupDocument, contentType: .json, defaultFilename: backupFilename) { result in
            switch result {
            case .success:
                lastBackupTimestamp = Date().timeIntervalSince1970
                show(String(localized: "Backup saved successfully"))
            case .failure(let error):
                show(error.localizedDescription)
            }
        }
        .sheet(item: $shareBackupURL) { item in
            WASILActivityView(activityItems: [item.url])
        }
        .fileImporter(isPresented: $showingRestoreImporter, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                pendingBackup = try decoder.decode(WASILBackup.self, from: data)
                showingRestoreConfirmation = true
            } catch {
                show("\(String(localized: "Could not read backup")): \(error.localizedDescription)")
            }
        }
        .confirmationDialog("Replace all current WASIL data?", isPresented: $showingRestoreConfirmation, titleVisibility: .visible) {
            Button("Replace and Restore", role: .destructive) { restoreBackup() }
            Button("Cancel", role: .cancel) { pendingBackup = nil }
        } message: {
            Text("This deletes current records and restores the selected backup. Make a separate backup first.")
        }
        .alert("WASIL", isPresented: $showingStatus) { Button("OK", role: .cancel) {} } message: { Text(statusMessage) }
    }

    private func encodeBackupData() throws -> Data {
        let backup = try WASILBackup(context: context)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(backup)
    }

    private func createBackupForFiles() {
        do {
            backupDocument = WASILBackupDocument(data: try encodeBackupData())
            showingBackupExporter = true
        } catch {
            show("\(String(localized: "Backup failed")): \(error.localizedDescription)")
        }
    }

    private func createBackupForShare() {
        do {
            let data = try encodeBackupData()
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(backupFilename).json")
            try data.write(to: url, options: .atomic)
            lastBackupTimestamp = Date().timeIntervalSince1970
            shareBackupURL = IdentifiableURL(url: url)
        } catch {
            show("\(String(localized: "Backup failed")): \(error.localizedDescription)")
        }
    }

    private func restoreBackup() {
        guard let pendingBackup else { return }
        do {
            try pendingBackup.restore(into: context)
            self.pendingBackup = nil
            show(String(localized: "Backup restored successfully."))
        } catch {
            context.rollback()
            show("\(String(localized: "Restore failed")): \(error.localizedDescription)")
        }
    }

    private func show(_ message: String) { statusMessage = message; showingStatus = true }
}

// MARK: - Unified Chronological Organization Activity Timeline

struct OrganizationTimelineView: View {
    let organization: Organization

    @Query(sort: \Visit.startTime, order: .reverse) private var visits: [Visit]
    @Query(sort: \FollowUp.dueDate, order: .reverse) private var followUps: [FollowUp]
    @Query(sort: \SalesOpportunity.updatedAt, order: .reverse) private var opportunities: [SalesOpportunity]
    @Query(sort: \SalesQuotation.issueDate, order: .reverse) private var quotations: [SalesQuotation]
    @Query private var contacts: [Contact]

    private struct TimelineEntry: Identifiable {
        let id: String
        let date: Date
        let category: LocalizedStringKey
        let title: String
        let subtitle: String
        let detail: String?
        let icon: String
        let color: Color
    }

    private var entries: [TimelineEntry] {
        var list: [TimelineEntry] = []

        for item in visits where item.organizationID == organization.id {
            let contactName = item.contactID.flatMap { id in contacts.first { $0.id == id } }.map { "\($0.firstName) \($0.lastName)".trimmingCharacters(in: .whitespaces) }
            list.append(TimelineEntry(
                id: "v-\(item.id.uuidString)",
                date: item.startTime,
                category: "Visit",
                title: String(localized: String.LocalizationValue(item.visitType)),
                subtitle: contactName ?? organization.name,
                detail: item.outcome.isEmpty ? (item.nextStep.isEmpty ? nil : item.nextStep) : item.outcome,
                icon: WASILTheme.visitTypeIcon(item.visitType),
                color: WASILTheme.accent
            ))
        }

        for item in followUps where item.organizationID == organization.id {
            list.append(TimelineEntry(
                id: "f-\(item.id.uuidString)",
                date: item.dueDate,
                category: "Follow-up",
                title: item.title,
                subtitle: String(localized: String.LocalizationValue(item.status)),
                detail: item.notes.isEmpty ? nil : item.notes,
                icon: item.status == "Completed" ? "checkmark.circle.fill" : "bell.fill",
                color: item.status == "Completed" ? WASILTheme.success : WASILTheme.warning
            ))
        }

        for item in opportunities where item.organizationID == organization.id {
            list.append(TimelineEntry(
                id: "o-\(item.id.uuidString)",
                date: item.updatedAt,
                category: "Opportunity",
                title: item.title,
                subtitle: "\(String(localized: String.LocalizationValue(item.stage))) · \(item.estimatedValue.formatted(.currency(code: item.currencyCode).precision(.fractionLength(0))))",
                detail: item.notes.isEmpty ? nil : item.notes,
                icon: "chart.line.uptrend.xyaxis",
                color: WASILTheme.stageColor(item.stage)
            ))
        }

        for item in quotations where item.organizationID == organization.id {
            list.append(TimelineEntry(
                id: "q-\(item.id.uuidString)",
                date: item.issueDate,
                category: "Quotation",
                title: item.number,
                subtitle: "\(String(localized: String.LocalizationValue(item.status))) · \(item.total.formatted(.currency(code: item.currencyCode)))",
                detail: item.notes.isEmpty ? nil : item.notes,
                icon: "doc.text.fill",
                color: WASILTheme.quoteStatusColor(item.status)
            ))
        }

        return list.sorted { $0.date > $1.date }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if entries.isEmpty {
                    WASILEmptyState(
                        icon: "clock.arrow.circlepath",
                        title: "No Activity Yet",
                        subtitle: "Visits, follow-ups, opportunities, and quotations for this organization will appear here chronologically."
                    )
                    .padding(.top, 24)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(entries) { entry in
                            WASILCard(padding: 14) {
                                HStack(alignment: .top, spacing: 12) {
                                    WASILIconTile(systemImage: entry.icon, color: entry.color, size: 38)
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack {
                                            WASILPillBadge(text: entry.category, color: entry.color)
                                            Spacer()
                                            Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                                                .font(.caption2)
                                                .foregroundStyle(WASILTheme.inkTertiary)
                                        }
                                        Text(entry.title)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(WASILTheme.inkPrimary)
                                        Text(entry.subtitle)
                                            .font(.caption)
                                            .foregroundStyle(WASILTheme.inkSecondary)
                                        if let detail = entry.detail {
                                            Text(detail)
                                                .font(.caption)
                                                .foregroundStyle(WASILTheme.inkTertiary)
                                                .lineLimit(3)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
            .wasilReadableWidth()
        }
        .background(WASILTheme.canvas.ignoresSafeArea())
        .navigationTitle("Customer Timeline")
        .navigationBarTitleDisplayMode(.inline)
        .wasilHidesTabBar()
    }
}

struct WASILActivityView: UIViewControllerRepresentable {
    let activityItems: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct WASILCSVDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
