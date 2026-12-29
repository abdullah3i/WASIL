import SwiftUI
import SwiftData
import Contacts
import ContactsUI
import UserNotifications
import UniformTypeIdentifiers
import UIKit

// MARK: - WASIL Sales Opportunities Model

@Model
final class SalesOpportunity {
    var id: UUID = UUID()
    var title: String = ""
    var organizationID: UUID = UUID()
    var contactID: UUID?
    var productID: UUID?
    var estimatedValue: Double = 0
    var currencyCode: String = "SAR"
    var stage: String = "New"
    var probability: Int = 10
    var expectedCloseDate: Date?
    var notes: String = ""
    var lossReason: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    init(title: String, organizationID: UUID) {
        self.title = title
        self.organizationID = organizationID
    }

    static let stages = ["New", "Contacted", "Qualified", "Quotation", "Negotiation", "Won", "Lost"]
}

// MARK: - Sales Hub (Pipeline + Quotes + Catalog)

struct SalesHubView: View {
    enum Section: String, CaseIterable, Identifiable {
        case pipeline
        case quotes
        case catalog

        var id: String { rawValue }

        var titleKey: LocalizedStringKey {
            switch self {
            case .pipeline: return "Pipeline"
            case .quotes: return "Quotes"
            case .catalog: return "Products"
            }
        }

        var icon: String {
            switch self {
            case .pipeline: return "chart.line.uptrend.xyaxis"
            case .quotes: return "doc.text.fill"
            case .catalog: return "shippingbox.fill"
            }
        }
    }

    @Binding var selectedSection: Section
    @State private var showAddOpportunity = false
    @State private var showAddQuotation = false
    @State private var showAddProduct = false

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
                case .pipeline:
                    OpportunitiesContentView(showingAdd: $showAddOpportunity)
                case .quotes:
                    QuotationsContentView(showingAdd: $showAddQuotation)
                case .catalog:
                    ProductsContentView(showAddProduct: $showAddProduct)
                }
            }
            .background(WASILTheme.canvas.ignoresSafeArea())
            .navigationTitle("Sales")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        switch selectedSection {
                        case .pipeline: showAddOpportunity = true
                        case .quotes: showAddQuotation = true
                        case .catalog: showAddProduct = true
                        }
                    } label: {
                        Image(systemName: "plus")
                            .fontWeight(.semibold)
                    }
                }
            }
            .sheet(isPresented: $showAddOpportunity) { AddOpportunityView() }
            .sheet(isPresented: $showAddQuotation) { AddQuotationView() }
            .sheet(isPresented: $showAddProduct) { AddProductView() }
        }
    }
}

// MARK: - Opportunities

struct OpportunitiesView: View {
    @State private var showingAdd = false
    var body: some View {
        NavigationStack {
            OpportunitiesContentView(showingAdd: $showingAdd)
                .navigationTitle("Opportunities")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showingAdd = true } label: { Image(systemName: "plus") }
                    }
                }
                .sheet(isPresented: $showingAdd) { AddOpportunityView() }
        }
    }
}

struct OpportunitiesContentView: View {
    @Environment(\.modelContext) private var context
    @Binding var showingAdd: Bool

    @Query(sort: \SalesOpportunity.updatedAt, order: .reverse) private var opportunities: [SalesOpportunity]
    @Query private var organizations: [Organization]

    @State private var selectedStage = "All"
    @State private var opportunityToDelete: SalesOpportunity?

    private var openOpportunities: [SalesOpportunity] {
        opportunities.filter { !["Won", "Lost"].contains($0.stage) }
    }

    private var openValue: Double {
        openOpportunities.reduce(0) { $0 + $1.estimatedValue }
    }

    private var weightedValue: Double {
        openOpportunities.reduce(0) { $0 + ($1.estimatedValue * Double($1.probability) / 100.0) }
    }

    private var wonCount: Int {
        opportunities.filter { $0.stage == "Won" }.count
    }

