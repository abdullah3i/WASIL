import SwiftUI
import SwiftData
import Contacts
import UniformTypeIdentifiers
import PhotosUI

// MARK: - Main Tab Navigation (5 Executive Tabs + Auto-Hiding Interactive Liquid-Glass Floating Pill Bar)

struct ContentView: View {
    @AppStorage("wasilLanguage") private var appLanguage = "en"
    @AppStorage("wasilAppearance") private var appearanceRaw = WASILAppearance.dark.rawValue

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var allFollowUps: [FollowUp]

    @State private var navState = WASILNavigationState()
    @State private var toastCenter = WASILToastCenter()
    @State private var selectedTab: WASILTab = .home
    @State private var clientsSection: ClientsHubView.Section = .organizations
    @State private var salesSection: SalesHubView.Section = .pipeline
    @State private var tasksSection: TasksHubView.Section = .followUps

    @State private var showAddVisit = false
    @State private var showAddOrganization = false
    @State private var showAddQuotation = false
    @State private var showSettings = false

    private var appearance: WASILAppearance {
        WASILAppearance(rawValue: appearanceRaw) ?? .dark
    }

    private var toastTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }
        return .asymmetric(
            insertion: .move(edge: .top).combined(with: .opacity),
            removal: .opacity
        )
    }

    private var tabBarAnimation: Animation {
        navState.isTabBarHidden
            ? WASILMotion.exit(reduceMotion: reduceMotion)
            : WASILMotion.snappy(reduceMotion: reduceMotion)
    }

    private var overdueFollowUpsCount: Int {
        let startOfToday = Calendar.current.startOfDay(for: Date())
        return allFollowUps.filter { $0.status != "Completed" && $0.dueDate < startOfToday }.count
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                DashboardView(
                    selectedTab: $selectedTab,
                    clientsSection: $clientsSection,
                    salesSection: $salesSection,
                    tasksSection: $tasksSection,
                    showAddVisit: $showAddVisit,
                    showAddOrganization: $showAddOrganization,
                    showAddQuotation: $showAddQuotation,
                    showSettings: $showSettings
                )
                .toolbar(.hidden, for: .tabBar)
                .tag(WASILTab.home)

                VisitsView()
                    .toolbar(.hidden, for: .tabBar)
                    .tag(WASILTab.visits)

                ClientsHubView(selectedSection: $clientsSection)
                    .toolbar(.hidden, for: .tabBar)
                    .tag(WASILTab.clients)

                SalesHubView(selectedSection: $salesSection)
                    .toolbar(.hidden, for: .tabBar)
                    .tag(WASILTab.sales)

                TasksHubView(selectedSection: $tasksSection)
                    .toolbar(.hidden, for: .tabBar)
                    .tag(WASILTab.tasks)
            }
            .environment(navState)
            .environment(toastCenter)

            WASILFloatingTabBar(
                selectedTab: $selectedTab,
                overdueCount: overdueFollowUpsCount
            )
            .offset(y: navState.isTabBarHidden ? 120 : 0)
            .opacity(navState.isTabBarHidden ? 0 : 1)
            .allowsHitTesting(!navState.isTabBarHidden)
            .animation(tabBarAnimation, value: navState.isTabBarHidden)
            .ignoresSafeArea(.keyboard, edges: .bottom)

            // Non-intrusive top confirmation toast
            VStack {
                if let toast = toastCenter.current {
                    WASILToastBanner(item: toast)
                        .padding(.top, WASILSpacing.sm)
                        .transition(toastTransition)
                }
                Spacer()
            }
            .animation(WASILMotion.snappy(reduceMotion: reduceMotion), value: toastCenter.current)
            .allowsHitTesting(false)
        }
        .onAppear {
            UITabBar.appearance().isHidden = true
        }
        .sheet(isPresented: $showAddVisit) {
            AddVisitView()
        }
        .sheet(isPresented: $showAddOrganization) {
            AddOrganizationView()
        }
        .sheet(isPresented: $showAddQuotation) {
            AddQuotationView()
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .tint(WASILTheme.accent)
        .preferredColorScheme(appearance.colorScheme)
        .environment(\.locale, Locale(identifier: appLanguage))
        .environment(\.layoutDirection, appLanguage == "ar" ? .rightToLeft : .leftToRight)
    }
}

// MARK: - Executive Home Dashboard

