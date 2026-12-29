import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import PDFKit
import UIKit

// MARK: - Quotation line items

@Model
final class QuotationLineItem {
    var id: UUID = UUID()
    var quotationID: UUID = UUID()
    var title: String = ""
    var sku: String = ""
    var quantity: Double = 1
    var unitPrice: Double = 0
    var discountPercent: Double = 0
    var sortOrder: Int = 0

    init(quotationID: UUID, title: String, quantity: Double = 1, unitPrice: Double = 0) {
        self.quotationID = quotationID
        self.title = title
        self.quantity = quantity
        self.unitPrice = unitPrice
    }

    var lineTotal: Double { quantity * unitPrice * (1 - discountPercent / 100) }
}

// MARK: - Local file attachments. File bytes are stored in SwiftData and included in backups.

@Model
final class WASILAttachment {
    var id: UUID = UUID()
    var title: String = ""
    var fileName: String = ""
    var contentType: String = "application/octet-stream"
    var ownerType: String = "Organization"
    var ownerID: UUID = UUID()
    @Attribute(.externalStorage) var fileData: Data = Data()
    var createdAt: Date = Date()

    init(title: String, fileName: String, contentType: String, ownerType: String, ownerID: UUID, fileData: Data) {
        self.title = title
        self.fileName = fileName
        self.contentType = contentType
        self.ownerType = ownerType
        self.ownerID = ownerID
        self.fileData = fileData
    }
}

// MARK: - Attachments Views

struct WASILAttachmentsView: View {
    @State private var showingAdd = false
    var body: some View {
        NavigationStack {
            WASILAttachmentsContentView(showingAddSheet: $showingAdd)
                .navigationTitle("Attachments")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showingAdd = true } label: { Image(systemName: "plus") }
                    }
                }
                .sheet(isPresented: $showingAdd) { AddAttachmentSheet() }
        }
    }
}

struct WASILAttachmentsContentView: View {
    @Environment(\.modelContext) private var context
    @Binding var showingAddSheet: Bool

    @Query(sort: \WASILAttachment.createdAt, order: .reverse) private var attachments: [WASILAttachment]
    @Query(sort: \Organization.name) private var organizations: [Organization]
    @Query(sort: \Visit.startTime, order: .reverse) private var visits: [Visit]

    @State private var searchText = ""
    @State private var previewFile: PreviewFile?
    @State private var attachmentToDelete: WASILAttachment?