    private var filtered: [SalesOpportunity] {
        selectedStage == "All" ? opportunities : opportunities.filter { $0.stage == selectedStage }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                // Pipeline Summary Hero Card
                WASILCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Potential value")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(WASILTheme.inkSecondary)
                                Text(openValue, format: .currency(code: "SAR").precision(.fractionLength(0)))
                                    .font(.system(.title2, design: .rounded, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(WASILTheme.inkPrimary)
                            }
                            Spacer()
                            WASILPillBadge(
                                text: LocalizedStringKey("\(openOpportunities.count) open"),
                                icon: "flame.fill",
                                color: WASILTheme.accent
                            )
                        }

                        HStack(spacing: 0) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Weighted Forecast")
                                    .font(.caption2)
                                    .foregroundStyle(WASILTheme.inkSecondary)
                                Text(WASILFormatters.compactSAR(weightedValue))
                                    .font(.subheadline.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(WASILTheme.info)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Divider().frame(height: 28)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Won")
                                    .font(.caption2)
                                    .foregroundStyle(WASILTheme.inkSecondary)
                                Text("\(wonCount)")
                                    .font(.subheadline.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(WASILTheme.success)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 14)
                        }
                        .padding(12)
                        .background(WASILTheme.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }

                // Stage Filter Chips
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        WASILFilterChip(
                            title: "All",
                            count: opportunities.count,
                            isSelected: selectedStage == "All"
                        ) {
                            withAnimation(.snappy) { selectedStage = "All" }
                        }

                        ForEach(SalesOpportunity.stages, id: \.self) { stage in
                            let count = opportunities.filter { $0.stage == stage }.count
                            WASILFilterChip(
                                title: LocalizedStringKey(stage),
                                count: count > 0 ? count : nil,
                                isSelected: selectedStage == stage
                            ) {
                                withAnimation(.snappy) { selectedStage = stage }
                            }
                        }
                    }
                }

                if filtered.isEmpty {
                    WASILEmptyState(
                        icon: "chart.line.uptrend.xyaxis",
                        title: "No Opportunities",
                        subtitle: "Track potential sales deals, stage progress, and expected revenue.",
                        actionTitle: "New Opportunity"
                    ) {
                        showingAdd = true
                    }
                    .padding(.top, 8)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filtered) { item in
                            NavigationLink {
                                OpportunityDetailView(opportunity: item)
                            } label: {
                                OpportunityCardRow(
                                    opportunity: item,
                                    organizationName: organizations.first { $0.id == item.organizationID }?.name ?? String(localized: "Unknown organization")
                                )
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) {
                                    opportunityToDelete = item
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
            "Delete Opportunity?",
            isPresented: Binding(
                get: { opportunityToDelete != nil },
                set: { if !$0 { opportunityToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let item = opportunityToDelete {
                    context.delete(item)
                    try? context.save()
                    opportunityToDelete = nil
                }
            }
            Button("Cancel", role: .cancel) { opportunityToDelete = nil }
        } message: {
            Text("This opportunity will be permanently deleted.")
        }
    }
}

struct OpportunityCardRow: View {
    let opportunity: SalesOpportunity
    let organizationName: String

    var body: some View {
        let color = WASILTheme.stageColor(opportunity.stage)
        WASILCard(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(opportunity.title)
                            .font(.system(.headline, design: .rounded, weight: .semibold))
                            .foregroundStyle(WASILTheme.inkPrimary)
                            .lineLimit(1)
                        Text(organizationName)
                            .font(.caption)
                            .foregroundStyle(WASILTheme.inkSecondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    WASILPillBadge(text: LocalizedStringKey(opportunity.stage), color: color)
                }

                // Probability progress bar
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(WASILTheme.surfaceElevated)
                            .frame(height: 5)
                        Capsule()
                            .fill(color)
                            .frame(width: proxy.size.width * CGFloat(min(100, max(0, opportunity.probability))) / 100.0, height: 5)
                    }
                }
                .frame(height: 5)

                HStack {
                    Text(opportunity.estimatedValue, format: .currency(code: opportunity.currencyCode).precision(.fractionLength(0)))
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(WASILTheme.inkPrimary)

                    Spacer()

                    HStack(spacing: 8) {
                        Text("\(opportunity.probability)%")
                            .font(.caption2.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(color)

                        if let closeDate = opportunity.expectedCloseDate {
                            Text("·").foregroundStyle(WASILTheme.inkTertiary)
                            Text(closeDate.formatted(date: .abbreviated, time: .omitted))
                                .font(.caption2)
                                .foregroundStyle(WASILTheme.inkSecondary)
                        }
                    }
                }
            }
        }
    }
}

