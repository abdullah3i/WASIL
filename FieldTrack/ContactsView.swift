import SwiftUI
import SwiftData
import Contacts
import UniformTypeIdentifiers

// MARK: - Contacts Standalone Wrapper

struct ContactsView: View {
    @State private var showAddContact = false
    var body: some View {
        NavigationStack {
            ContactsContentView(showAddContact: $showAddContact)
                .navigationTitle("Contacts")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showAddContact = true } label: { Image(systemName: "plus") }
                    }
                }
                .sheet(isPresented: $showAddContact) { AddContactView() }
        }
    }
}

// MARK: - Contacts Content (Embedded in Clients Hub)

struct ContactsContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Binding var showAddContact: Bool

    @Query(sort: \Contact.firstName, order: .forward) private var contacts: [Contact]
    @Query private var organizations: [Organization]
    @Query private var organizationLinks: [OrganizationContact]
    @Query private var visits: [Visit]
    @Query private var followUps: [FollowUp]
    @Query private var opportunities: [SalesOpportunity]
    @Query private var quotations: [SalesQuotation]

    @State private var searchText = ""
    @State private var contactToDelete: Contact?

    private var filteredContacts: [Contact] {
        guard !searchText.isEmpty else { return contacts }
        return contacts.filter {
            "\($0.firstName) \($0.lastName)".localizedCaseInsensitiveContains(searchText) ||
            $0.phone.localizedCaseInsensitiveContains(searchText) ||
            $0.email.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                WASILSearchField(text: $searchText, prompt: "Search contacts")

                if filteredContacts.isEmpty {
                    WASILEmptyState(
                        icon: "person.2.fill",
                        title: searchText.isEmpty ? "No Contacts Yet" : "No Results Found",
                        subtitle: searchText.isEmpty
                            ? "Add your first professional contact."
                            : "Try another search.",
                        actionTitle: searchText.isEmpty ? "Add Contact" : nil
                    ) {
                        showAddContact = true
                    }
                    .padding(.top, 12)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredContacts) { contact in
                            let primaryLink = organizationLinks.first { $0.contactID == contact.id && $0.isPrimary }
                                ?? organizationLinks.first { $0.contactID == contact.id }
                            let orgName = primaryLink.flatMap { link in organizations.first { $0.id == link.organizationID }?.name }

                            NavigationLink {
                                ContactDetailView(contact: contact)
                            } label: {
                                ContactRow(
                                    contact: contact,
                                    organizationName: orgName,
                                    jobTitle: primaryLink?.jobTitle ?? ""
                                )
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) {
                                    contactToDelete = contact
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
            "Delete Contact?",
            isPresented: Binding(
                get: { contactToDelete != nil },
                set: { if !$0 { contactToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let contact = contactToDelete {
                    deleteContact(contact)
                    contactToDelete = nil
                }
            }
            Button("Cancel", role: .cancel) { contactToDelete = nil }
        } message: {
            Text("This contact will be permanently deleted.")
        }
    }

    private func deleteContact(_ contact: Contact) {
        for link in organizationLinks where link.contactID == contact.id {
            modelContext.delete(link)
        }
        for visit in visits where visit.contactID == contact.id {
            visit.contactID = nil
        }
        for followUp in followUps where followUp.contactID == contact.id {
            followUp.contactID = nil
        }
        for opportunity in opportunities where opportunity.contactID == contact.id {
            opportunity.contactID = nil
        }
        for quotation in quotations where quotation.contactID == contact.id {
            quotation.contactID = nil
        }
        modelContext.delete(contact)

        do {
            try modelContext.save()
        } catch {
            print("Contact deletion error: \(error)")
        }
    }
}

// MARK: - Contact Row Card

struct ContactRow: View {
    let contact: Contact
    var organizationName: String? = nil
    var jobTitle: String = ""

    private var fullName: String {
        "\(contact.firstName) \(contact.lastName)".trimmingCharacters(in: .whitespaces)
    }

    var body: some View {
        WASILCard(padding: 14) {
            HStack(spacing: 13) {
                WASILMonogramAvatar(name: fullName, color: WASILTheme.indigo, size: 44)

                VStack(alignment: .leading, spacing: 4) {
                    Text(fullName)
                        .font(.system(.headline, design: .rounded, weight: .semibold))
                        .foregroundStyle(WASILTheme.inkPrimary)
                        .lineLimit(1)

                    if let organizationName, !organizationName.isEmpty {
                        Text(jobTitle.isEmpty ? organizationName : "\(jobTitle) · \(organizationName)")
                            .font(.caption)
                            .foregroundStyle(WASILTheme.accent)
                            .lineLimit(1)
                    }

                    if !contact.phone.isEmpty {
                        Text(contact.phone)
                            .font(.caption)
                            .foregroundStyle(WASILTheme.inkSecondary)
                            .lineLimit(1)
                    } else if !contact.email.isEmpty {
                        Text(contact.email)
                            .font(.caption)
                            .foregroundStyle(WASILTheme.inkSecondary)
                            .lineLimit(1)
                    } else {
                        Text("No phone number")
                            .font(.caption)
                            .foregroundStyle(WASILTheme.inkTertiary)
                    }
                }

                Spacer()

                if !contact.phone.isEmpty {
                    HStack(spacing: WASILSpacing.sm) {
                        if let waURL = WASILQuickActions.whatsAppURL(phone: contact.phone) {
                            Link(destination: waURL) {
                                Image(systemName: "message.fill")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(WASILTheme.success)
                                    .frame(width: 34, height: 34)
                                    .background(WASILTheme.success.opacity(0.14))
                                    .clipShape(Circle())
                                    .frame(minWidth: WASILIconSize.touchTarget, minHeight: WASILIconSize.touchTarget)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(WASILPressButtonStyle(pressedScale: 0.92))
                            .accessibilityLabel("WhatsApp")
                        }
                        if let telURL = WASILQuickActions.telURL(phone: contact.phone) {
                            Link(destination: telURL) {
                                Image(systemName: "phone.fill")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(WASILTheme.info)
                                    .frame(width: 34, height: 34)
                                    .background(WASILTheme.info.opacity(0.14))
                                    .clipShape(Circle())
                                    .frame(minWidth: WASILIconSize.touchTarget, minHeight: WASILIconSize.touchTarget)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(WASILPressButtonStyle(pressedScale: 0.92))
                            .accessibilityLabel("Call")
                        }
                    }
                } else {
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(WASILTheme.inkTertiary)
                        .accessibilityHidden(true)
                }
            }
        }
    }
}

// MARK: - Add Contact

struct AddContactView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \Organization.name) private var organizations: [Organization]

    @State private var firstName = ""
    @State private var lastName = ""
    @State private var phone = ""
    @State private var email = ""
    @State private var notes = ""

    @State private var selectedOrganizationIDs: Set<UUID> = []
    @State private var showOrganizationPicker = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Personal Information") {
                    TextField("First Name", text: $firstName)
                        .textInputAutocapitalization(.words)
                    TextField("Last Name", text: $lastName)
                        .textInputAutocapitalization(.words)
                }

                Section("Contact Information") {
                    TextField("Phone Number", text: $phone)
                        .keyboardType(.phonePad)
                    TextField("Email Address", text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                }

                Section("Associated Organizations") {
                    Button {
                        showOrganizationPicker = true
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Choose Organizations")
                                    .foregroundStyle(.primary)
                                Text("\(selectedOrganizationIDs.count) \(String(localized: "selected"))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.forward")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    ForEach(organizations.filter { selectedOrganizationIDs.contains($0.id) }) { organization in
                        HStack {
                            Image(systemName: "building.2")
                                .foregroundStyle(WASILTheme.accent)
                            Text(organization.name)
                            Spacer()
                            Button {
                                selectedOrganizationIDs.remove(organization.id)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Section("Professional Notes") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 100)
                }
            }
            .navigationTitle("Add Contact")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveContact() }
                        .disabled(firstName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .sheet(isPresented: $showOrganizationPicker) {
                OrganizationPickerView(organizations: organizations, selectedIDs: $selectedOrganizationIDs)
            }
        }
    }

    private func saveContact() {
        let contact = Contact(
            firstName: firstName.trimmingCharacters(in: .whitespacesAndNewlines),
            lastName: lastName.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        contact.phone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        contact.email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        contact.notes = notes

        modelContext.insert(contact)

        for organizationID in selectedOrganizationIDs {
            modelContext.insert(OrganizationContact(organizationID: organizationID, contactID: contact.id))
        }

        do {
            try modelContext.save()
            dismiss()
        } catch {
            print("Contact save error: \(error)")
        }
    }
}

// MARK: - Contact Details

struct ContactDetailView: View {
    let contact: Contact

    @Environment(\.modelContext) private var modelContext
    @Query private var organizations: [Organization]
    @Query private var organizationLinks: [OrganizationContact]

    @State private var showAddAssociation = false
    @State private var showEditContact = false
    @State private var editingAssociation: OrganizationContact?

    private var fullName: String {
        "\(contact.firstName) \(contact.lastName)".trimmingCharacters(in: .whitespaces)
    }

    private var linkedOrganizations: [OrganizationContact] {
        organizationLinks.filter { $0.contactID == contact.id }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Hero Profile Card
                WASILCard(padding: 18) {
                    VStack(spacing: 14) {
                        WASILMonogramAvatar(name: fullName, color: WASILTheme.indigo, size: 68)

                        VStack(spacing: 4) {
                            Text(fullName)
                                .font(.system(.title3, design: .rounded, weight: .bold))
                                .foregroundStyle(WASILTheme.inkPrimary)
                            if let firstLink = linkedOrganizations.first, !firstLink.jobTitle.isEmpty {
                                Text(firstLink.jobTitle)
                                    .font(.subheadline)
                                    .foregroundStyle(WASILTheme.inkSecondary)
                            }
                        }

                        if !contact.phone.isEmpty || !contact.email.isEmpty {
                            HStack(spacing: 8) {
                                if let telURL = WASILQuickActions.telURL(phone: contact.phone) {
                                    Link(destination: telURL) {
                                        Label("Call", systemImage: "phone.fill")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.white)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 10)
                                            .background(WASILTheme.info)
                                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                }
                                if let waURL = WASILQuickActions.whatsAppURL(phone: contact.phone) {
                                    Link(destination: waURL) {
                                        Label("WhatsApp", systemImage: "message.fill")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.white)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 10)
                                            .background(WASILTheme.success)
                                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                }
                                if !contact.email.isEmpty,
                                   let mailURL = URL(string: "mailto:\(contact.email)") {
                                    Link(destination: mailURL) {
                                        Label("Email", systemImage: "envelope.fill")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.white)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 10)
                                            .background(WASILTheme.indigo)
                                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }

                // Contact Information
                if !contact.phone.isEmpty || !contact.email.isEmpty {
                    WASILCard(padding: 16) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Contact Information")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(WASILTheme.inkPrimary)
                            if !contact.phone.isEmpty {
                                WASILDetailRow(icon: "phone", label: "Phone", value: contact.phone)
                            }
                            if !contact.email.isEmpty {
                                WASILDetailRow(icon: "envelope", label: "Email", value: contact.email)
                            }
                        }
                    }
                }

                // Associated Organizations
                WASILCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Associated Organizations")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(WASILTheme.inkPrimary)
                            Spacer()
                            Button {
                                showAddAssociation = true
                            } label: {
                                Label("Link", systemImage: "plus.circle.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(WASILTheme.accent)
                            }
                            .buttonStyle(.plain)
                        }

                        if linkedOrganizations.isEmpty {
                            Text("No organizations linked yet.")
                                .font(.subheadline)
                                .foregroundStyle(WASILTheme.inkSecondary)
                        } else {
                            VStack(spacing: 10) {
                                ForEach(linkedOrganizations) { link in
                                    let orgName = organizations.first { $0.id == link.organizationID }?.name ?? String(localized: "Unknown Organization")
                                    HStack(alignment: .top, spacing: 10) {
                                        WASILIconTile(systemImage: "building.2.fill", color: WASILTheme.info, size: 36)
                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack(spacing: 6) {
                                                Text(orgName)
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
                                            } else {
                                                Text("Job details not added")
                                                    .font(.caption)
                                                    .foregroundStyle(WASILTheme.inkTertiary)
                                            }
                                        }
                                        Spacer()
                                        Menu {
                                            Button {
                                                editingAssociation = link
                                            } label: {
                                                Label("Edit", systemImage: "pencil")
                                            }
                                            Button(role: .destructive) {
                                                modelContext.delete(link)
                                                try? modelContext.save()
                                            } label: {
                                                Label("Unlink", systemImage: "link.badge.minus")
                                            }
                                        } label: {
                                            Image(systemName: "ellipsis")
                                                .foregroundStyle(WASILTheme.inkSecondary)
                                                .padding(8)
                                        }
                                    }
                                    .padding(12)
                                    .background(WASILTheme.surfaceElevated)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        editingAssociation = link
                                    }
                                }
                            }
                        }
                    }
                }

                // Notes
                if !contact.notes.isEmpty {
                    WASILCard(padding: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Professional Notes")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(WASILTheme.inkPrimary)
                            Text(contact.notes)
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
        .navigationTitle("Contact Profile")
        .navigationBarTitleDisplayMode(.inline)
        .wasilHidesTabBar()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showEditContact = true } label: { Image(systemName: "pencil") }
            }
        }
        .sheet(isPresented: $showEditContact) {
            NavigationStack { EditContactView(contact: contact) }
        }
        .sheet(isPresented: $showAddAssociation) {
            AddAssociationView(
                contactID: contact.id,
                existingOrganizationIDs: Set(linkedOrganizations.map(\.organizationID))
            )
        }
        .sheet(item: $editingAssociation) { link in
            EditAssociationView(link: link)
        }
    }
}