    private var filteredAttachments: [WASILAttachment] {
        guard !searchText.isEmpty else { return attachments }
        return attachments.filter {
            $0.title.localizedCaseInsensitiveContains(searchText) ||
            $0.fileName.localizedCaseInsensitiveContains(searchText) ||
            ownerName($0).localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                WASILSearchField(text: $searchText, prompt: "Search files")

                if filteredAttachments.isEmpty {
                    WASILEmptyState(
                        icon: "paperclip",
                        title: "No Files",
                        subtitle: "Attach PDFs, images, spreadsheets or other documents to an organization or visit.",
                        actionTitle: "Add attachment"
                    ) {
                        showingAddSheet = true
                    }
                    .padding(.top, 12)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredAttachments) { item in
                            let fileURL = attachmentURL(item)
                            WASILCard(padding: 14) {
                                HStack(spacing: 12) {
                                    WASILIconTile(
                                        systemImage: icon(for: item.contentType),
                                        color: iconColor(for: item.contentType),
                                        size: 42
                                    )

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.title.isEmpty ? item.fileName : item.title)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(WASILTheme.inkPrimary)
                                            .lineLimit(1)

                                        Text("\(String(localized: String.LocalizationValue(item.ownerType))) · \(ownerName(item))")
                                            .font(.caption)
                                            .foregroundStyle(WASILTheme.inkSecondary)
                                            .lineLimit(1)

                                        HStack(spacing: 6) {
                                            Text(WASILFormatters.fileSize(item.fileData.count))
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(WASILTheme.accent)
                                            Text("·").foregroundStyle(WASILTheme.inkTertiary)
                                            Text(item.createdAt.formatted(date: .abbreviated, time: .shortened))
                                                .font(.caption2)
                                                .foregroundStyle(WASILTheme.inkTertiary)
                                        }
                                    }

                                    Spacer()

                                    ShareLink(item: fileURL, preview: SharePreview(item.fileName)) {
                                        Image(systemName: "square.and.arrow.up")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(WASILTheme.accent)
                                            .frame(width: 34, height: 34)
                                            .background(WASILTheme.accent.opacity(0.14))
                                            .clipShape(Circle())
                                            .frame(minWidth: WASILIconSize.touchTarget, minHeight: WASILIconSize.touchTarget)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(WASILPressButtonStyle(pressedScale: 0.92))
                                    .accessibilityLabel("Open or Share")
                                }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { previewFile = PreviewFile(url: fileURL) }
                            .contextMenu {
                                Button(role: .destructive) {
                                    attachmentToDelete = item
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }

                    Text("Files are stored locally on this device and included in full JSON backups.")
                        .font(.caption2)
                        .foregroundStyle(WASILTheme.inkTertiary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 6)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 104)
            .wasilReadableWidth()
        }
        .background(WASILTheme.canvas)
        .sheet(item: $previewFile) { file in
            NavigationStack {
                VStack(spacing: 14) {
                    WASILIconTile(systemImage: "doc.text.magnifyingglass", color: WASILTheme.accent, size: 60)
                    Text(file.url.lastPathComponent)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .multilineTextAlignment(.center)
                    Text("Use Share to open this file in a compatible app.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    ShareLink(item: file.url) {
                        Label("Open or Share", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding()
                .navigationTitle("File")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { previewFile = nil }
                    }
                }
            }
            .presentationDetents([.medium])
        }
        .confirmationDialog(
            "Delete File?",
            isPresented: Binding(
                get: { attachmentToDelete != nil },
                set: { if !$0 { attachmentToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let item = attachmentToDelete {
                    context.delete(item)
                    try? context.save()
                    attachmentToDelete = nil
                }
            }
            Button("Cancel", role: .cancel) { attachmentToDelete = nil }
        } message: {
            Text("This attachment will be permanently deleted.")
        }
    }

    private func attachmentURL(_ item: WASILAttachment) -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("wasil-attachments", isDirectory: true)
            .appendingPathComponent(item.id.uuidString, isDirectory: true)
        let safeFileName = (item.fileName as NSString).lastPathComponent
        let url = dir.appendingPathComponent(safeFileName.isEmpty ? "attachment" : safeFileName)
        let existingSize = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int)
        if existingSize != item.fileData.count {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? item.fileData.write(to: url, options: .atomic)
        }
        return url
    }

    private func ownerName(_ item: WASILAttachment) -> String {
        if item.ownerType == "Visit", let visit = visits.first(where: { $0.id == item.ownerID }) {
            let org = organizations.first { $0.id == visit.organizationID }?.name ?? ""
            let dateStr = visit.startTime.formatted(date: .abbreviated, time: .omitted)
            return org.isEmpty ? dateStr : "\(org) · \(dateStr)"
        }
        return organizations.first(where: { $0.id == item.ownerID })?.name ?? String(localized: "Record unavailable")
    }

    private func icon(for mime: String) -> String {
        if mime == "application/pdf" { return "doc.richtext.fill" }
        if mime.hasPrefix("image/") { return "photo.fill" }
        if mime.contains("spreadsheet") || mime.contains("excel") || mime.contains("csv") { return "tablecells.fill" }
        return "doc.fill"
    }

    private func iconColor(for mime: String) -> Color {
        if mime == "application/pdf" { return WASILTheme.danger }
        if mime.hasPrefix("image/") { return WASILTheme.indigo }
        if mime.contains("spreadsheet") || mime.contains("excel") || mime.contains("csv") { return WASILTheme.success }
        return WASILTheme.info
    }
}

struct AddAttachmentSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \Organization.name) private var organizations: [Organization]
    @Query(sort: \Visit.startTime, order: .reverse) private var visits: [Visit]

    @State private var selectedOwnerType = "Organization"
    @State private var selectedOwnerID: UUID?
    @State private var title = ""
    @State private var showingImporter = false
    @State private var errorMessage = ""
    @State private var showingError = false