struct DashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(WASILToastCenter.self) private var toastCenter: WASILToastCenter?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding var selectedTab: WASILTab
    @Binding var clientsSection: ClientsHubView.Section
    @Binding var salesSection: SalesHubView.Section
    @Binding var tasksSection: TasksHubView.Section

    @Binding var showAddVisit: Bool
    @Binding var showAddOrganization: Bool
    @Binding var showAddQuotation: Bool
    @Binding var showSettings: Bool

    @AppStorage(WASILCheckInKeys.orgID) private var checkInOrgID = ""
    @AppStorage(WASILCheckInKeys.startTime) private var checkInStartTime: Double = 0
    @AppStorage(WASILCheckInKeys.visitType) private var checkInVisitType = "Customer Meeting"
    @AppStorage(WASILTargetKeys.monthlyVisits) private var monthlyVisitTarget: Int = 30
    @AppStorage(WASILTargetKeys.monthlySales) private var monthlySalesTarget: Double = 150000

    @Query(sort: \Visit.startTime, order: .reverse) private var visits: [Visit]
    @Query private var organizations: [Organization]
    @Query private var contacts: [Contact]
    @Query(sort: \FollowUp.dueDate) private var followUps: [FollowUp]
    @Query(sort: \SalesOpportunity.updatedAt, order: .reverse) private var opportunities: [SalesOpportunity]
    @Query private var quotations: [SalesQuotation]

    @State private var editingFollowUp: FollowUp?
    @State private var showCheckInPicker = false
    @State private var checkOutDraft: WASILCheckInDraft?
    @State private var showEditTargets = false

    private var monthlyVisitsCount: Int {
        visits.filter { Calendar.current.isDate($0.startTime, equalTo: Date(), toGranularity: .month) }.count
    }

    private var monthlyClosedSales: Double {
        let wonDeals = opportunities
            .filter { $0.stage == "Won" && Calendar.current.isDate($0.updatedAt, equalTo: Date(), toGranularity: .month) }
            .reduce(0) { $0 + $1.estimatedValue }
        if wonDeals > 0 { return wonDeals }
        return quotations
            .filter { $0.status == "Accepted" && Calendar.current.isDate($0.issueDate, equalTo: Date(), toGranularity: .month) }
            .reduce(0) { $0 + $1.total }
    }

    private var pendingFollowUps: [FollowUp] {
        followUps.filter { $0.status != "Completed" }
    }

    private var overdueFollowUpsCount: Int {
        let startOfToday = Calendar.current.startOfDay(for: Date())
        return pendingFollowUps.filter { $0.dueDate < startOfToday }.count
    }

    private var openOpportunities: [SalesOpportunity] {
        opportunities.filter { !["Won", "Lost"].contains($0.stage) }
    }

    private var openPipelineValue: Double {
        openOpportunities.reduce(0) { $0 + $1.estimatedValue }
    }

    private var activeCheckInOrganization: Organization? {
        guard !checkInOrgID.isEmpty, let id = UUID(uuidString: checkInOrgID) else { return nil }
        return organizations.first { $0.id == id }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Header
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(Date.now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()).uppercased())
                                .font(.caption2.weight(.bold))
                                .tracking(1.1)
                                .foregroundStyle(WASILTheme.accent)

                            Text(WASILFormatters.greetingKey())
                                .font(.system(.title, design: .rounded, weight: .bold))
                                .foregroundStyle(WASILTheme.inkPrimary)

                            Text("Here's your field activity overview.")
                                .font(.subheadline)
                                .foregroundStyle(WASILTheme.inkSecondary)
                        }

                        Spacer()

                        Button {
                            showSettings = true
                        } label: {
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(WASILTheme.inkPrimary)
                                .frame(width: WASILIconSize.touchTarget, height: WASILIconSize.touchTarget)
                                .background(WASILTheme.surface)
                                .overlay(
                                    Circle().strokeBorder(WASILTheme.border, lineWidth: 1)
                                )
                                .clipShape(Circle())
                        }
                        .buttonStyle(WASILPressButtonStyle(pressedScale: 0.94))
                        .accessibilityLabel("Settings")
                    }

                    // Active Live Check-In Banner
                    if let activeOrg = activeCheckInOrganization, checkInStartTime > 0 {
                        activeCheckInBanner(organization: activeOrg, startDate: Date(timeIntervalSince1970: checkInStartTime))
                    }

                    // Primary CTA + Quick Actions
                    VStack(spacing: 10) {
                        Button {
                            showAddVisit = true
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 26))
                                    .foregroundStyle(.white)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Record a Visit")
                                        .font(.system(.headline, design: .rounded, weight: .bold))
                                        .foregroundStyle(.white)
                                    Text("Log a new customer interaction")
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.85))
                                }

                                Spacer()

                                Image(systemName: "arrow.forward")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 32, height: 32)
                                    .background(Color.white.opacity(0.18))
                                    .clipShape(Circle())
                            }
                            .padding(WASILSpacing.lg)
                            .background(WASILTheme.accentGradient)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(WASILPressButtonStyle())

                        HStack(spacing: 8) {
                            quickActionPill(
                                icon: activeCheckInOrganization == nil ? "location.circle.fill" : "stop.circle.fill",
                                title: activeCheckInOrganization == nil ? "Check In" : "Check Out",
                                color: activeCheckInOrganization == nil ? WASILTheme.accent : WASILTheme.danger
                            ) {
                                if let activeOrg = activeCheckInOrganization, checkInStartTime > 0 {
                                    checkOutDraft = WASILCheckInDraft(
                                        organizationID: activeOrg.id,
                                        startTime: Date(timeIntervalSince1970: checkInStartTime),
                                        endTime: Date(),
                                        visitType: checkInVisitType
                                    )
                                } else {
                                    showCheckInPicker = true
                                }
                            }
                            quickActionPill(icon: "building.2.fill", title: "New Org", color: WASILTheme.info) {
                                showAddOrganization = true
                            }
                            quickActionPill(icon: "doc.text.fill", title: "New Quote", color: WASILTheme.indigo) {
                                showAddQuotation = true
                            }
                            quickActionPill(icon: "map.fill", title: "Plan Route", color: WASILTheme.success) {
                                clientsSection = .routes
                                selectedTab = .clients
                            }
                        }
                    }

                    // Monthly Targets Card
                    monthlyTargetsCard

                    // Interactive KPI Grid
                    VStack(alignment: .leading, spacing: 12) {
                        WASILSectionHeader(
                            title: "Activity Overview",
                            subtitle: "Your performance at a glance"
                        )

                        LazyVGrid(
                            columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                            spacing: 12
                        ) {
                            WASILStatTile(
                                title: "Visits",
                                value: "\(monthlyVisitsCount)",
                                subtitle: "This month",
                                icon: "location.fill",
                                color: WASILTheme.accent
                            ) {
                                selectedTab = .visits
                            }

                            WASILStatTile(
                                title: "Pipeline",
                                value: WASILFormatters.compactSAR(openPipelineValue),
                                subtitle: "Open deals",
                                icon: "chart.line.uptrend.xyaxis",
                                color: WASILTheme.success
                            ) {
                                salesSection = .pipeline
                                selectedTab = .sales
                            }

                            WASILStatTile(
                                title: "Follow-ups",
                                value: "\(pendingFollowUps.count)",
                                subtitle: overdueFollowUpsCount > 0 ? "Includes overdue" : "Pending actions",
                                icon: "bell.fill",
                                color: overdueFollowUpsCount > 0 ? WASILTheme.danger : WASILTheme.warning,
                                badgeCount: overdueFollowUpsCount
                            ) {
                                tasksSection = .followUps
                                selectedTab = .tasks
                            }

                            WASILStatTile(
                                title: "Clients",
                                value: "\(organizations.count)",
                                subtitle: "Organizations",
                                icon: "building.2.fill",
                                color: WASILTheme.info
                            ) {
                                clientsSection = .organizations
                                selectedTab = .clients
                            }
                        }
                    }

                    // Priority Follow-ups (Interactive!)
                    VStack(alignment: .leading, spacing: 12) {
                        WASILSectionHeader(
                            title: "Upcoming Follow-ups",
                            subtitle: "Stay on top of your commitments",
                            actionTitle: "View all"
                        ) {
                            tasksSection = .followUps
                            selectedTab = .tasks
                        }

                        if pendingFollowUps.isEmpty {
                            WASILEmptyState(
                                icon: "checkmark.seal.fill",
                                title: "You're all caught up",
                                subtitle: "No pending follow-ups."
                            )
                        } else {
                            VStack(spacing: 10) {
                                ForEach(pendingFollowUps.prefix(3)) { followUp in
                                    dashboardFollowUpCard(followUp)
                                }
                            }
                        }
                    }

                    // Recent Visits
                    VStack(alignment: .leading, spacing: 12) {
                        WASILSectionHeader(
                            title: "Recent Visits",
                            subtitle: "Your latest field activities",
                            actionTitle: "View all"
                        ) {
                            selectedTab = .visits
                        }

                        if visits.isEmpty {
                            WASILEmptyState(
                                icon: "calendar.badge.clock",
                                title: "No visits recorded yet",
                                subtitle: "Your visit history will appear here.",
                                actionTitle: "Record a Visit"
                            ) {
                                showAddVisit = true
                            }
                        } else {
                            VStack(spacing: 10) {
                                ForEach(visits.prefix(3)) { visit in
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
                                }
                            }
                        }
                    }

                    // Open Opportunities Snapshot
                    if !openOpportunities.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            WASILSectionHeader(
                                title: "Active Pipeline",
                                subtitle: "Top open opportunities",
                                actionTitle: "View all"
                            ) {
                                salesSection = .pipeline
                                selectedTab = .sales
                            }

                            VStack(spacing: 10) {
                                ForEach(openOpportunities.prefix(3)) { item in
                                    NavigationLink {
                                        OpportunityDetailView(opportunity: item)
                                    } label: {
                                        OpportunityCardRow(
                                            opportunity: item,
                                            organizationName: organizations.first { $0.id == item.organizationID }?.name ?? String(localized: "Unknown Organization")
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 108)
                .wasilReadableWidth()
            }
            .background(WASILTheme.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $editingFollowUp) { followUp in
                NavigationStack { EditFollowUpView(followUp: followUp) }
            }
            .sheet(isPresented: $showCheckInPicker) {
                CheckInPickerSheet()
            }
            .sheet(item: $checkOutDraft) { draft in
                AddVisitView(
                    preselectedOrganizationID: draft.organizationID,
                    preselectedStartTime: draft.startTime,
                    preselectedEndTime: draft.endTime,
                    preselectedVisitType: draft.visitType
                ) {
                    checkInOrgID = ""
                    checkInStartTime = 0
                }
            }
            .sheet(isPresented: $showEditTargets) {
                EditTargetsSheet()
            }
        }
    }

    private func activeCheckInBanner(organization: Organization, startDate: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = max(0, Int(context.date.timeIntervalSince(startDate)))
            let hours = elapsed / 3600
            let mins = (elapsed % 3600) / 60
            let secs = elapsed % 60
            let formatted = String(format: "%02d:%02d:%02d", hours, mins, secs)

            WASILCard(padding: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(WASILTheme.success)
                            .frame(width: 10, height: 10)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Active Visit In Progress")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(WASILTheme.success)
                            Text(organization.name)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(WASILTheme.inkPrimary)
                                .lineLimit(1)
                        }

                        Spacer()

                        Text(formatted)
                            .font(.system(.subheadline, design: .monospaced, weight: .bold))
                            .foregroundStyle(WASILTheme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(WASILTheme.accent.opacity(0.14))
                            .clipShape(Capsule())
                    }

                    HStack(spacing: 10) {
                        Button {
                            checkOutDraft = WASILCheckInDraft(
                                organizationID: organization.id,
                                startTime: startDate,
                                endTime: Date(),
                                visitType: checkInVisitType
                            )
                        } label: {
                            Label("Check Out & Save Visit", systemImage: "checkmark.circle.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(WASILTheme.success)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        Button {
                            checkInOrgID = ""
                            checkInStartTime = 0
                        } label: {
                            Text("Cancel")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(WASILTheme.danger)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(WASILTheme.danger.opacity(0.12))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var monthlyTargetsCard: some View {
        let visitProgress = min(1.0, Double(monthlyVisitsCount) / Double(max(1, monthlyVisitTarget)))
        let salesProgress = min(1.0, monthlyClosedSales / max(1, monthlySalesTarget))

        return WASILCard(padding: 15) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Monthly Targets", systemImage: "target")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(WASILTheme.inkPrimary)
                    Spacer()
                    Button {
                        showEditTargets = true
                    } label: {
                        Text("Edit")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(WASILTheme.accent)
                    }
                    .buttonStyle(.plain)
                }

                VStack(spacing: 10) {
                    targetProgressRow(
                        label: "Visits",
                        current: "\(monthlyVisitsCount)",
                        goal: "\(monthlyVisitTarget)",
                        progress: visitProgress,
                        color: WASILTheme.accent
                    )
                    targetProgressRow(
                        label: "Sales",
                        current: WASILFormatters.compactSAR(monthlyClosedSales),
                        goal: WASILFormatters.compactSAR(monthlySalesTarget),
                        progress: salesProgress,
                        color: WASILTheme.success
                    )
                }
            }
        }
    }

    private func targetProgressRow(label: LocalizedStringKey, current: String, goal: String, progress: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(WASILTheme.inkSecondary)
                Spacer()
                Text("\(current) / \(goal)")
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(WASILTheme.inkPrimary)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(WASILTheme.surfaceElevated).frame(height: 6)
                    Capsule()
                        .fill(color)
                        .frame(width: max(6, proxy.size.width * CGFloat(progress)), height: 6)
                }
            }
            .frame(height: 6)
        }
    }

    private func quickActionPill(icon: String, title: LocalizedStringKey, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(color)
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(WASILTheme.inkPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.vertical, 8)
            .padding(.horizontal, 4)
            .background(WASILTheme.surface)
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(WASILTheme.border.opacity(0.9), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(WASILPressButtonStyle())
    }

    private func dashboardFollowUpCard(_ followUp: FollowUp) -> some View {
        let startOfToday = Calendar.current.startOfDay(for: Date())
        let isOverdue = followUp.dueDate < startOfToday
        let isToday = Calendar.current.isDateInToday(followUp.dueDate)
        let statusColor: Color = isOverdue ? WASILTheme.danger : (isToday ? WASILTheme.warning : WASILTheme.info)
        let orgName = organizations.first { $0.id == followUp.organizationID }?.name ?? String(localized: "Unknown Organization")

        return WASILCard(padding: 12) {
            HStack(spacing: WASILSpacing.sm) {
                Button {
                    withAnimation(WASILMotion.snappy(reduceMotion: reduceMotion)) {
                        followUp.status = "Completed"
                        WASILNotifications.cancelFollowUp(id: followUp.id)
                        try? modelContext.save()
                    }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    toastCenter?.show(String(localized: "Follow-up completed"))
                } label: {
                    Image(systemName: "circle")
                        .font(.title3)
                        .foregroundStyle(statusColor)
                        .frame(width: WASILIconSize.touchTarget, height: WASILIconSize.touchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(WASILPressButtonStyle(pressedScale: 0.90))
                .accessibilityLabel("Mark as Completed")

                Button {
                    editingFollowUp = followUp
                } label: {
                    HStack(spacing: WASILSpacing.sm) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(followUp.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(WASILTheme.inkPrimary)
                                .lineLimit(1)

                            Text(orgName)
                                .font(.caption)
                                .foregroundStyle(WASILTheme.inkSecondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        WASILPillBadge(
                            text: LocalizedStringKey(followUp.dueDate.formatted(date: .abbreviated, time: .shortened)),
                            icon: isOverdue ? "exclamationmark.triangle.fill" : "calendar",
                            color: statusColor
                        )
                    }
                    .frame(minHeight: WASILIconSize.touchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(WASILPressButtonStyle(pressedScale: 0.99))
            }
        }
    }
}

// MARK: - Check-In Picker Sheet

struct CheckInPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(WASILCheckInKeys.orgID) private var checkInOrgID = ""
    @AppStorage(WASILCheckInKeys.startTime) private var checkInStartTime: Double = 0
    @AppStorage(WASILCheckInKeys.visitType) private var checkInVisitType = "Customer Meeting"

    @Query(sort: \Organization.name) private var organizations: [Organization]
    @State private var selectedOrganizationID = ""
    @State private var visitType = "Customer Meeting"

    var body: some View {
        NavigationStack {
            Form {
                Section("Start Live Visit") {
                    if organizations.isEmpty {
                        Text("Add an organization first to start a visit check-in.")
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Organization", selection: $selectedOrganizationID) {
                            Text("Select Organization").tag("")
                            ForEach(organizations) { org in
                                Text(org.name).tag(org.id.uuidString)
                            }
                        }

                        Picker("Visit Type", selection: $visitType) {
                            ForEach(AddVisitView.visitTypes, id: \.self) { type in
                                Text(LocalizedStringKey(type)).tag(type)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Visit Check-In")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") {
                        checkInOrgID = selectedOrganizationID
                        checkInStartTime = Date().timeIntervalSince1970
                        checkInVisitType = visitType
                        dismiss()
                    }
                    .disabled(selectedOrganizationID.isEmpty)
                }
            }
        }
    }
}

// MARK: - Edit Monthly Targets Sheet

struct EditTargetsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(WASILTargetKeys.monthlyVisits) private var monthlyVisitTarget: Int = 30
    @AppStorage(WASILTargetKeys.monthlySales) private var monthlySalesTarget: Double = 150000

    @State private var visitsText = ""
    @State private var salesText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Monthly Targets") {
                    TextField("Monthly Visits Target", text: $visitsText)
                        .keyboardType(.numberPad)
                    TextField("Monthly Sales Target (SAR)", text: $salesText)
                        .keyboardType(.decimalPad)
                }
            }
            .navigationTitle("Monthly Targets")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                visitsText = "\(monthlyVisitTarget)"
                salesText = "\(Int(monthlySalesTarget))"
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let v = WASILNumberParser.parse(visitsText), v >= 1 {
                            monthlyVisitTarget = Int(v)
                        }
                        if let s = WASILNumberParser.parse(salesText), s >= 1 {
                            monthlySalesTarget = s
                        }
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Clients Hub (Organizations + Contacts + Routes)

struct ClientsHubView: View {
    enum Section: String, CaseIterable, Identifiable {
        case organizations
        case contacts
        case routes

        var id: String { rawValue }

        var titleKey: LocalizedStringKey {
            switch self {
            case .organizations: return "Organizations"
            case .contacts: return "Contacts"
            case .routes: return "Routes"
            }
        }

        var icon: String {
            switch self {
            case .organizations: return "building.2.fill"
            case .contacts: return "person.2.fill"
            case .routes: return "map.fill"
            }
        }
    }

    @Binding var selectedSection: Section
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Contact.firstName) private var contacts: [Contact]

    @State private var showAddOrganization = false
    @State private var showAddContact = false
    @State private var showDeviceContactPicker = false
    @State private var contactsCSVDocument: WASILCSVDocument?
    @State private var showContactsExporter = false

    private var contactsCSV: String {
        let header = "First Name,Last Name,Phone,Email,Notes"
        let rows = contacts.map {
            [$0.firstName, $0.lastName, $0.phone, $0.email, $0.notes]
                .map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
                .joined(separator: ",")
        }
        return ([header] + rows).joined(separator: "\n")
    }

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
                case .organizations:
                    OrganizationsContentView(showAddOrganization: $showAddOrganization)
                case .contacts:
                    ContactsContentView(showAddContact: $showAddContact)
                case .routes:
                    RoutesContentView()
                }
            }
            .background(WASILTheme.canvas.ignoresSafeArea())
            .navigationTitle("Clients")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if selectedSection == .organizations {
                        Button {
                            showAddOrganization = true
                        } label: {
                            Image(systemName: "plus")
                                .fontWeight(.semibold)
                        }
                    } else if selectedSection == .contacts {
                        Menu {
                            Button {
                                showAddContact = true
                            } label: {
                                Label("Add Contact", systemImage: "person.badge.plus")
                            }
                            Button {
                                showDeviceContactPicker = true
                            } label: {
                                Label("Import from iPhone", systemImage: "person.crop.circle.badge.plus")
                            }
                            Button {
                                contactsCSVDocument = WASILCSVDocument(data: Data(("\u{FEFF}" + contactsCSV).utf8))
                                showContactsExporter = true
                            } label: {
                                Label("Export Contacts CSV", systemImage: "square.and.arrow.up")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }

                        Button {
                            showAddContact = true
                        } label: {
                            Image(systemName: "plus")
                                .fontWeight(.semibold)
                        }
                    }
                }
            }
            .sheet(isPresented: $showAddOrganization) {
                AddOrganizationView()
            }
            .sheet(isPresented: $showAddContact) {
                AddContactView()
            }
            .sheet(isPresented: $showDeviceContactPicker) {
                DeviceContactPicker { selected in
                    let first = selected.givenName.trimmingCharacters(in: .whitespacesAndNewlines)
                    let last = selected.familyName.trimmingCharacters(in: .whitespacesAndNewlines)
                    let fallback = selected.organizationName.trimmingCharacters(in: .whitespacesAndNewlines)
                    let contact = Contact(
                        firstName: first.isEmpty && last.isEmpty ? (fallback.isEmpty ? "Imported Contact" : fallback) : first,
                        lastName: last
                    )
                    contact.phone = selected.phoneNumbers.first?.value.stringValue ?? ""
                    contact.email = selected.emailAddresses.first?.value as String? ?? ""
                    modelContext.insert(contact)
                    try? modelContext.save()
                    showDeviceContactPicker = false
                }
            }
            .fileExporter(
                isPresented: $showContactsExporter,
                document: contactsCSVDocument,
                contentType: .commaSeparatedText,
                defaultFilename: "WASIL-Contacts"
            ) { _ in }
        }
    }
}

