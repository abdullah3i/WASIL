import SwiftUI
import SwiftData

struct FollowUpsView: View {
    @State private var showAddFollowUp = false
    var body: some View {
        NavigationStack {
            FollowUpsContentView(showAddFollowUp: $showAddFollowUp)
                .navigationTitle("Follow-ups")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showAddFollowUp = true } label: { Image(systemName: "plus") }
                    }
                }
                .sheet(isPresented: $showAddFollowUp) { AddFollowUpView() }
        }
    }
}

struct FollowUpsContentView: View {
    enum Filter: String, CaseIterable, Identifiable {
        case pending = "Pending"
        case overdue = "Overdue"
        case today = "Today"
        case upcoming = "Upcoming"
        case completed = "Completed"

        var id: String { rawValue }
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(WASILToastCenter.self) private var toastCenter: WASILToastCenter?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var showAddFollowUp: Bool

    @Query(sort: \FollowUp.dueDate) private var followUps: [FollowUp]
    @Query private var organizations: [Organization]
    @Query private var contacts: [Contact]

    @State private var selectedFilter: Filter = .pending
    @State private var editingFollowUp: FollowUp?
    @State private var followUpToDelete: FollowUp?

    private var startOfToday: Date {
        Calendar.current.startOfDay(for: Date())
    }

    private var startOfTomorrow: Date {
        Calendar.current.date(byAdding: .day, value: 1, to: startOfToday) ?? startOfToday.addingTimeInterval(86400)
    }

    private var pendingFollowUps: [FollowUp] {
        followUps.filter { $0.status != "Completed" }
    }

    private var overdueFollowUps: [FollowUp] {
        pendingFollowUps.filter { $0.dueDate < startOfToday }
    }

    private var todayFollowUps: [FollowUp] {
        pendingFollowUps.filter { Calendar.current.isDateInToday($0.dueDate) }
    }

    private var upcomingFollowUps: [FollowUp] {
        pendingFollowUps.filter { $0.dueDate >= startOfTomorrow }
    }

    private var completedFollowUps: [FollowUp] {
        followUps.filter { $0.status == "Completed" }
    }

    private var displayedItems: [FollowUp] {
        switch selectedFilter {
        case .pending: return pendingFollowUps
        case .overdue: return overdueFollowUps
        case .today: return todayFollowUps
        case .upcoming: return upcomingFollowUps
        case .completed: return completedFollowUps
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                // Top 3 Summary Strip
                HStack(spacing: 10) {
                    statusSummaryPill(
                        title: "Overdue",
                        count: overdueFollowUps.count,
                        color: WASILTheme.danger,
                        active: selectedFilter == .overdue
                    ) {
                        withAnimation(.snappy) { selectedFilter = .overdue }
                    }
                    statusSummaryPill(
                        title: "Due Today",
                        count: todayFollowUps.count,
                        color: WASILTheme.warning,
                        active: selectedFilter == .today
                    ) {
                        withAnimation(.snappy) { selectedFilter = .today }
                    }
                    statusSummaryPill(
                        title: "Upcoming",
                        count: upcomingFollowUps.count,
                        color: WASILTheme.info,
                        active: selectedFilter == .upcoming
                    ) {
                        withAnimation(.snappy) { selectedFilter = .upcoming }
                    }
                }

                // Filter Chips
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Filter.allCases) { filter in
                            WASILFilterChip(
                                title: LocalizedStringKey(filter.rawValue),
                                count: count(for: filter),
                                isSelected: selectedFilter == filter
                            ) {
                                withAnimation(.snappy) { selectedFilter = filter }
                            }
                        }
                    }
                }