    private var ownerOptions: [(UUID, String)] {
        if selectedOwnerType == "Visit" {
            return visits.map { visit in
                let orgName = organizations.first { $0.id == visit.organizationID }?.name ?? ""
                let label = "\(visit.startTime.formatted(date: .abbreviated, time: .omitted)) · \(orgName.isEmpty ? visit.visitType : orgName)"
                return (visit.id, label)
            }
        }
        return organizations.map { ($0.id, $0.name) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Add attachment") {
                    Picker("Attach to", selection: $selectedOwnerType) {
                        Text("Organization").tag("Organization")
                        Text("Visit").tag("Visit")
                    }
                    .onChange(of: selectedOwnerType) { _, _ in selectedOwnerID = nil }

                    Picker("Record", selection: $selectedOwnerID) {
                        Text("Choose a record").tag(UUID?.none)
                        ForEach(ownerOptions, id: \.0) { Text($0.1).tag(Optional($0.0)) }
                    }

                    TextField("File description (optional)", text: $title)
                }

                Section {
                    Button {
                        showingImporter = true
                    } label: {
                        Label("Import file", systemImage: "plus.doc")
                    }
                    .disabled(selectedOwnerID == nil)
                } footer: {
                    Text("Maximum file size is 25 MB per attachment.")
                }
            }
            .navigationTitle("Add attachment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.item], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls): if let url = urls.first { importFile(url) }
                case .failure(let error): errorMessage = error.localizedDescription; showingError = true
                }
            }
            .alert("File error", isPresented: $showingError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage)
            }
        }
    }

    private func importFile(_ url: URL) {
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            guard data.count <= 25 * 1024 * 1024 else { throw AttachmentError.tooLarge }
            guard let ownerID = selectedOwnerID else { return }
            let type = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
            let record = WASILAttachment(
                title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                fileName: url.lastPathComponent,
                contentType: type,
                ownerType: selectedOwnerType,
                ownerID: ownerID,
                fileData: data
            )
            context.insert(record)
            try context.save()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            showingError = true
        }
    }

    enum AttachmentError: LocalizedError {
        case tooLarge
        var errorDescription: String? {
            String(localized: "The selected file exceeds the 25 MB attachment limit.")
        }
    }
}

private struct PreviewFile: Identifiable {
    var id: URL { url }
    let url: URL
}

// MARK: - Quotation PDF export

extension SalesQuotation {
    var lineItemsTotal: Double { 0 }
}

