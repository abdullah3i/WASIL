import SwiftUI
import SwiftData

struct VisitsView: View {
    enum DateFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case today = "Today"
        case week = "Week"
        case month = "Month"

        var id: String { rawValue }
        var titleKey: LocalizedStringKey { LocalizedStringKey(rawValue) }
    }

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Visit.startTime, order: .reverse) private var visits: [Visit]
    @Query private var organizations: [Organization]
    @Query private var contacts: [Contact]
    @Query private var allFollowUps: [FollowUp]
    @Query private var allVisitProducts: [VisitProduct]
    @Query private var allAttachments: [WASILAttachment]

    @State private var searchText = ""
    @State private var dateFilter: DateFilter = .all
    @State private var showAddVisit = false
    @State private var visitToDelete: Visit?

    private var filteredVisits: [Visit] {
        let calendar = Calendar.current
        let now = Date()

        return visits.filter { visit in
            let matchesDate: Bool = {
                switch dateFilter {
                case .all: return true
                case .today: return calendar.isDateInToday(visit.startTime)
                case .week:
                    let weekAgo = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) ?? now
                    return visit.startTime >= weekAgo
                case .month:
                    return calendar.isDate(visit.startTime, equalTo: now, toGranularity: .month)
                }
            }()

            guard matchesDate else { return false }
            guard !searchText.isEmpty else { return true }

            let organizationName = organizations.first { $0.id == visit.organizationID }?.name ?? ""
            let contactName = contacts.first { $0.id == visit.contactID }.map { "\($0.firstName) \($0.lastName)" } ?? ""

            return organizationName.localizedCaseInsensitiveContains(searchText)
                || contactName.localizedCaseInsensitiveContains(searchText)
                || visit.visitType.localizedCaseInsensitiveContains(searchText)
                || visit.outcome.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    WASILSearchField(text: $searchText, prompt: "Search visits")

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(DateFilter.allCases) { filter in
                                WASILFilterChip(
                                    title: filter.titleKey,
                                    count: filter == dateFilter ? filteredVisits.count : nil,
                                    isSelected: dateFilter == filter
                                ) {
                                    withAnimation(.snappy) { dateFilter = filter }
                                }
                            }
                        }
                    }

                    if filteredVisits.isEmpty {
                        WASILEmptyState(
                            icon: "calendar.badge.clock",
                            title: searchText.isEmpty && dateFilter == .all ? "No Visits Yet" : "No Results",
                            subtitle: searchText.isEmpty && dateFilter == .all
                                ? "Your recorded visits will appear here."
                                : "Try another search or filter.",
                            actionTitle: searchText.isEmpty && dateFilter == .all ? "Record a Visit" : nil
                        ) {
                            showAddVisit = true
                        }
                        .padding(.top, 12)
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(filteredVisits) { visit in
                                NavigationLink {
                                    VisitDetailView(visit: visit)
                                } label: {
                                    VisitRow(
                                        visit: visit,
                                        organizationName: organizations.first { $0.id == visit.organizationID }?.name ?? String(localized: "Unknown Organization"),
                                        contactName: contacts.first { $0.id == visit.contactID }.map { "\($0.firstName) \($0.lastName)".trimmingCharacters(in: .whitespaces) } ?? String(localized: "No contact")
                                    )
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(role: .destructive) {
                                        visitToDelete = visit
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 104)
                .wasilReadableWidth()
            }
            .background(WASILTheme.canvas.ignoresSafeArea())
            .navigationTitle("Visits")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAddVisit = true
                    } label: {
                        Image(systemName: "plus")
                            .fontWeight(.semibold)
                    }
                }
            }
            .sheet(isPresented: $showAddVisit) {
                AddVisitView()
            }
            .confirmationDialog(
                "Delete Visit?",
                isPresented: Binding(
                    get: { visitToDelete != nil },
                    set: { if !$0 { visitToDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Delete Visit and Follow-up", role: .destructive) {
                    if let visit = visitToDelete {
                        deleteVisit(visit)
                        visitToDelete = nil
                    }
                }
                Button("Cancel", role: .cancel) { visitToDelete = nil }
            } message: {
                Text("This will permanently delete this visit and its linked follow-ups.")
            }
        }
    }

    private func deleteVisit(_ visit: Visit) {
        for followUp in allFollowUps where followUp.visitID == visit.id {
            WASILNotifications.cancelFollowUp(id: followUp.id)
            modelContext.delete(followUp)
        }
        for item in allVisitProducts where item.visitID == visit.id {
            modelContext.delete(item)
        }
        for attachment in allAttachments where attachment.ownerType == "Visit" && attachment.ownerID == visit.id {
            modelContext.delete(attachment)
        }
        modelContext.delete(visit)
        try? modelContext.save()
    }
}