// MARK: - Organizations

struct OrganizationsView: View {
    @State private var showAddOrganization = false
    var body: some View {
        NavigationStack {
            OrganizationsContentView(showAddOrganization: $showAddOrganization)
                .navigationTitle("Organizations")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showAddOrganization = true } label: { Image(systemName: "plus") }
                    }
                }
                .sheet(isPresented: $showAddOrganization) { AddOrganizationView() }
        }
    }
}

struct OrganizationsContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Binding var showAddOrganization: Bool

    @Query(sort: \Organization.name) private var organizations: [Organization]
    @Query private var organizationLinks: [OrganizationContact]
    @Query private var visits: [Visit]
    @Query private var followUps: [FollowUp]
    @Query private var visitProducts: [VisitProduct]
    @Query private var opportunities: [SalesOpportunity]
    @Query private var quotations: [SalesQuotation]
    @Query private var quotationLineItems: [QuotationLineItem]
    @Query private var attachments: [WASILAttachment]

    @State private var searchText = ""
    @State private var selectedType = "All"
    @State private var organizationToDelete: Organization?

    private var availableTypes: [String] {
        let present = Set(organizations.map(\.type))
        return ["All"] + OrganizationFormOptions.types.filter { present.contains($0) }
    }

    private var filteredOrganizations: [Organization] {
        organizations.filter { org in
            let matchesType = selectedType == "All" || org.type == selectedType
            let matchesSearch = searchText.isEmpty ||
                org.name.localizedCaseInsensitiveContains(searchText) ||
                org.city.localizedCaseInsensitiveContains(searchText) ||
                org.type.localizedCaseInsensitiveContains(searchText)
            return matchesType && matchesSearch
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                WASILSearchField(text: $searchText, prompt: "Search organizations")

                if availableTypes.count > 2 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(availableTypes, id: \.self) { type in
                                WASILFilterChip(
                                    title: LocalizedStringKey(type),
                                    isSelected: selectedType == type
                                ) {
                                    withAnimation(.snappy) { selectedType = type }
                                }
                            }
                        }
                    }
                }

                if filteredOrganizations.isEmpty {
                    WASILEmptyState(
                        icon: "building.2.fill",
                        title: searchText.isEmpty ? "No Organizations Yet" : "No Results Found",
                        subtitle: searchText.isEmpty
                            ? "Add your first organization to get started."
                            : "Try another search.",
                        actionTitle: searchText.isEmpty ? "New Organization" : nil
                    ) {
                        showAddOrganization = true
                    }
                    .padding(.top, 12)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredOrganizations) { organization in
                            let visitCount = visits.filter { $0.organizationID == organization.id }.count
                            let contactCount = organizationLinks.filter { $0.organizationID == organization.id }.count
                            NavigationLink {
                                OrganizationDetailView(organization: organization)
                            } label: {
                                OrganizationCardRow(
                                    organization: organization,
                                    visitCount: visitCount,
                                    contactCount: contactCount
                                )
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) {
                                    organizationToDelete = organization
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
            "Delete Organization?",
            isPresented: Binding(
                get: { organizationToDelete != nil },
                set: { if !$0 { organizationToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let org = organizationToDelete {
                    deleteOrganization(org)
                    organizationToDelete = nil
                }
            }
            Button("Cancel", role: .cancel) { organizationToDelete = nil }
        } message: {
            Text("This will permanently delete this organization and its linked visits, follow-ups, opportunities, quotations, and attachments.")
        }
    }

    private func deleteOrganization(_ organization: Organization) {
        for link in organizationLinks where link.organizationID == organization.id {
            modelContext.delete(link)
        }
        var deletedFollowUpIDs: Set<UUID> = []
        for visit in visits where visit.organizationID == organization.id {
            for followUp in followUps where followUp.visitID == visit.id {
                WASILNotifications.cancelFollowUp(id: followUp.id)
                deletedFollowUpIDs.insert(followUp.id)
                modelContext.delete(followUp)
            }
            for item in visitProducts where item.visitID == visit.id {
                modelContext.delete(item)
            }
            for attachment in attachments where attachment.ownerType == "Visit" && attachment.ownerID == visit.id {
                modelContext.delete(attachment)
            }
            modelContext.delete(visit)
        }
        for followUp in followUps where followUp.organizationID == organization.id && !deletedFollowUpIDs.contains(followUp.id) {
            WASILNotifications.cancelFollowUp(id: followUp.id)
            modelContext.delete(followUp)
        }
        for opportunity in opportunities where opportunity.organizationID == organization.id {
            modelContext.delete(opportunity)
        }
        for quotation in quotations where quotation.organizationID == organization.id {
            for lineItem in quotationLineItems where lineItem.quotationID == quotation.id {
                modelContext.delete(lineItem)
            }
            modelContext.delete(quotation)
        }
        for attachment in attachments where attachment.ownerType == "Organization" && attachment.ownerID == organization.id {
            modelContext.delete(attachment)
        }
        modelContext.delete(organization)

        do {
            try modelContext.save()
        } catch {
            print("Delete error: \(error)")
        }
    }
}

struct OrganizationCardRow: View {
    let organization: Organization
    let visitCount: Int
    let contactCount: Int

    var body: some View {
        WASILCard(padding: 14) {
            HStack(spacing: 13) {
                WASILIconTile(
                    systemImage: WASILTheme.orgTypeIcon(organization.type),
                    color: WASILTheme.info,
                    size: 44
                )

                VStack(alignment: .leading, spacing: 5) {
                    Text(organization.name)
                        .font(.system(.headline, design: .rounded, weight: .semibold))
                        .foregroundStyle(WASILTheme.inkPrimary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text(LocalizedStringKey(organization.type))
                            .font(.caption)
                            .foregroundStyle(WASILTheme.inkSecondary)

                        if !organization.city.isEmpty {
                            Text("·")
                                .foregroundStyle(WASILTheme.inkTertiary)
                            Text(organization.city)
                                .font(.caption)
                                .foregroundStyle(WASILTheme.inkSecondary)
                        }
                    }
                    .lineLimit(1)

                    HStack(spacing: 10) {
                        Label("\(visitCount)", systemImage: "calendar")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(WASILTheme.accent)
                        Label("\(contactCount)", systemImage: "person.2")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(WASILTheme.inkSecondary)
                        if organization.latitude != nil && organization.longitude != nil {
                            Label("GPS", systemImage: "mappin.and.ellipse")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(WASILTheme.success)
                        }
                    }
                }

                Spacer()

                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(WASILTheme.inkTertiary)
            }
        }
    }
}

enum OrganizationFormOptions {
    static let types = [
        "Government Hospital",
        "Private Hospital",
        "Dental Center",
        "Medical Center",
        "Dental Clinic",
        "University",
        "Government Entity",
        "Other"
    ]
}

// MARK: - Add Organization (with One-Tap GPS Capture)

struct AddOrganizationView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var locationCapture = WASILLocationCapture()

    @State private var name = ""
    @State private var type = "Government Hospital"
    @State private var city = ""
    @State private var address = ""
    @State private var latitudeText = ""
    @State private var longitudeText = ""
    @State private var phone = ""
    @State private var website = ""
    @State private var notes = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Basic Information") {
                    TextField("Organization Name", text: $name)

                    Picker("Organization Type", selection: $type) {
                        ForEach(OrganizationFormOptions.types, id: \.self) { item in
                            Text(LocalizedStringKey(item)).tag(item)
                        }
                    }
                }

                Section("Location") {
                    Button {
                        Task {
                            if let result = await locationCapture.captureCurrentLocation() {
                                latitudeText = String(format: "%.6f", result.latitude)
                                longitudeText = String(format: "%.6f", result.longitude)
                                if !result.city.isEmpty { city = result.city }
                                if !result.address.isEmpty { address = result.address }
                            }
                        }
                    } label: {
                        HStack {
                            if locationCapture.isCapturing {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "location.fill")
                            }
                            Text("Capture Current Location (GPS)")
                        }
                    }
                    .disabled(locationCapture.isCapturing)

                    if let error = locationCapture.errorMessage {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    TextField("City", text: $city)
                    TextField("Address", text: $address)
                    if !latitudeText.isEmpty || !longitudeText.isEmpty {
                        HStack {
                            TextField("Latitude (optional)", text: $latitudeText)
                                .keyboardType(.numbersAndPunctuation)
                            Divider()
                            TextField("Longitude (optional)", text: $longitudeText)
                                .keyboardType(.numbersAndPunctuation)
                        }
                        .font(.caption.monospaced())
                    }
                }

                Section("Contact Information") {
                    TextField("Phone Number", text: $phone)
                        .keyboardType(.phonePad)

                    TextField("Website", text: $website)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                }

                Section("Additional Notes") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 90)
                }
            }
            .navigationTitle("New Organization")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveOrganization() }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func saveOrganization() {
        let organization = Organization(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            type: type
        )
        organization.city = city.trimmingCharacters(in: .whitespacesAndNewlines)
        organization.address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        organization.latitude = WASILNumberParser.parse(latitudeText)
        organization.longitude = WASILNumberParser.parse(longitudeText)
        organization.phone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        organization.website = website.trimmingCharacters(in: .whitespacesAndNewlines)
        organization.notes = notes

        modelContext.insert(organization)

        do {
            try modelContext.save()
            dismiss()
        } catch {
            print("Save error: \(error)")
        }
    }
}