struct QuotationPDFBuilder {
    static func make(quotation: SalesQuotation, organization: Organization, items: [QuotationLineItem]) -> Data {
        if WASILQuoteTemplateStore.isActive,
           let filled = WASILQuoteTemplateFiller.makeFilledPDF(quotation: quotation, organization: organization, items: items) {
            return filled
        }
        let profile = WASILCompanyProfile.current
        let logo = WASILCompanyProfile.loadLogo()
        let copper = UIColor(red: 0.72, green: 0.39, blue: 0.20, alpha: 1)

        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842))
        return renderer.pdfData { context in
            let margin: CGFloat = 42
            let contentWidth: CGFloat = 595 - margin * 2
            var y: CGFloat = 48

            func drawFooter() {
                "\(profile.name) · WASIL Field CRM".draw(
                    at: CGPoint(x: margin, y: 805),
                    withAttributes: [.font: UIFont.italicSystemFont(ofSize: 8), .foregroundColor: UIColor.gray]
                )
            }

            func beginPage() {
                context.beginPage()
                y = 48
                drawFooter()
            }

            func draw(_ text: String, x: CGFloat = margin, width: CGFloat? = nil, size: CGFloat = 11, bold: Bool = false, color: UIColor = .darkGray) {
                let font = bold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size)
                let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                let maxWidth = width ?? (margin + contentWidth - x)
                let bounding = (text as NSString).boundingRect(
                    with: CGSize(width: maxWidth, height: CGFloat.greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: attrs,
                    context: nil
                )
                let height = max(size * 1.5, ceil(bounding.height) + 4)
                if y + height > 785 { beginPage() }
                let rect = CGRect(x: x, y: y, width: maxWidth, height: height)
                (text as NSString).draw(in: rect, withAttributes: attrs)
                y += height + 2
            }

            func drawTableHeader() {
                let headerAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.boldSystemFont(ofSize: 9),
                    .foregroundColor: UIColor.darkGray
                ]
                ("ITEM" as NSString).draw(in: CGRect(x: margin, y: y, width: 290, height: 16), withAttributes: headerAttrs)
                ("QTY" as NSString).draw(in: CGRect(x: 340, y: y, width: 45, height: 16), withAttributes: headerAttrs)
                ("UNIT PRICE" as NSString).draw(in: CGRect(x: 390, y: y, width: 85, height: 16), withAttributes: headerAttrs)
                ("TOTAL" as NSString).draw(in: CGRect(x: 480, y: y, width: 73, height: 16), withAttributes: headerAttrs)
                y += 18
                context.cgContext.setStrokeColor(copper.cgColor)
                context.cgContext.setLineWidth(1.0)
                context.cgContext.move(to: CGPoint(x: margin, y: y))
                context.cgContext.addLine(to: CGPoint(x: 553, y: y))
                context.cgContext.strokePath()
                y += 8
            }

            beginPage()
            // Top copper brand bar
            context.cgContext.setFillColor(copper.cgColor)
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 595, height: 6))

            if let logo {
                logo.draw(in: CGRect(x: 480, y: 40, width: 73, height: 73))
            }

            let headerWidth: CGFloat = logo == nil ? contentWidth : 420
            draw(profile.name, width: headerWidth, size: 22, bold: true, color: copper)
            if !profile.vatNumber.isEmpty {
                draw("VAT No: \(profile.vatNumber)", width: headerWidth, size: 9)
            }
            let companyContact = [profile.phone, profile.email].filter { !$0.isEmpty }.joined(separator: " · ")
            if !companyContact.isEmpty {
                draw(companyContact, width: headerWidth, size: 9)
            }
            if !profile.address.isEmpty {
                draw(profile.address, width: headerWidth, size: 9)
            }

            y = max(y + 8, logo == nil ? y + 8 : 122)
            draw("SALES QUOTATION", size: 13, bold: true, color: UIColor.black)
            y += 4
            draw("Quotation: \(quotation.number)", bold: true)
            draw("Date: \(quotation.issueDate.formatted(date: .long, time: .omitted))")
            if let date = quotation.validUntil { draw("Valid until: \(date.formatted(date: .long, time: .omitted))") }
            y += 8
            draw("CUSTOMER", size: 10, bold: true, color: copper)
            draw(organization.name, size: 13, bold: true, color: UIColor.black)
            if !organization.address.isEmpty { draw(organization.address) }
            if !organization.city.isEmpty { draw(organization.city) }
            y += 16

            if !items.isEmpty {
                drawTableHeader()
                let cellAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 9),
                    .foregroundColor: UIColor.darkGray
                ]
                for item in items {
                    var itemLabel = item.sku.isEmpty ? item.title : "\(item.title) [\(item.sku)]"
                    if item.discountPercent > 0 {
                        itemLabel += " (-\(item.discountPercent.formatted())%)"
                    }
                    let bounding = (itemLabel as NSString).boundingRect(
                        with: CGSize(width: CGFloat(290), height: CGFloat.greatestFiniteMagnitude),
                        options: [.usesLineFragmentOrigin, .usesFontLeading],
                        attributes: cellAttrs,
                        context: nil
                    )
                    let rowHeight = max(18, ceil(bounding.height) + 6)
                    if y + rowHeight > 740 {
                        beginPage()
                        drawTableHeader()
                    }
                    let rowY = y
                    (itemLabel as NSString).draw(in: CGRect(x: margin, y: rowY, width: 290, height: rowHeight), withAttributes: cellAttrs)
                    let qty = item.quantity.formatted(.number.precision(.fractionLength(0...2)))
                    let price = item.unitPrice.formatted(.number.precision(.fractionLength(2)))
                    let total = item.lineTotal.formatted(.number.precision(.fractionLength(2)))
                    (qty as NSString).draw(in: CGRect(x: 340, y: rowY, width: 45, height: 16), withAttributes: cellAttrs)
                    (price as NSString).draw(in: CGRect(x: 390, y: rowY, width: 85, height: 16), withAttributes: cellAttrs)
                    (total as NSString).draw(in: CGRect(x: 480, y: rowY, width: 73, height: 16), withAttributes: cellAttrs)
                    y += rowHeight
                }
            }

            y += 12
            let subtotal = items.isEmpty ? quotation.subtotal : items.reduce(0) { $0 + $1.lineTotal }
            let tax = subtotal * quotation.taxRate / 100
            draw("Subtotal: \(subtotal.formatted(.currency(code: quotation.currencyCode)))", x: 340, size: 10, bold: true)
            draw("VAT (\(quotation.taxRate.formatted())%): \(tax.formatted(.currency(code: quotation.currencyCode)))", x: 340, size: 10)
            draw("TOTAL: \((subtotal + tax).formatted(.currency(code: quotation.currencyCode)))", x: 340, size: 13, bold: true, color: copper)
            if !quotation.notes.isEmpty {
                y += 16
                draw("Notes", size: 10, bold: true)
                draw(quotation.notes, size: 9)
            }
        }
    }
}