struct AddOpportunityView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Organization.name) private var organizations: [Organization]
    @Query(sort: \Product.name) private var products: [Product]

    @State private var title = ""
    @State private var organizationID: UUID?
    @State private var productID: UUID?
    @State private var value = ""
    @State private var stage = "New"
    @State private var probability = 10
    @State private var closeDate = Date()
    @State private var notes = ""

    init(preselectedOrganizationID: UUID? = nil, preselectedProductID: UUID? = nil) {
        _organizationID = State(initialValue: preselectedOrganizationID)
        _productID = State(initialValue: preselectedProductID)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Opportunity") {
                    TextField("Opportunity name", text: $title)
                    Picker("Organization", selection: $organizationID) {
                        Text("Select organization").tag(UUID?.none)
                        ForEach(organizations) { org in Text(org.name).tag(Optional(org.id)) }
                    }
                    if !products.isEmpty {
                        Picker("Product", selection: $productID) {
                            Text("No product").tag(UUID?.none)
                            ForEach(products) { product in Text(product.name).tag(Optional(product.id)) }
                        }
                    }
                    TextField("Estimated value (SAR)", text: $value).keyboardType(.decimalPad)
                    if !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && WASILNumberParser.parse(value) == nil {
                        Text("Enter a valid number.")
                            .font(.caption)
                            .foregroundStyle(WASILTheme.danger)
                    }
                    Picker("Stage", selection: $stage) {
                        ForEach(SalesOpportunity.stages, id: \.self) { Text(LocalizedStringKey($0)).tag($0) }
                    }
                    Stepper("\(String(localized: "Probability")): \(probability)%", value: $probability, in: 0...100, step: 5)
                    DatePicker("Expected close", selection: $closeDate, displayedComponents: .date)
                }
                Section("Notes") { TextEditor(text: $notes).frame(minHeight: 90) }
            }
            .navigationTitle("New Opportunity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || organizationID == nil)
                }
            }
        }
    }

    private func save() {
        guard let organizationID else { return }
        let item = SalesOpportunity(title: title.trimmingCharacters(in: .whitespacesAndNewlines), organizationID: organizationID)
        item.productID = productID
        item.estimatedValue = max(0, WASILNumberParser.parse(value) ?? 0)
        item.stage = stage
        item.probability = probability
        item.expectedCloseDate = closeDate
        item.notes = notes
        context.insert(item)
        try? context.save()
        dismiss()
    }
}

struct OpportunityDetailView: View {
    @Bindable var opportunity: SalesOpportunity
    @Environment(\.modelContext) private var context
    @Query private var organizations: [Organization]
    @Query(sort: \Product.name) private var products: [Product]

    var body: some View {
        Form {
            Section("Opportunity") {
                TextField("Name", text: $opportunity.title)
                LabeledContent("Organization", value: organizations.first { $0.id == opportunity.organizationID }?.name ?? String(localized: "Unknown"))
                if !products.isEmpty {
                    Picker("Product", selection: $opportunity.productID) {
                        Text("No product").tag(UUID?.none)
                        ForEach(products) { product in Text(product.name).tag(Optional(product.id)) }
                    }
                }
                TextField("Value (SAR)", value: $opportunity.estimatedValue, format: .number).keyboardType(.decimalPad)
                Picker("Stage", selection: $opportunity.stage) {
                    ForEach(SalesOpportunity.stages, id: \.self) { Text(LocalizedStringKey($0)).tag($0) }
                }
                Stepper("\(String(localized: "Probability")): \(opportunity.probability)%", value: $opportunity.probability, in: 0...100, step: 5)
                DatePicker(
                    "Expected close",
                    selection: Binding(get: { opportunity.expectedCloseDate ?? .now }, set: { opportunity.expectedCloseDate = $0 }),
                    displayedComponents: .date
                )
            }
            if opportunity.stage == "Lost" {
                Section("Loss Reason") {
                    TextField("Why was this opportunity lost?", text: $opportunity.lossReason, axis: .vertical)
                        .lineLimit(2...4)
                }
            }
            Section("Notes") { TextEditor(text: $opportunity.notes).frame(minHeight: 120) }
        }
        .navigationTitle("Opportunity")
        .navigationBarTitleDisplayMode(.inline)
        .wasilHidesTabBar()
        .onDisappear { opportunity.updatedAt = .now; try? context.save() }
    }
}