                // List
                if displayedItems.isEmpty {
                    WASILEmptyState(
                        icon: selectedFilter == .completed ? "checkmark.circle" : "checkmark.seal.fill",
                        title: "No follow-ups",
                        subtitle: selectedFilter == .pending
                            ? "You're all caught up. Add a follow-up reminder anytime."
                            : "No follow-ups in this category.",
                        actionTitle: selectedFilter != .completed ? "New Follow-up" : nil
                    ) {
                        showAddFollowUp = true
                    }
                    .padding(.top, 8)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(displayedItems) { followUp in
                            followUpCard(followUp)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 104)
            .wasilReadableWidth()
        }
        .background(WASILTheme.canvas)
        .sheet(item: $editingFollowUp) { followUp in
            NavigationStack { EditFollowUpView(followUp: followUp) }
        }
        .confirmationDialog(
            "Delete Follow-up?",
            isPresented: Binding(
                get: { followUpToDelete != nil },
                set: { if !$0 { followUpToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let followUp = followUpToDelete {
                    deleteFollowUp(followUp)
                    followUpToDelete = nil
                }
            }
            Button("Cancel", role: .cancel) { followUpToDelete = nil }
        } message: {
            Text("This follow-up will be permanently deleted.")
        }
    }

    private func count(for filter: Filter) -> Int {
        switch filter {
        case .pending: return pendingFollowUps.count
        case .overdue: return overdueFollowUps.count
        case .today: return todayFollowUps.count
        case .upcoming: return upcomingFollowUps.count
        case .completed: return completedFollowUps.count
        }
    }

    private func statusSummaryPill(title: LocalizedStringKey, count: Int, color: Color, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text("\(count)")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(color)
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(WASILTheme.inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            .padding(.vertical, 10)
            .background(active ? color.opacity(0.14) : WASILTheme.surface)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(active ? color : WASILTheme.border.opacity(0.85), lineWidth: active ? 1.5 : 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(WASILPressButtonStyle())
        .accessibilityAddTraits(active ? [.isSelected] : [])
    }

    private func followUpCard(_ followUp: FollowUp) -> some View {
        let isCompleted = followUp.status == "Completed"
        let isOverdue = !isCompleted && followUp.dueDate < startOfToday
        let isToday = !isCompleted && Calendar.current.isDateInToday(followUp.dueDate)
        let statusColor: Color = isCompleted
            ? WASILTheme.success
            : (isOverdue ? WASILTheme.danger : (isToday ? WASILTheme.warning : WASILTheme.info))

        let orgName = organizations.first { $0.id == followUp.organizationID }?.name ?? String(localized: "Unknown Organization")
        let contactName = contacts.first { $0.id == followUp.contactID }.map {
            "\($0.firstName) \($0.lastName)".trimmingCharacters(in: .whitespaces)
        }

        return WASILCard(padding: 14) {
            VStack(alignment: .leading, spacing: WASILSpacing.sm) {
                HStack(alignment: .top, spacing: WASILSpacing.sm) {
                    Button {
                        withAnimation(WASILMotion.snappy(reduceMotion: reduceMotion)) {
                            if isCompleted {
                                reopenFollowUp(followUp)
                            } else {
                                completeFollowUp(followUp)
                            }
                        }
                    } label: {
                        Image(systemName: isCompleted ? "checkmark.circle.fill" : "circle")
                            .font(.title2)
                            .foregroundStyle(statusColor)
                            .frame(width: WASILIconSize.touchTarget, height: WASILIconSize.touchTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(WASILPressButtonStyle(pressedScale: 0.90))
                    .accessibilityLabel(isCompleted ? "Mark as Pending" : "Mark as Completed")

                    VStack(alignment: .leading, spacing: 5) {
                        Text(followUp.title)
                            .font(.system(.headline, design: .rounded, weight: .semibold))
                            .strikethrough(isCompleted, color: WASILTheme.inkTertiary)
                            .foregroundStyle(isCompleted ? WASILTheme.inkSecondary : WASILTheme.inkPrimary)

                        HStack(spacing: 6) {
                            Label(orgName, systemImage: "building.2")
                                .font(.caption)
                                .foregroundStyle(WASILTheme.inkSecondary)
                                .lineLimit(1)

                            if let contactName, !contactName.isEmpty {
                                Text("·").foregroundStyle(WASILTheme.inkTertiary)
                                Text(contactName)
                                    .font(.caption)
                                    .foregroundStyle(WASILTheme.inkSecondary)
                                    .lineLimit(1)
                            }
                        }

                        if !followUp.notes.isEmpty {
                            Text(followUp.notes)
                                .font(.caption)
                                .foregroundStyle(WASILTheme.inkTertiary)
                                .lineLimit(2)
                        }
                    }
                    .padding(.top, 6)
                }

                HStack(spacing: WASILSpacing.sm) {
                    WASILPillBadge(
                        text: LocalizedStringKey(followUp.dueDate.formatted(date: .abbreviated, time: .shortened)),
                        icon: isOverdue ? "exclamationmark.triangle.fill" : "calendar",
                        color: statusColor
                    )

                    Spacer()

                    if !isCompleted {
                        Menu {
                            Button { snoozeFollowUp(followUp, days: 1) } label: {
                                Label("Tomorrow (+1 day)", systemImage: "sunrise")
                            }
                            Button { snoozeFollowUp(followUp, days: 3) } label: {
                                Label("In 3 days", systemImage: "calendar.badge.plus")
                            }
                            Button { snoozeFollowUp(followUp, days: 7) } label: {
                                Label("Next week (+7 days)", systemImage: "calendar")
                            }
                        } label: {
                            Image(systemName: "clock.arrow.2.circlepath")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(WASILTheme.warning)
                                .frame(width: 34, height: 34)
                                .background(WASILTheme.warning.opacity(0.14))
                                .clipShape(Circle())
                                .frame(minWidth: WASILIconSize.touchTarget, minHeight: WASILIconSize.touchTarget)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Snooze")
                    }

                    WASILCircleActionButton(
                        systemImage: "pencil",
                        label: "Edit",
                        color: WASILTheme.inkSecondary,
                        background: WASILTheme.surfaceElevated
                    ) {
                        editingFollowUp = followUp
                    }

                    WASILCircleActionButton(
                        systemImage: "trash",
                        label: "Delete",
                        color: WASILTheme.danger,
                        background: WASILTheme.danger.opacity(0.12)
                    ) {
                        followUpToDelete = followUp
                    }
                }
            }
        }
    }

    private func completeFollowUp(_ followUp: FollowUp) {
        followUp.status = "Completed"
        WASILNotifications.cancelFollowUp(id: followUp.id)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        toastCenter?.show(String(localized: "Follow-up completed"))
        do { try modelContext.save() } catch { print("Follow-up update error: \(error)") }
    }

    private func reopenFollowUp(_ followUp: FollowUp) {
        followUp.status = "Pending"
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        toastCenter?.show(String(localized: "Marked as Pending"), icon: "arrow.uturn.backward.circle.fill", tint: WASILTheme.info)
        Task {
            let allowed = await WASILNotifications.requestPermission()
            if allowed {
                await WASILNotifications.scheduleFollowUp(
                    id: followUp.id,
                    title: followUp.title,
                    date: notificationDate(for: followUp.dueDate)
                )
            }
        }
        do { try modelContext.save() } catch { print("Follow-up reopen error: \(error)") }
    }

    private func snoozeFollowUp(_ followUp: FollowUp, days: Int) {
        let baseDate = max(followUp.dueDate, Date())
        guard let nextDate = Calendar.current.date(byAdding: .day, value: days, to: baseDate) else { return }
        followUp.dueDate = nextDate
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        toastCenter?.show(String(localized: "Follow-up rescheduled"), icon: "clock.arrow.2.circlepath", tint: WASILTheme.warning)
        Task {
            let allowed = await WASILNotifications.requestPermission()
            if allowed {
                await WASILNotifications.scheduleFollowUp(
                    id: followUp.id,
                    title: followUp.title,
                    date: notificationDate(for: followUp.dueDate)
                )
            }
        }
        do { try modelContext.save() } catch { print("Follow-up snooze error: \(error)") }
    }

    private func deleteFollowUp(_ followUp: FollowUp) {
        WASILNotifications.cancelFollowUp(id: followUp.id)
        modelContext.delete(followUp)
        do { try modelContext.save() } catch { print("Follow-up delete error: \(error)") }
    }
}

// MARK: - Add Standalone Follow-up

struct AddFollowUpView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Organization.name) private var organizations: [Organization]
    @Query(sort: \Contact.firstName) private var contacts: [Contact]

    @State private var title = ""
    @State private var selectedOrganizationID: UUID?
    @State private var selectedContactID: UUID?
    @State private var dueDate = Date()
    @State private var notes = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Follow-up Details") {
                    TextField("Title", text: $title)

                    Picker("Organization", selection: $selectedOrganizationID) {
                        Text("Select Organization").tag(UUID?.none)
                        ForEach(organizations) { organization in
                            Text(organization.name).tag(Optional(organization.id))
                        }
                    }

                    Picker("Contact", selection: $selectedContactID) {
                        Text("No contact").tag(Optional<UUID>.none)
                        ForEach(contacts) { contact in
                            Text("\(contact.firstName) \(contact.lastName)").tag(Optional(contact.id))
                        }
                    }

                    DatePicker("Due Date & Time", selection: $dueDate, displayedComponents: [.date, .hourAndMinute])
                }

                Section("Notes") {
                    TextField("Add notes", text: $notes, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
            .navigationTitle("New Follow-up")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedOrganizationID == nil)
                }
            }
        }
    }