// MARK: - Add Organization Association

struct AddAssociationView: View {
    let contactID: UUID
    let existingOrganizationIDs: Set<UUID>

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \Organization.name) private var organizations: [Organization]

    @State private var selectedOrganizationID = ""
    @State private var jobTitle = ""
    @State private var department = ""

    private var availableOrganizations: [Organization] {
        organizations.filter { !existingOrganizationIDs.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Organization") {
                    if availableOrganizations.isEmpty {
                        Text("No additional organizations available.")
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Select Organization", selection: $selectedOrganizationID) {
                            Text("Choose an organization").tag("")
                            ForEach(availableOrganizations) { organization in
                                Text(organization.name).tag(organization.id.uuidString)
                            }
                        }
                    }
                }

                Section("Professional Information") {
                    TextField("Job Title", text: $jobTitle)
                    TextField("Department", text: $department)
                }
            }
            .navigationTitle("Link Organization")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveAssociation() }
                        .disabled(selectedOrganizationID.isEmpty)
                }
            }
        }
    }

    private func saveAssociation() {
        guard let organizationID = UUID(uuidString: selectedOrganizationID) else { return }
        let link = OrganizationContact(
            organizationID: organizationID,
            contactID: contactID,
            jobTitle: jobTitle.trimmingCharacters(in: .whitespacesAndNewlines),
            department: department.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        modelContext.insert(link)
        do {
            try modelContext.save()
            dismiss()
        } catch {
            print("Association save error: \(error)")
        }
    }
}

