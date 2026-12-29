//
//  FieldTrackApp.swift
//  FieldTrack
//
//  Created by Abdullah M. on 22/05/1448 AH.
//

import SwiftUI
import SwiftData

enum WASILSyncRuntime {
    static var isCloudKitActive: Bool = false
}

@main
struct FieldTrackApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var security = WASILSecurityManager()

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Organization.self,
            Contact.self,
            OrganizationContact.self,
            Visit.self,
            FollowUp.self,
            Product.self,
            VisitProduct.self,
            SalesOpportunity.self,
            SalesQuotation.self,
            QuotationLineItem.self,
            WASILAttachment.self
        ])

        let wantsCloudSync = UserDefaults.standard.bool(forKey: "wasilICloudSyncEnabled")
        if wantsCloudSync {
            let cloudConfig = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: false,
                cloudKitDatabase: .automatic
            )
            if let container = try? ModelContainer(for: schema, configurations: [cloudConfig]) {
                WASILSyncRuntime.isCloudKitActive = true
                return container
            }
        }

        let localConfig = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            cloudKitDatabase: .none
        )
        do {
            WASILSyncRuntime.isCloudKitActive = false
            return try ModelContainer(for: schema, configurations: [localConfig])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ZStack {
                ContentView()

                if security.isLocked {
                    WASILLockOverlayView(security: security)
                        .transition(.opacity)
                        .zIndex(999)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: security.isLocked)
            .onAppear {
                security.lockIfEnabled()
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background {
                    security.lockIfEnabled()
                }
            }
        }
        .modelContainer(sharedModelContainer)
    }
}