// MARK: - Organization Details (WhatsApp + Check-In + Timeline + Auto-Hide TabBar)

struct OrganizationDetailView: View {
    let organization: Organization
    @Environment(WASILToastCenter.self) private var toastCenter: WASILToastCenter?

    @AppStorage(WASILCheckInKeys.orgID) private var checkInOrgID = ""
    @AppStorage(WASILCheckInKeys.startTime) private var checkInStartTime: Double = 0
    @AppStorage(WASILCheckInKeys.visitType) private var checkInVisitType = "Customer Meeting"

    @Query private var organizationLinks: [OrganizationContact]
    @Query private var contacts: [Contact]
    @Query private var visits: [Visit]
    @Query private var followUps: [FollowUp]
    @Query private var opportunities: [SalesOpportunity]
    @Query private var quotations: [SalesQuotation]
    @Query private var attachments: [WASILAttachment]

    @State private var showEditOrganization = false
    @State private var showLogVisit = false
    @State private var checkOutDraft: WASILCheckInDraft?

    private var isCheckedInHere: Bool {
        checkInOrgID == organization.id.uuidString && checkInStartTime > 0
    }

    private var linkedContacts: [(OrganizationContact, Contact)] {
        organizationLinks
            .filter { $0.organizationID == organization.id }
            .compactMap { link in
                guard let contact = contacts.first(where: { $0.id == link.contactID }) else { return nil }
                return (link, contact)
            }
    }