struct OrganizationPickerView: View {
    let organizations: [Organization]
    @Binding var selectedIDs: Set<UUID>

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    private var filteredOrganizations: [Organization] {
        guard !searchText.isEmpty else { return organizations }
        return organizations.filter {
            $0.name.localizedCaseInsensitiveContains(searchText) ||
            $0.city.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(filteredOrganizations) { organization in
                    Button {
                        if selectedIDs.contains(organization.id) {
                            selectedIDs.remove(organization.id)
                        } else {
                            selectedIDs.insert(organization.id)
                        }
                    } label: {
                        HStack {
                            Image(systemName: "building.2")
                                .foregroundStyle(WASILTheme.accent)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(organization.name).foregroundStyle(.primary)
                                Text(LocalizedStringKey(organization.type)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: selectedIDs.contains(organization.id) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selectedIDs.contains(organization.id) ? WASILTheme.accent : .secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .searchable(text: $searchText, prompt: "Search organizations")
            .navigationTitle("Select Organizations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct EditAssociationView: View {
    let link: OrganizationContact

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var organizations: [Organization]

    @State private var jobTitle: String
    @State private var department: String
    @State private var isPrimary: Bool

    init(link: OrganizationContact) {
        self.link = link
        _jobTitle = State(initialValue: link.jobTitle)
        _department = State(initialValue: link.department)
        _isPrimary = State(initialValue: link.isPrimary)
    }

    private var organizationName: String {
        organizations.first { $0.id == link.organizationID }?.name ?? String(localized: "Unknown Organization")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Organization") {
                    LabeledContent("Name", value: organizationName)
                }
                Section("Professional Information") {
                    TextField("Job Title", text: $jobTitle)
                    TextField("Department", text: $department)
                }
                Section("Contact Role") {
                    Toggle("Primary Contact", isOn: $isPrimary)
                    Text("Mark this person as the primary contact for this organization.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Edit Association")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        link.jobTitle = jobTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                        link.department = department.trimmingCharacters(in: .whitespacesAndNewlines)
                        link.isPrimary = isPrimary
                        do { try modelContext.save(); dismiss() } catch { print("Association update error: \(error)") }
                    }
                }
            }
        }
    }
}

struct EditContactView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let contact: Contact
    @State private var firstName: String
    @State private var lastName: String
    @State private var phone: String
    @State private var email: String
    @State private var notes: String

    init(contact: Contact) {
        self.contact = contact
        _firstName = State(initialValue: contact.firstName)
        _lastName = State(initialValue: contact.lastName)
        _phone = State(initialValue: contact.phone)
        _email = State(initialValue: contact.email)
        _notes = State(initialValue: contact.notes)
    }

    var body: some View {
        Form {
            Section("Personal Information") {
                TextField("First Name", text: $firstName)
                TextField("Last Name", text: $lastName)
            }
            Section("Contact Information") {
                TextField("Phone", text: $phone).keyboardType(.phonePad)
                TextField("Email", text: $email).keyboardType(.emailAddress).textInputAutocapitalization(.never)
            }
            Section("Professional Notes") { TextEditor(text: $notes).frame(minHeight: 100) }
        }
        .navigationTitle("Edit Contact")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    contact.firstName = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
                    contact.lastName = lastName.trimmingCharacters(in: .whitespacesAndNewlines)
                    contact.phone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
                    contact.email = email.trimmingCharacters(in: .whitespacesAndNewlines)
                    contact.notes = notes
                    do { try modelContext.save(); dismiss() } catch { print("Contact update error: \(error)") }
                }.disabled(firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }
}