// MARK: - Google Maps Multi-Stop Route Planner

struct GoogleMapsView: View {
    var body: some View {
        NavigationStack {
            RoutesContentView()
                .navigationTitle("Google Maps")
        }
    }
}

struct RoutesContentView: View {
    @Query(sort: \Organization.name) private var organizations: [Organization]
    @State private var orderedStopIDs: [UUID] = []
    @State private var search = ""

    private var results: [Organization] {
        organizations.filter {
            search.isEmpty ||
            $0.name.localizedCaseInsensitiveContains(search) ||
            $0.address.localizedCaseInsensitiveContains(search) ||
            $0.city.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                WASILCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            WASILIconTile(systemImage: "point.topleft.down.to.point.bottomright.curvepath", color: WASILTheme.success, size: 42)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Route Planner")
                                    .font(.system(.headline, design: .rounded, weight: .bold))
                                    .foregroundStyle(WASILTheme.inkPrimary)
                                Text("Select organizations in order to navigate via Google Maps.")
                                    .font(.caption)
                                    .foregroundStyle(WASILTheme.inkSecondary)
                            }
                        }

                        HStack(spacing: 10) {
                            Button {
                                openRoute()
                            } label: {
                                Label {
                                    Text(orderedStopIDs.isEmpty
                                         ? "Open in Google Maps"
                                         : "\(String(localized: "Open Route")) (\(orderedStopIDs.count))")
                                } icon: {
                                    Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                                }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: WASILIconSize.touchTarget)
                                .background(orderedStopIDs.isEmpty ? WASILTheme.inkTertiary.opacity(0.4) : WASILTheme.accent)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(WASILPressButtonStyle())
                            .disabled(orderedStopIDs.isEmpty)

                            if !orderedStopIDs.isEmpty {
                                Button {
                                    withAnimation(.snappy) { orderedStopIDs.removeAll() }
                                } label: {
                                    Text("Clear")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(WASILTheme.inkSecondary)
                                        .padding(.horizontal, 14)
                                        .frame(minHeight: WASILIconSize.touchTarget)
                                        .background(WASILTheme.surfaceElevated)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(WASILPressButtonStyle())
                            }
                        }
                    }
                }

                WASILSearchField(text: $search, prompt: "Search organizations")

                if results.isEmpty {
                    WASILEmptyState(
                        icon: "map.fill",
                        title: "No Organizations Yet",
                        subtitle: "Add organizations with an address, city, or GPS coordinates to plan routes."
                    )
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(results) { org in
                            let stopIndex = orderedStopIDs.firstIndex(of: org.id)
                            let hasLocation = (org.latitude != nil && org.longitude != nil) || !org.address.isEmpty || !org.city.isEmpty

                            Button {
                                withAnimation(.snappy) {
                                    if let idx = stopIndex {
                                        orderedStopIDs.remove(at: idx)
                                    } else {
                                        orderedStopIDs.append(org.id)
                                    }
                                }
                            } label: {
                                WASILCard(padding: 14) {
                                    HStack(spacing: 12) {
                                        if let idx = stopIndex {
                                            Text("\(idx + 1)")
                                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                                .foregroundStyle(.white)
                                                .frame(width: 30, height: 30)
                                                .background(WASILTheme.accent)
                                                .clipShape(Circle())
                                        } else {
                                            Image(systemName: "circle")
                                                .font(.title3)
                                                .foregroundStyle(hasLocation ? WASILTheme.inkTertiary : WASILTheme.inkTertiary.opacity(0.35))
                                                .frame(width: 30, height: 30)
                                        }

                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(org.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(hasLocation ? WASILTheme.inkPrimary : WASILTheme.inkTertiary)
                                                .lineLimit(1)
                                            if hasLocation {
                                                Text(locationSubtitle(for: org))
                                                    .font(.caption)
                                                    .foregroundStyle(WASILTheme.inkSecondary)
                                                    .lineLimit(1)
                                            } else {
                                                Text("No address or coordinates saved")
                                                    .font(.caption)
                                                    .foregroundStyle(WASILTheme.inkTertiary)
                                            }
                                        }
                                        Spacer()
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .disabled(!hasLocation)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 104)
            .wasilReadableWidth()
        }
        .background(WASILTheme.canvas)
    }

    private func locationSubtitle(for org: Organization) -> String {
        let text = [org.address, org.city].filter { !$0.isEmpty }.joined(separator: ", ")
        if !text.isEmpty { return text }
        if let lat = org.latitude, let lng = org.longitude {
            return String(format: "%.4f, %.4f", lat, lng)
        }
        return ""
    }

    private func queryValue(for org: Organization) -> String {
        if let lat = org.latitude, let lng = org.longitude {
            return "\(lat),\(lng)"
        }
        return [org.name, org.address, org.city].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private func openRoute() {
        let orderedOrgs = orderedStopIDs.compactMap { id in organizations.first { $0.id == id } }
        let stops = orderedOrgs.map(queryValue(for:)).filter { !$0.isEmpty }
        guard let last = stops.last else { return }

        var components = URLComponents(string: "https://www.google.com/maps/dir/")!
        var items: [URLQueryItem] = [
            URLQueryItem(name: "api", value: "1"),
            URLQueryItem(name: "destination", value: last),
            URLQueryItem(name: "travelmode", value: "driving")
        ]
        if stops.count >= 2, let first = stops.first {
            items.insert(URLQueryItem(name: "origin", value: first), at: 1)
        }
        if stops.count > 2 {
            items.append(URLQueryItem(name: "waypoints", value: stops.dropFirst().dropLast().joined(separator: "|")))
        }
        components.queryItems = items
        if let url = components.url { UIApplication.shared.open(url) }
    }
}

// MARK: - iPhone Contacts import

struct DeviceContactPicker: UIViewControllerRepresentable {
    var onSelect: (CNContact) -> Void
    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        picker.displayedPropertyKeys = [CNContactPhoneNumbersKey, CNContactEmailAddressesKey]
        return picker
    }
    func updateUIViewController(_ uiViewController: CNContactPickerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onSelect: onSelect) }
    final class Coordinator: NSObject, CNContactPickerDelegate {
        let onSelect: (CNContact) -> Void
        init(onSelect: @escaping (CNContact) -> Void) { self.onSelect = onSelect }
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) { onSelect(contact) }
    }
}

// MARK: - Locale-safe numeric parsing (supports Arabic-Indic digits & decimal separators)

enum WASILNumberParser {
    static func parse(_ raw: String) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let arabicDigits: [Character: Character] = [
            "٠": "0", "١": "1", "٢": "2", "٣": "3", "٤": "4",
            "٥": "5", "٦": "6", "٧": "7", "٨": "8", "٩": "9",
            "۰": "0", "۱": "1", "۲": "2", "۳": "3", "۴": "4",
            "۵": "5", "۶": "6", "۷": "7", "۸": "8", "۹": "9",
            "٫": ".", ",": "."
        ]
        let normalized = String(trimmed.map { arabicDigits[$0] ?? $0 })
            .replacingOccurrences(of: "٬", with: "")
            .replacingOccurrences(of: " ", with: "")
        return Double(normalized)
    }
}

// MARK: - Local notification helper

enum WASILNotifications {
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }
    static func cancelFollowUp(id: UUID) { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id.uuidString]) }
    static func scheduleFollowUp(id: UUID, title: String, date: Date) async {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "WASIL Follow-up")
        content.body = title
        content.sound = .default
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: id.uuidString, content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(request)
    }
}