    private var orgVisitsCount: Int { visits.filter { $0.organizationID == organization.id }.count }
    private var openFollowUpsCount: Int { followUps.filter { $0.organizationID == organization.id && $0.status != "Completed" }.count }
    private var orgDealsCount: Int { opportunities.filter { $0.organizationID == organization.id }.count }
    private var orgQuotesCount: Int { quotations.filter { $0.organizationID == organization.id }.count }
    private var orgFilesCount: Int { attachments.filter { $0.ownerType == "Organization" && $0.ownerID == organization.id }.count }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Hero Card
                WASILCard(padding: 18) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 14) {
                            WASILIconTile(
                                systemImage: WASILTheme.orgTypeIcon(organization.type),
                                color: WASILTheme.info,
                                size: 54
                            )
                            VStack(alignment: .leading, spacing: 4) {
                                Text(organization.name)
                                    .font(.system(.title3, design: .rounded, weight: .bold))
                                    .foregroundStyle(WASILTheme.inkPrimary)
                                WASILPillBadge(
                                    text: LocalizedStringKey(organization.type),
                                    color: WASILTheme.info
                                )
                            }
                            Spacer()
                        }

                        // Mini metrics strip
                        HStack(spacing: 0) {
                            miniMetric("\(orgVisitsCount)", label: "Visits")
                            Divider().frame(height: 28)
                            miniMetric("\(openFollowUpsCount)", label: "Follow-ups")
                            Divider().frame(height: 28)
                            miniMetric("\(orgDealsCount)", label: "Deals")
                            Divider().frame(height: 28)
                            miniMetric("\(orgQuotesCount)", label: "Quotes")
                        }
                        .padding(.vertical, 8)
                        .background(WASILTheme.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                        // Primary Actions (Check In / Log Visit)
                        HStack(spacing: 10) {
                            Button {
                                if isCheckedInHere {
                                    checkOutDraft = WASILCheckInDraft(
                                        organizationID: organization.id,
                                        startTime: Date(timeIntervalSince1970: checkInStartTime),
                                        endTime: Date(),
                                        visitType: checkInVisitType
                                    )
                                } else {
                                    checkInOrgID = organization.id.uuidString
                                    checkInStartTime = Date().timeIntervalSince1970
                                    checkInVisitType = "Customer Meeting"
                                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                    toastCenter?.show(String(localized: "Visit check-in started"), icon: "location.circle.fill", tint: WASILTheme.accent)
                                }
                            } label: {
                                Label(
                                    isCheckedInHere ? "Check Out" : "Check In",
                                    systemImage: isCheckedInHere ? "stop.circle.fill" : "location.circle.fill"
                                )
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: WASILIconSize.touchTarget)
                                .background(isCheckedInHere ? WASILTheme.danger : WASILTheme.accent)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(WASILPressButtonStyle())

                            Button {
                                showLogVisit = true
                            } label: {
                                Label("Log Visit", systemImage: "plus.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(WASILTheme.accent)
                                    .frame(maxWidth: .infinity, minHeight: WASILIconSize.touchTarget)
                                    .background(WASILTheme.accent.opacity(0.14))
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(WASILPressButtonStyle())
                        }

                        // Communication & Map Bar
                        if !organization.phone.isEmpty || hasLocation {
                            HStack(spacing: 10) {
                                if let telURL = WASILQuickActions.telURL(phone: organization.phone) {
                                    Link(destination: telURL) {
                                        Label("Call", systemImage: "phone.fill")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(WASILTheme.info)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 9)
                                            .background(WASILTheme.info.opacity(0.14))
                                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    }
                                }

                                if let waURL = WASILQuickActions.whatsAppURL(phone: organization.phone) {
                                    Link(destination: waURL) {
                                        Label("WhatsApp", systemImage: "message.fill")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(WASILTheme.success)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 9)
                                            .background(WASILTheme.success.opacity(0.14))
                                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    }
                                }

                                if hasLocation {
                                    Button {
                                        openInMaps()
                                    } label: {
                                        Label("Maps", systemImage: "map.fill")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(WASILTheme.accent)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 9)
                                            .background(WASILTheme.accent.opacity(0.14))
                                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }

                // Customer Timeline Link
                NavigationLink {
                    OrganizationTimelineView(organization: organization)
                } label: {
                    WASILCard(padding: 14) {
                        HStack(spacing: 12) {
                            WASILIconTile(systemImage: "clock.arrow.circlepath", color: WASILTheme.accent, size: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Customer Timeline")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(WASILTheme.inkPrimary)
                                Text("Visits, follow-ups, deals & quotations")
                                    .font(.caption)
                                    .foregroundStyle(WASILTheme.inkSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.forward")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(WASILTheme.inkTertiary)
                        }
                    }
                }
                .buttonStyle(.plain)

                // Location & Contact Details
                if hasLocation || !organization.phone.isEmpty || !organization.website.isEmpty || orgFilesCount > 0 {
                    WASILCard(padding: 16) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Details")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(WASILTheme.inkPrimary)

                            if !organization.city.isEmpty {
                                WASILDetailRow(icon: "building.columns", label: "City", value: organization.city)
                            }
                            if !organization.address.isEmpty {
                                WASILDetailRow(icon: "mappin.and.ellipse", label: "Address", value: organization.address)
                            }
                            if let lat = organization.latitude, let lng = organization.longitude {
                                WASILDetailRow(
                                    icon: "location.north.circle",
                                    label: "Coordinates",
                                    value: String(format: "%.5f, %.5f", lat, lng)
                                )
                            }
                            if !organization.phone.isEmpty {
                                WASILDetailRow(icon: "phone", label: "Phone", value: organization.phone)
                            }
                            if !organization.website.isEmpty {
                                WASILDetailRow(icon: "globe", label: "Website", value: organization.website)
                            }
                            if orgFilesCount > 0 {
                                WASILDetailRow(icon: "paperclip", label: "Attachments", value: "\(orgFilesCount)")
                            }
                        }
                    }
                }

                // Linked Contacts
                if !linkedContacts.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        WASILSectionHeader(title: "Contacts")
                        ForEach(linkedContacts, id: \.0.id) { link, contact in
                            NavigationLink {
                                ContactDetailView(contact: contact)
                            } label: {
                                WASILCard(padding: 12) {
                                    HStack(spacing: 12) {
                                        WASILMonogramAvatar(name: "\(contact.firstName) \(contact.lastName)", size: 40)
                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 6) {
                                                Text("\(contact.firstName) \(contact.lastName)")
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundStyle(WASILTheme.inkPrimary)
                                                if link.isPrimary {
                                                    WASILPillBadge(text: "Primary", color: WASILTheme.accent)
                                                }
                                            }
                                            if !link.jobTitle.isEmpty || !link.department.isEmpty {
                                                Text([link.jobTitle, link.department].filter { !$0.isEmpty }.joined(separator: " · "))
                                                    .font(.caption)
                                                    .foregroundStyle(WASILTheme.inkSecondary)
                                            }
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.forward")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(WASILTheme.inkTertiary)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Notes
                if !organization.notes.isEmpty {
                    WASILCard(padding: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Notes")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(WASILTheme.inkPrimary)
                            Text(organization.notes)
                                .font(.subheadline)
                                .foregroundStyle(WASILTheme.inkSecondary)
                        }
                    }
                }
            }
            .padding(16)
            .wasilReadableWidth()
        }
        .background(WASILTheme.canvas.ignoresSafeArea())
        .navigationTitle("Organization")
        .navigationBarTitleDisplayMode(.inline)
        .wasilHidesTabBar()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showEditOrganization = true } label: {
                    Image(systemName: "pencil")
                }
            }
        }
        .sheet(isPresented: $showEditOrganization) {
            NavigationStack { EditOrganizationView(organization: organization) }
        }
        .sheet(isPresented: $showLogVisit) {
            AddVisitView(preselectedOrganizationID: organization.id)
        }
        .sheet(item: $checkOutDraft) { draft in
            AddVisitView(
                preselectedOrganizationID: draft.organizationID,
                preselectedStartTime: draft.startTime,
                preselectedEndTime: draft.endTime,
                preselectedVisitType: draft.visitType
            ) {
                checkInOrgID = ""
                checkInStartTime = 0
            }
        }
    }

    private var hasLocation: Bool {
        (organization.latitude != nil && organization.longitude != nil) ||
        !organization.address.isEmpty || !organization.city.isEmpty
    }

    private func miniMetric(_ value: String, label: LocalizedStringKey) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(WASILTheme.inkPrimary)
            Text(label)
                .font(.caption2)
                .foregroundStyle(WASILTheme.inkSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private func openInMaps() {
        let destination: String
        if let lat = organization.latitude, let lng = organization.longitude {
            destination = "\(lat),\(lng)"
        } else {
            destination = [organization.name, organization.address, organization.city]
                .filter { !$0.isEmpty }
                .joined(separator: ", ")
        }
        var components = URLComponents(string: "https://www.google.com/maps/dir/")!
        components.queryItems = [
            URLQueryItem(name: "api", value: "1"),
            URLQueryItem(name: "destination", value: destination),
            URLQueryItem(name: "travelmode", value: "driving")
        ]
        if let url = components.url {
            UIApplication.shared.open(url)
        }
    }
}