    private func save() {
        guard let organizationID = selectedOrganizationID else { return }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let followUp = FollowUp(organizationID: organizationID, title: cleanTitle, dueDate: dueDate)
        followUp.contactID = selectedContactID
        followUp.notes = notes
        modelContext.insert(followUp)
        do {
            try modelContext.save()
            Task {
                let allowed = await WASILNotifications.requestPermission()
                if allowed {
                    await WASILNotifications.scheduleFollowUp(
                        id: followUp.id,
                        title: followUp.title,
                        date: notificationDate(for: followUp.dueDate)
                    )
                }
            }
            dismiss()
        } catch {
            print("Follow-up create error: \(error)")
        }
    }
}

// MARK: - Edit Follow-up

struct EditFollowUpView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Organization.name) private var organizations: [Organization]
    @Query(sort: \Contact.firstName) private var contacts: [Contact]

    let followUp: FollowUp

    @State private var selectedOrganizationID: UUID
    @State private var selectedContactID: UUID?
    @State private var title: String
    @State private var dueDate: Date
    @State private var notes: String

    init(followUp: FollowUp) {
        self.followUp = followUp
        _selectedOrganizationID = State(initialValue: followUp.organizationID)
        _selectedContactID = State(initialValue: followUp.contactID)
        _title = State(initialValue: followUp.title)
        _dueDate = State(initialValue: followUp.dueDate)
        _notes = State(initialValue: followUp.notes)
    }

    var body: some View {
        Form {
            Section("Follow-up Details") {
                TextField("Title", text: $title)

                Picker("Organization", selection: $selectedOrganizationID) {
                    ForEach(organizations) { organization in
                        Text(organization.name).tag(organization.id)
                    }
                }

                Picker("Contact", selection: $selectedContactID) {
                    Text("No contact").tag(Optional<UUID>.none)
                    ForEach(contacts) { contact in
                        Text("\(contact.firstName) \(contact.lastName)").tag(Optional(contact.id))
                    }
                }

                DatePicker("Due Date & Time", selection: $dueDate, displayedComponents: [.date, .hourAndMinute])
            }

            Section("Notes") {
                TextField("Add notes", text: $notes, axis: .vertical)
                    .lineLimit(3...6)
            }
        }
        .navigationTitle("Edit Follow-up")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { saveChanges() }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func saveChanges() {
        followUp.organizationID = selectedOrganizationID
        followUp.contactID = selectedContactID
        followUp.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        followUp.dueDate = dueDate
        followUp.notes = notes

        do {
            try modelContext.save()
            if followUp.status != "Completed" {
                Task {
                    let allowed = await WASILNotifications.requestPermission()
                    if allowed {
                        await WASILNotifications.scheduleFollowUp(
                            id: followUp.id,
                            title: followUp.title,
                            date: notificationDate(for: followUp.dueDate)
                        )
                    }
                }
            } else {
                WASILNotifications.cancelFollowUp(id: followUp.id)
            }
            dismiss()
        } catch {
            print("Follow-up save error: \(error)")
        }
    }
}

private func notificationDate(for date: Date) -> Date {
    date
}