struct VisitRow: View {
    let visit: Visit
    let organizationName: String
    let contactName: String

    var body: some View {
        WASILCard(padding: 14) {
            HStack(alignment: .top, spacing: 12) {
                WASILIconTile(
                    systemImage: WASILTheme.visitTypeIcon(visit.visitType),
                    color: WASILTheme.accent,
                    size: 42
                )

                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(organizationName)
                            .font(.system(.headline, design: .rounded, weight: .semibold))
                            .foregroundStyle(WASILTheme.inkPrimary)
                            .lineLimit(1)

                        Spacer(minLength: 8)

                        Text(visit.startTime.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(WASILTheme.inkTertiary)
                    }

                    HStack(spacing: 8) {
                        WASILPillBadge(
                            text: LocalizedStringKey(visit.visitType),
                            color: WASILTheme.accent
                        )

                        if let endTime = visit.endTime {
                            Text("\(visit.startTime.formatted(date: .omitted, time: .shortened)) – \(endTime.formatted(date: .omitted, time: .shortened))")
                                .font(.caption2)
                                .foregroundStyle(WASILTheme.inkSecondary)
                                .lineLimit(1)
                        }
                    }

                    HStack(spacing: 10) {
                        Label(contactName, systemImage: "person")
                            .font(.caption)
                            .foregroundStyle(WASILTheme.inkSecondary)
                            .lineLimit(1)

                        if visit.followUpDate != nil {
                            Spacer()
                            Label("Follow-up", systemImage: "bell.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(WASILTheme.warning)
                        }
                    }

                    if !visit.outcome.isEmpty {
                        Text(visit.outcome)
                            .font(.caption)
                            .foregroundStyle(WASILTheme.inkSecondary)
                            .lineLimit(2)
                            .padding(.top, 2)
                    }
                }
            }
        }
    }
}

struct VisitDetailView: View {
    let visit: Visit

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query private var allFollowUps: [FollowUp]
    @Query private var allVisitProducts: [VisitProduct]
    @Query private var allProducts: [Product]
    @Query private var allAttachments: [WASILAttachment]
    @Query private var organizations: [Organization]
    @Query private var contacts: [Contact]

    @State private var showVisitProducts = false
    @State private var showDeleteConfirmation = false
    @State private var showEditVisit = false
    @State private var showCreateQuotation = false
    @State private var showCreateOpportunity = false

    private var organizationName: String {
        organizations.first { $0.id == visit.organizationID }?.name ?? String(localized: "Unknown Organization")
    }

    private var contactName: String {
        contacts.first { $0.id == visit.contactID }.map { "\($0.firstName) \($0.lastName)".trimmingCharacters(in: .whitespaces) } ?? String(localized: "No contact selected")
    }

    private var linkedFollowUps: [FollowUp] {
        allFollowUps.filter { $0.visitID == visit.id }
    }

