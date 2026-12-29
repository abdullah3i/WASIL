
import Foundation
import SwiftData

// MARK: - Organizations

@Model
final class Organization {
    var id: UUID = UUID()
    var name: String = ""
    var type: String = "Other"
    var city: String = ""
    var address: String = ""
    var latitude: Double? = nil
    var longitude: Double? = nil
    var phone: String = ""
    var website: String = ""
    var notes: String = ""
    var createdAt: Date = Date()

    init(name: String, type: String = "Other") {
        self.name = name
        self.type = type
    }
}

// MARK: - Contacts

@Model
final class Contact {
    var id: UUID = UUID()
    var firstName: String = ""
    var lastName: String = ""
    var phone: String = ""
    var email: String = ""
    var notes: String = ""
    var createdAt: Date = Date()

    init(firstName: String, lastName: String = "") {
        self.firstName = firstName
        self.lastName = lastName
    }
}

// MARK: - Organization Contacts

@Model
final class OrganizationContact {
    var id: UUID = UUID()
    var organizationID: UUID = UUID()
    var contactID: UUID = UUID()
    var jobTitle: String = ""
    var department: String = ""
    var isPrimary: Bool = false

    init(
        organizationID: UUID,
        contactID: UUID,
        jobTitle: String = "",
        department: String = ""
    ) {
        self.organizationID = organizationID
        self.contactID = contactID
        self.jobTitle = jobTitle
        self.department = department
    }
}

// MARK: - Visits

@Model
final class Visit {
    var id: UUID = UUID()
    var organizationID: UUID = UUID()
    var contactID: UUID?
    var startTime: Date = Date()
    var endTime: Date?
    var visitType: String = "Customer Meeting"
    var notes: String = ""
    var outcome: String = ""
    var nextStep: String = ""
    var followUpDate: Date? = nil
    var createdAt: Date = Date()

    init(
        organizationID: UUID,
        contactID: UUID? = nil,
        startTime: Date = Date(),
        visitType: String = "Customer Meeting"
    ) {
        self.organizationID = organizationID
        self.contactID = contactID
        self.startTime = startTime
        self.visitType = visitType
    }
}

// MARK: - Follow Ups

@Model
final class FollowUp {
    var id: UUID = UUID()
    var organizationID: UUID = UUID()
    var contactID: UUID?
    var visitID: UUID?
    var title: String = ""
    var dueDate: Date = Date()
    var status: String = "Pending"
    var notes: String = ""
    var createdAt: Date = Date()

    init(
        organizationID: UUID,
        title: String,
        dueDate: Date = Date()
    ) {
        self.organizationID = organizationID
        self.title = title
        self.dueDate = dueDate
    }
}

// MARK: - Products

@Model
final class Product {
    var id: UUID = UUID()
    var name: String = ""
    var category: String = ""
    var sku: String = ""
    var unitPrice: Double = 0
    @Attribute(.externalStorage) var imageData: Data? = nil
    var notes: String = ""
    var isActive: Bool = true

    init(name: String, category: String = "", unitPrice: Double = 0) {
        self.name = name
        self.category = category
        self.unitPrice = unitPrice
    }
}

// MARK: - Visit Products

@Model
final class VisitProduct {
    var id: UUID = UUID()
    var visitID: UUID = UUID()
    var productID: UUID = UUID()
    var notes: String = ""
    var quantity: Double = 1
    var interestLevel: String = "Interested"

    init(visitID: UUID, productID: UUID) {
        self.visitID = visitID
        self.productID = productID
    }
}