struct EditOrganizationView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let organization: Organization

    @State private var locationCapture = WASILLocationCapture()
    @State private var name: String
    @State private var type: String
    @State private var city: String
    @State private var address: String
    @State private var latitudeText: String
    @State private var longitudeText: String
    @State private var phone: String
    @State private var website: String
    @State private var notes: String

    init(organization: Organization) {
        self.organization = organization
        _name = State(initialValue: organization.name)
        _type = State(initialValue: organization.type)
        _city = State(initialValue: organization.city)
        _address = State(initialValue: organization.address)
        _latitudeText = State(initialValue: organization.latitude.map { String(format: "%.6f", $0) } ?? "")
        _longitudeText = State(initialValue: organization.longitude.map { String(format: "%.6f", $0) } ?? "")
        _phone = State(initialValue: organization.phone)
        _website = State(initialValue: organization.website)
        _notes = State(initialValue: organization.notes)
    }

    var body: some View {
        Form {
            Section("Basic Information") {
                TextField("Organization Name", text: $name)
                Picker("Organization Type", selection: $type) {
                    ForEach(OrganizationFormOptions.types, id: \.self) { Text(LocalizedStringKey($0)).tag($0) }
                }
            }
            Section("Location") {
                Button {
                    Task {
                        if let result = await locationCapture.captureCurrentLocation() {
                            latitudeText = String(format: "%.6f", result.latitude)
                            longitudeText = String(format: "%.6f", result.longitude)
                            if !result.city.isEmpty { city = result.city }
                            if !result.address.isEmpty { address = result.address }
                        }
                    }
                } label: {
                    HStack {
                        if locationCapture.isCapturing {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "location.fill")
                        }
                        Text("Capture Current Location (GPS)")
                    }
                }
                .disabled(locationCapture.isCapturing)

                if let error = locationCapture.errorMessage {
                    Text(error).font(.caption).foregroundStyle(.red)
                }

                TextField("City", text: $city)
                TextField("Address", text: $address)
                HStack {
                    TextField("Latitude (optional)", text: $latitudeText)
                        .keyboardType(.numbersAndPunctuation)
                    Divider()
                    TextField("Longitude (optional)", text: $longitudeText)
                        .keyboardType(.numbersAndPunctuation)
                }
                .font(.caption.monospaced())
            }
            Section("Contact Information") {
                TextField("Phone", text: $phone).keyboardType(.phonePad)
                TextField("Website", text: $website).keyboardType(.URL).textInputAutocapitalization(.never)
            }
            Section("Notes") { TextEditor(text: $notes).frame(minHeight: 90) }
        }
        .navigationTitle("Edit Organization")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    organization.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    organization.type = type
                    organization.city = city.trimmingCharacters(in: .whitespacesAndNewlines)
                    organization.address = address.trimmingCharacters(in: .whitespacesAndNewlines)
                    organization.latitude = WASILNumberParser.parse(latitudeText)
                    organization.longitude = WASILNumberParser.parse(longitudeText)
                    organization.phone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
                    organization.website = website.trimmingCharacters(in: .whitespacesAndNewlines)
                    organization.notes = notes
                    do { try modelContext.save(); dismiss() } catch { print("Organization update error: \(error)") }
                }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }
}