    private var linkedProducts: [VisitProduct] {
        allVisitProducts.filter { $0.visitID == visit.id }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Hero Summary Card
                WASILCard(padding: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            WASILIconTile(
                                systemImage: WASILTheme.visitTypeIcon(visit.visitType),
                                color: WASILTheme.accent,
                                size: 48
                            )
                            VStack(alignment: .leading, spacing: 4) {
                                Text(organizationName)
                                    .font(.system(.title3, design: .rounded, weight: .bold))
                                    .foregroundStyle(WASILTheme.inkPrimary)
                                WASILPillBadge(
                                    text: LocalizedStringKey(visit.visitType),
                                    color: WASILTheme.accent
                                )
                            }
                            Spacer()
                        }

                        Divider()

                        WASILDetailRow(icon: "person.fill", label: "Contact", value: contactName)
                        WASILDetailRow(icon: "calendar", label: "Date", value: visit.startTime.formatted(date: .long, time: .omitted))
                        if let endTime = visit.endTime {
                            WASILDetailRow(
                                icon: "clock",
                                label: "Time",
                                value: "\(visit.startTime.formatted(date: .omitted, time: .shortened)) – \(endTime.formatted(date: .omitted, time: .shortened))"
                            )
                        } else {
                            WASILDetailRow(
                                icon: "clock",
                                label: "Start Time",
                                value: visit.startTime.formatted(date: .omitted, time: .shortened)
                            )
                        }
                    }
                }

                // Quick Follow-on Sales Actions
                HStack(spacing: 10) {
                    Button {
                        showCreateQuotation = true
                    } label: {
                        Label("Create Quote", systemImage: "doc.text.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: WASILIconSize.touchTarget)
                            .background(WASILTheme.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(WASILPressButtonStyle())

                    Button {
                        showCreateOpportunity = true
                    } label: {
                        Label("Create Deal", systemImage: "chart.line.uptrend.xyaxis")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(WASILTheme.accent)
                            .frame(maxWidth: .infinity, minHeight: WASILIconSize.touchTarget)
                            .background(WASILTheme.accent.opacity(0.14))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(WASILPressButtonStyle())
                }

                // Products Discussed
                WASILCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Products Discussed")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(WASILTheme.inkPrimary)
                            Spacer()
                            Button {
                                showVisitProducts = true
                            } label: {
                                Label("Manage", systemImage: "slider.horizontal.3")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(WASILTheme.accent)
                            }
                            .buttonStyle(.plain)
                        }

                        if linkedProducts.isEmpty {
                            Text("No products recorded for this visit.")
                                .font(.subheadline)
                                .foregroundStyle(WASILTheme.inkSecondary)
                        } else {
                            VStack(spacing: 10) {
                                ForEach(linkedProducts) { item in
                                    let product = allProducts.first { $0.id == item.productID }
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack {
                                            Text(product?.name ?? String(localized: "Deleted product"))
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(WASILTheme.inkPrimary)
                                            Spacer()
                                            WASILPillBadge(
                                                text: LocalizedStringKey(item.interestLevel),
                                                color: WASILTheme.interestColor(item.interestLevel)
                                            )
                                        }
                                        Text("\(String(localized: "Qty")): \(item.quantity.formatted(.number.precision(.fractionLength(0...2))))")
                                            .font(.caption)
                                            .foregroundStyle(WASILTheme.inkSecondary)
                                        if !item.notes.isEmpty {
                                            Text(item.notes)
                                                .font(.caption)
                                                .foregroundStyle(WASILTheme.inkSecondary)
                                        }
                                    }
                                    .padding(12)
                                    .background(WASILTheme.surfaceElevated)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                            }
                        }
                    }
                }

                // Notes / Outcome / Next Step
                if !visit.notes.isEmpty {
                    textBlockCard(title: "Visit Notes", icon: "note.text", text: visit.notes)
                }
                if !visit.outcome.isEmpty {
                    textBlockCard(title: "Visit Outcome", icon: "flag.checkered", text: visit.outcome)
                }
                if !visit.nextStep.isEmpty {
                    textBlockCard(title: "Next Step", icon: "arrow.right.circle", text: visit.nextStep)
                }

                // Follow-ups
                if !linkedFollowUps.isEmpty {
                    WASILCard(padding: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Follow-up")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(WASILTheme.inkPrimary)
                            ForEach(linkedFollowUps) { followUp in
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: followUp.status == "Completed" ? "checkmark.circle.fill" : "clock.fill")
                                        .foregroundStyle(followUp.status == "Completed" ? WASILTheme.success : WASILTheme.warning)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(followUp.title)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(WASILTheme.inkPrimary)
                                        Text(followUp.dueDate.formatted(date: .long, time: .omitted))
                                            .font(.caption)
                                            .foregroundStyle(WASILTheme.inkSecondary)
                                        if !followUp.notes.isEmpty {
                                            Text(followUp.notes)
                                                .font(.caption)
                                                .foregroundStyle(WASILTheme.inkSecondary)
                                        }
                                    }
                                    Spacer()
                                    WASILPillBadge(
                                        text: LocalizedStringKey(followUp.status),
                                        color: followUp.status == "Completed" ? WASILTheme.success : WASILTheme.warning
                                    )
                                }
                                .padding(12)
                                .background(WASILTheme.surfaceElevated)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                    }
                } else if let followUpDate = visit.followUpDate {
                    WASILCard(padding: 16) {
                        WASILDetailRow(
                            icon: "calendar.badge.exclamationmark",
                            label: "Scheduled Date",
                            value: followUpDate.formatted(date: .long, time: .omitted)
                        )
                    }
                }
            }
            .padding(16)
            .wasilReadableWidth()
        }
        .background(WASILTheme.canvas.ignoresSafeArea())
        .navigationTitle("Visit Details")
        .navigationBarTitleDisplayMode(.inline)
        .wasilHidesTabBar()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showEditVisit = true } label: { Image(systemName: "pencil") }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) { showDeleteConfirmation = true } label: { Image(systemName: "trash") }
            }
        }
        .confirmationDialog(
            "Delete Visit?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete Visit and Follow-up", role: .destructive) { deleteVisit() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This will permanently delete this visit and its linked follow-ups.")
        }
        .sheet(isPresented: $showEditVisit) {
            NavigationStack { EditVisitView(visit: visit) }
        }
        .sheet(isPresented: $showVisitProducts) {
            NavigationStack { VisitProductsManagerView(visit: visit) }
        }
        .sheet(isPresented: $showCreateQuotation) {
            let prefilledItems: [QuotationPrefillItem] = linkedProducts.compactMap { vp in
                guard let product = allProducts.first(where: { $0.id == vp.productID }) else { return nil }
                return QuotationPrefillItem(title: product.name, sku: product.sku, quantity: vp.quantity)
            }
            AddQuotationView(
                preselectedOrganizationID: visit.organizationID,
                preselectedItems: prefilledItems
            )
        }
        .sheet(isPresented: $showCreateOpportunity) {
            AddOpportunityView(
                preselectedOrganizationID: visit.organizationID,
                preselectedProductID: linkedProducts.first?.productID
            )
        }
    }

    private func textBlockCard(title: LocalizedStringKey, icon: String, text: String) -> some View {
        WASILCard(padding: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Label(title, systemImage: icon)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(WASILTheme.inkPrimary)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(WASILTheme.inkSecondary)
            }
        }
    }

    private func deleteVisit() {
        for followUp in allFollowUps where followUp.visitID == visit.id {
            WASILNotifications.cancelFollowUp(id: followUp.id)
            modelContext.delete(followUp)
        }
        for item in allVisitProducts where item.visitID == visit.id {
            modelContext.delete(item)
        }
        for attachment in allAttachments where attachment.ownerType == "Visit" && attachment.ownerID == visit.id {
            modelContext.delete(attachment)
        }
        modelContext.delete(visit)

        do {
            try modelContext.save()
            dismiss()
        } catch {
            print("Delete visit error: \(error)")
        }
    }
}

