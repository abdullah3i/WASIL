
import SwiftUI
import SwiftData

struct EditVisitView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let visit: Visit

    @Query(sort: \Organization.name)
    private var organizations: [Organization]

    @Query(sort: \Contact.firstName)
    private var contacts: [Contact]

    @Query
    private var organizationLinks: [OrganizationContact]

    @Query
    private var allFollowUps: [FollowUp]

    @State private var selectedOrganizationID = ""
    @State private var selectedContactID = ""

    @State private var visitDate = Date()
    @State private var endTime = Date()

    @State private var visitType = "Customer Meeting"
    @State private var notes = ""
    @State private var outcome = ""
    @State private var nextStep = ""

    @State private var hasFollowUp = false
    @State private var followUpDate = Date()

    private let visitTypes = [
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

    init(visit: Visit) {
        self.visit = visit

        _selectedOrganizationID = State(
            initialValue: visit.organizationID.uuidString
        )

        _selectedContactID = State(
            initialValue: visit.contactID?.uuidString ?? ""
        )

        _visitDate = State(initialValue: visit.startTime)

        _endTime = State(
            initialValue: visit.endTime ?? visit.startTime
        )

        _visitType = State(initialValue: visit.visitType)
        _notes = State(initialValue: visit.notes)
        _outcome = State(initialValue: visit.outcome)
        _nextStep = State(initialValue: visit.nextStep)

        _hasFollowUp = State(initialValue: visit.followUpDate != nil)

        _followUpDate = State(
            initialValue: visit.followUpDate ?? Date()
        )
    }

    private var selectedOrganization: Organization? {
        organizations.first {
            $0.id.uuidString == selectedOrganizationID
        }
    }

    private var availableContacts: [Contact] {
        guard let organization = selectedOrganization else {
            return []
        }

        let linkedContactIDs = organizationLinks
            .filter { $0.organizationID == organization.id }
            .map { $0.contactID }

        return contacts.filter {
            linkedContactIDs.contains($0.id)
        }
    }

    var body: some View {
        Form {
            Section("Customer Information") {
                Picker("Organization", selection: $selectedOrganizationID) {
                    Text("Select Organization").tag("")

                    ForEach(organizations) { organization in
                        Text(organization.name)
                            .tag(organization.id.uuidString)
                    }
                }
                .onChange(of: selectedOrganizationID) {
                    selectedContactID = ""
                }

                Picker("Contact Person", selection: $selectedContactID) {
                    Text("No Contact Selected").tag("")

                    ForEach(availableContacts) { contact in
                        Text("\(contact.firstName) \(contact.lastName)")
                            .tag(contact.id.uuidString)
                    }
                }
                .disabled(selectedOrganization == nil)
            }

            Section("Visit Details") {
                DatePicker(
                    "Start Date & Time",
                    selection: $visitDate,
                    displayedComponents: [.date, .hourAndMinute]
                )

                DatePicker(
                    "End Date & Time",
                    selection: $endTime,
                    displayedComponents: [.date, .hourAndMinute]
                )

                Picker("Visit Type", selection: $visitType) {
                    ForEach(visitTypes, id: \.self) { type in
                        Text(LocalizedStringKey(type)).tag(type)
                    }
                }

                if endTime < visitDate {
                    Text("End time cannot be earlier than start time.")
                        .foregroundStyle(.red)
                }
            }

            Section("Visit Notes") {
                TextEditor(text: $notes)
                    .frame(minHeight: 100)
            }

            Section("Visit Outcome") {
                TextEditor(text: $outcome)
                    .frame(minHeight: 90)
            }

            Section("Next Step") {
                TextField(
                    "What needs to happen next?",
                    text: $nextStep,
                    axis: .vertical
                )
                .lineLimit(2...4)
            }

            Section("Follow-up") {
                Toggle("Schedule Follow-up", isOn: $hasFollowUp)

                if hasFollowUp {
                    DatePicker(
                        "Follow-up Date & Time",
                        selection: $followUpDate,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                }
            }
        }
        .navigationTitle("Edit Visit")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    dismiss()
                }
            }

            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    saveChanges()
                }
                .disabled(
                    selectedOrganizationID.isEmpty ||
                    endTime < visitDate
                )
            }
        }
    }

    private func saveChanges() {
        guard let organizationID = UUID(
            uuidString: selectedOrganizationID
        ) else {
            return
        }

        let contactID = UUID(uuidString: selectedContactID)

        visit.organizationID = organizationID
        visit.contactID = contactID
        visit.startTime = visitDate
        visit.endTime = endTime
        visit.visitType = visitType
        visit.notes = notes
        visit.outcome = outcome
        visit.nextStep = nextStep
        visit.followUpDate = hasFollowUp ? followUpDate : nil

        let linkedFollowUp = allFollowUps.first {
            $0.visitID == visit.id
        }

        var followUpToSchedule: FollowUp? = nil
        if hasFollowUp {
            if let linkedFollowUp {
                linkedFollowUp.organizationID = organizationID
                linkedFollowUp.contactID = contactID
                linkedFollowUp.title = nextStep.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty ? "Follow up after visit" : nextStep
                linkedFollowUp.dueDate = followUpDate
                followUpToSchedule = linkedFollowUp
            } else {
                let followUp = FollowUp(
                    organizationID: organizationID,
                    title: nextStep.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    ).isEmpty ? "Follow up after visit" : nextStep,
                    dueDate: followUpDate
                )

                followUp.contactID = contactID
                followUp.visitID = visit.id

                modelContext.insert(followUp)
                followUpToSchedule = followUp
            }
        } else if let linkedFollowUp {
            WASILNotifications.cancelFollowUp(id: linkedFollowUp.id)
            modelContext.delete(linkedFollowUp)
        }

        do {
            try modelContext.save()
            if let scheduled = followUpToSchedule, scheduled.status != "Completed" {
                Task { let allowed = await WASILNotifications.requestPermission(); if allowed { await WASILNotifications.scheduleFollowUp(id: scheduled.id, title: scheduled.title, date: scheduled.dueDate) } }
            }
            dismiss()
        } catch {
            print("Visit update error: \(error)")
        }
    }
}