// MARK: - Add Visit (Supports Check-In Pre-fill)

struct AddVisitView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Organization.name) private var organizations: [Organization]
    @Query(sort: \Contact.firstName) private var contacts: [Contact]
    @Query private var organizationLinks: [OrganizationContact]

    @State private var selectedOrganizationID: String
    @State private var selectedContactID = ""
    @State private var visitDate: Date
    @State private var endTime: Date
    @State private var visitType: String
    @State private var notes = ""
    @State private var outcome = ""
    @State private var nextStep = ""
    @State private var followUpDate: Date
    @State private var hasFollowUp = false

    private let onSaved: (() -> Void)?

    init(
        preselectedOrganizationID: UUID? = nil,
        preselectedStartTime: Date? = nil,
        preselectedEndTime: Date? = nil,
        preselectedVisitType: String = "Customer Meeting",
        onSaved: (() -> Void)? = nil
    ) {
        let start = preselectedStartTime ?? Date()
        let end = preselectedEndTime ?? start.addingTimeInterval(1800)
        _selectedOrganizationID = State(initialValue: preselectedOrganizationID?.uuidString ?? "")
        _visitDate = State(initialValue: start)
        _endTime = State(initialValue: max(start, end))
        _visitType = State(initialValue: preselectedVisitType)
        let defaultFollowUp = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        let nineAM = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: defaultFollowUp) ?? defaultFollowUp
        _followUpDate = State(initialValue: nineAM)
        self.onSaved = onSaved
    }

    static let visitTypes = [
        "Customer Meeting",
        "Product Presentation",
        "Follow-up",
        "Sales Discussion",
        "Negotiation",
        "Order Discussion",
        "Technical Support",
        "Introduction Visit",
        "Other"
    ]

    private var selectedOrganization: Organization? {
        organizations.first { $0.id.uuidString == selectedOrganizationID }
    }

    private var availableContacts: [Contact] {
        guard let organization = selectedOrganization else { return [] }
        let linkedContactIDs = Set(
            organizationLinks.filter { $0.organizationID == organization.id }.map(\.contactID)
        )
        return contacts.filter { linkedContactIDs.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Customer Information") {
                    Picker("Organization", selection: $selectedOrganizationID) {
                        Text("Select Organization").tag("")
                        ForEach(organizations) { organization in
                            Text(organization.name).tag(organization.id.uuidString)
                        }
                    }
                    .onChange(of: selectedOrganizationID) {
                        selectedContactID = ""
                    }

                    Picker("Contact Person", selection: $selectedContactID) {
                        Text("No Contact Selected").tag("")
                        ForEach(availableContacts) { contact in
                            Text("\(contact.firstName) \(contact.lastName)").tag(contact.id.uuidString)
                        }
                    }
                    .disabled(selectedOrganization == nil)

                    if selectedOrganization != nil && availableContacts.isEmpty {
                        Text("No contacts linked to this organization.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Visit Details") {
                    DatePicker("Start Date & Time", selection: $visitDate, displayedComponents: [.date, .hourAndMinute])
                    DatePicker("End Date & Time", selection: $endTime, displayedComponents: [.date, .hourAndMinute])
                    Picker("Visit Type", selection: $visitType) {
                        ForEach(Self.visitTypes, id: \.self) { type in
                            Text(LocalizedStringKey(type)).tag(type)
                        }
                    }

                    if endTime < visitDate {
                        Text("End time cannot be earlier than start time.")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                Section("Visit Notes") {
                    TextEditor(text: $notes).frame(minHeight: 100)
                }

                Section("Visit Outcome") {
                    TextEditor(text: $outcome).frame(minHeight: 85)
                }

                Section("Next Step") {
                    TextField("What needs to happen next?", text: $nextStep, axis: .vertical)
                        .lineLimit(2...4)

                    Toggle("Schedule Follow-up", isOn: $hasFollowUp)

                    if hasFollowUp {
                        DatePicker("Follow-up Date & Time", selection: $followUpDate, displayedComponents: [.date, .hourAndMinute])
                    }
                }
            }
            .navigationTitle("New Visit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveVisit() }
                        .disabled(selectedOrganizationID.isEmpty || endTime < visitDate)
                }
            }
        }
    }

    private func saveVisit() {
        guard let organizationID = UUID(uuidString: selectedOrganizationID) else { return }
        let contactID = UUID(uuidString: selectedContactID)

        let visit = Visit(
            organizationID: organizationID,
            contactID: contactID,
            startTime: visitDate,
            visitType: visitType
        )
        visit.endTime = endTime
        visit.notes = notes
        visit.outcome = outcome
        visit.nextStep = nextStep
        visit.followUpDate = hasFollowUp ? followUpDate : nil

        modelContext.insert(visit)

        var followUpToSchedule: FollowUp? = nil
        if hasFollowUp {
            let followUpTitle = nextStep.trimmingCharacters(in: .whitespacesAndNewlines)
            let followUp = FollowUp(
                organizationID: organizationID,
                title: followUpTitle.isEmpty ? String(localized: "Follow up after visit") : followUpTitle,
                dueDate: followUpDate
            )
            followUp.contactID = contactID
            followUp.visitID = visit.id
            modelContext.insert(followUp)
            followUpToSchedule = followUp
        }

        do {
            try modelContext.save()
            if let scheduled = followUpToSchedule {
                Task {
                    let allowed = await WASILNotifications.requestPermission()
                    if allowed {
                        await WASILNotifications.scheduleFollowUp(id: scheduled.id, title: scheduled.title, date: scheduled.dueDate)
                    }
                }
            }
            onSaved?()
            dismiss()
        } catch {
            print("Visit save error: \(error)")
        }
    }
}