// MARK: - Visit Products Manager

struct VisitProductsManagerView: View {
    let visit: Visit
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Product.name) private var products: [Product]
    @Query private var visitProducts: [VisitProduct]
    @State private var selectedProductID = ""

    private var linkedItems: [VisitProduct] {
        visitProducts.filter { $0.visitID == visit.id }
    }
    private var availableProducts: [Product] {
        products.filter { product in product.isActive && !linkedItems.contains(where: { $0.productID == product.id }) }
    }

    var body: some View {
        Form {
            Section("Add Product") {
                if availableProducts.isEmpty {
                    Text("No available products to add.").foregroundStyle(.secondary)
                } else {
                    Picker("Product", selection: $selectedProductID) {
                        Text("Select a product").tag("")
                        ForEach(availableProducts) { product in
                            Text(product.name).tag(product.id.uuidString)
                        }
                    }
                    Button("Add to Visit") { addProduct() }
                        .disabled(selectedProductID.isEmpty)
                }
            }
            Section("Products in This Visit") {
                if linkedItems.isEmpty {
                    Text("No products added yet.").foregroundStyle(.secondary)
                } else {
                    ForEach(linkedItems) { item in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(products.first { $0.id == item.productID }?.name ?? String(localized: "Deleted product"))
                                .font(.headline)
                            Stepper(value: quantityBinding(for: item), in: 0.01...100000, step: 1) {
                                Text("\(String(localized: "Quantity")): \(item.quantity.formatted(.number.precision(.fractionLength(0...2))))")
                            }
                            Picker("Customer Interest", selection: interestBinding(for: item)) {
                                ForEach(["Not Discussed", "Low", "Interested", "High", "Requested Quote", "Ordered"], id: \.self) {
                                    Text(LocalizedStringKey($0)).tag($0)
                                }
                            }
                            TextField("Product notes", text: notesBinding(for: item), axis: .vertical)
                                .lineLimit(2...4)
                            Button("Remove", role: .destructive) { modelContext.delete(item); save() }
                                .font(.caption)
                        }
                        .padding(.vertical, 5)
                    }
                }
            }
        }
        .navigationTitle("Visit Products")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") {
                    save()
                    dismiss()
                }
            }
        }
    }

    private func addProduct() {
        guard let id = UUID(uuidString: selectedProductID), !linkedItems.contains(where: { $0.productID == id }) else { return }
        modelContext.insert(VisitProduct(visitID: visit.id, productID: id))
        selectedProductID = ""
        save()
    }
    private func quantityBinding(for item: VisitProduct) -> Binding<Double> {
        Binding(get: { item.quantity }, set: { item.quantity = $0; save() })
    }
    private func interestBinding(for item: VisitProduct) -> Binding<String> {
        Binding(get: { item.interestLevel }, set: { item.interestLevel = $0; save() })
    }
    private func notesBinding(for item: VisitProduct) -> Binding<String> {
        Binding(get: { item.notes }, set: { item.notes = $0 })
    }
    private func save() { do { try modelContext.save() } catch { print("Visit product save error: \(error)") } }
}