// MARK: - Settings View (Streamlined: Company PDF Branding + Targets + Face ID + iCloud Sync + Backup)

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("wasilLanguage") private var appLanguage = "en"
    @AppStorage("wasilAppearance") private var appearanceRaw = WASILAppearance.dark.rawValue
    @AppStorage("wasilAppLockEnabled") private var appLockEnabled = false
    @AppStorage("wasilICloudSyncEnabled") private var iCloudSyncEnabled = false

    @State private var showEditTargets = false

    var body: some View {
        NavigationStack {
            List {
                Section("Appearance") {
                    Picker("Theme", selection: $appearanceRaw) {
                        ForEach(WASILAppearance.allCases) { mode in
                            Text(mode.titleKey).tag(mode.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Language") {
                    Picker("App language", selection: $appLanguage) {
                        Text("English").tag("en")
                        Text("العربية").tag("ar")
                    }
                    .pickerStyle(.segmented)
                }

                Section("Business Profile & Goals") {
                    NavigationLink {
                        WASILQuoteTemplateSettingsView()
                    } label: {
                        Label("Company Quotation Form (Template)", systemImage: "doc.badge.gearshape.fill")
                    }

                    NavigationLink {
                        CompanyProfileSettingsView()
                    } label: {
                        Label("Company Profile (PDF Branding)", systemImage: "building.columns.fill")
                    }

                    Button {
                        showEditTargets = true
                    } label: {
                        Label("Monthly Targets", systemImage: "target")
                    }
                }

                Section("Security") {
                    Toggle(isOn: $appLockEnabled) {
                        Label("App Lock (Face ID / Passcode)", systemImage: "faceid")
                    }
                    Text("Requires Face ID or device passcode whenever WASIL opens or returns from the background.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Data & Sync") {
                    NavigationLink {
                        WASILDataSettingsView()
                    } label: {
                        Label("Full backup and restore", systemImage: "externaldrive.fill")
                    }

                    Toggle(isOn: $iCloudSyncEnabled) {
                        Label("iCloud Sync", systemImage: "icloud.fill")
                    }

                    HStack {
                        Text("Sync Status")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(WASILSyncRuntime.isCloudKitActive ? "iCloud Active" : "Local Storage")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(WASILSyncRuntime.isCloudKitActive ? WASILTheme.success : WASILTheme.inkSecondary)
                    }

                    Text("Syncs your WASIL records privately across your Apple devices using your iCloud account. Restart WASIL after changing this setting.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("About") {
                    LabeledContent("Application", value: "WASIL | واصل")
                    LabeledContent("Version", value: "1.0")
                    if let privacyURL = URL(string: "https://aalmuhaya.com/wasil/privacy") {
                        Link(destination: privacyURL) {
                            Label("Privacy Policy", systemImage: "hand.raised")
                        }
                    }
                    if let url = URL(string: "https://aalmuhaya.com") {
                        Link(destination: url) {
                            Label("Website & Support", systemImage: "safari")
                        }
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showEditTargets) {
                EditTargetsSheet()
            }
        }
        .tint(WASILTheme.accent)
        .preferredColorScheme((WASILAppearance(rawValue: appearanceRaw) ?? .dark).colorScheme)
        .environment(\.locale, Locale(identifier: appLanguage))
        .environment(\.layoutDirection, appLanguage == "ar" ? .rightToLeft : .leftToRight)
    }
}

// MARK: - Company Profile Settings (for Branded Quotation & Report PDFs)

struct CompanyProfileSettingsView: View {
    @AppStorage(WASILCompanyProfile.nameKey) private var companyName = ""
    @AppStorage(WASILCompanyProfile.vatKey) private var vatNumber = ""
    @AppStorage(WASILCompanyProfile.phoneKey) private var phone = ""
    @AppStorage(WASILCompanyProfile.emailKey) private var email = ""
    @AppStorage(WASILCompanyProfile.addressKey) private var address = ""

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var logoImage: UIImage? = WASILCompanyProfile.loadLogo()

    var body: some View {
        Form {
            Section("Company Logo") {
                HStack(spacing: 16) {
                    if let logoImage {
                        Image(uiImage: logoImage)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 64, height: 64)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else {
                        WASILIconTile(systemImage: "photo.badge.plus", color: WASILTheme.accent, size: 64)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            Label(logoImage == nil ? "Choose Logo" : "Change Logo", systemImage: "photo")
                                .font(.subheadline.weight(.semibold))
                        }
                        if logoImage != nil {
                            Button(role: .destructive) {
                                WASILCompanyProfile.clearLogo()
                                logoImage = nil
                            } label: {
                                Text("Remove Logo")
                                    .font(.caption)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Header Details") {
                TextField("Company / Brand Name", text: $companyName)
                TextField("VAT Registration Number", text: $vatNumber)
                    .keyboardType(.numberPad)
                TextField("Phone Number", text: $phone)
                    .keyboardType(.phonePad)
                TextField("Email Address", text: $email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                TextField("Business Address", text: $address, axis: .vertical)
                    .lineLimit(2...3)
            }

            Section("Official Quotation Template") {
                NavigationLink {
                    WASILQuoteTemplateSettingsView()
                } label: {
                    Label("Upload & Calibrate Company Form", systemImage: "doc.badge.gearshape.fill")
                }
            }

            Section {
                Text("These details and your logo appear automatically at the top of every exported quotation and activity report PDF.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Company Profile")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    WASILCompanyProfile.saveLogo(image)
                    logoImage = image
                }
            }
        }
    }
}

#Preview {
    ContentView()
}
