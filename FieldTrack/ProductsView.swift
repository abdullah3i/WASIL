import SwiftUI
import SwiftData
import PhotosUI
import UIKit

struct ProductsView: View {
    @State private var showAddProduct = false
    var body: some View {
        NavigationStack {
            ProductsContentView(showAddProduct: $showAddProduct)
                .navigationTitle("Products")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showAddProduct = true } label: { Image(systemName: "plus") }
                    }
                }
                .sheet(isPresented: $showAddProduct) { AddProductView() }
        }
    }
}

struct ProductsContentView: View {
    enum StatusFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case active = "Active"
        case inactive = "Inactive"
        var id: String { rawValue }
    }

    @Environment(\.modelContext) private var modelContext
    @Binding var showAddProduct: Bool

    @Query(sort: \Product.name) private var products: [Product]
    @Query private var visitProducts: [VisitProduct]
    @Query private var opportunities: [SalesOpportunity]

    @State private var searchText = ""
    @State private var statusFilter: StatusFilter = .all
    @State private var productToDelete: Product?
    @State private var showImportCatalog = false

    private var filteredProducts: [Product] {
        products.filter { product in
            let matchesStatus: Bool = {
                switch statusFilter {
                case .all: return true
                case .active: return product.isActive
                case .inactive: return !product.isActive
                }
            }()
            guard matchesStatus else { return false }
            guard !searchText.isEmpty else { return true }
            return product.name.localizedCaseInsensitiveContains(searchText) ||
                product.category.localizedCaseInsensitiveContains(searchText) ||
                product.sku.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                WASILSearchField(text: $searchText, prompt: "Search products")

                // Quick Universal Catalog Import Banner (PDF / Word / Excel / CSV / Photo)
                Button {
                    showImportCatalog = true
                } label: {
                    WASILCard(padding: 13) {
                        HStack(spacing: 12) {
                            WASILIconTile(systemImage: "doc.viewfinder.fill", color: WASILTheme.accent, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Import Catalog from File")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(WASILTheme.inkPrimary)
                                Text("PDF, Word, Excel, CSV or Photo")
                                    .font(.caption)
                                    .foregroundStyle(WASILTheme.inkSecondary)
                            }
                            Spacer()
                            Image(systemName: "arrow.down.doc.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(WASILTheme.accent)
                        }
                    }
                }
                .buttonStyle(WASILPressButtonStyle())

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(StatusFilter.allCases) { filter in
                            WASILFilterChip(
                                title: LocalizedStringKey(filter.rawValue),
                                count: filter == statusFilter ? filteredProducts.count : nil,
                                isSelected: statusFilter == filter
                            ) {
                                withAnimation(.snappy) { statusFilter = filter }
                            }
                        }
                    }
                }

                if filteredProducts.isEmpty {
                    WASILEmptyState(
                        icon: "shippingbox.fill",
                        title: searchText.isEmpty ? "No Products Yet" : "No Results",
                        subtitle: searchText.isEmpty
                            ? "Add your first product or import a PDF, Word, or Excel catalog."
                            : "Try another search.",
                        actionTitle: searchText.isEmpty ? "Import Catalog" : nil
                    ) {
                        showImportCatalog = true
                    }
                    .padding(.top, 12)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredProducts) { product in
                            let discussions = visitProducts.filter { $0.productID == product.id }.count
                            NavigationLink {
                                ProductDetailView(product: product)
                            } label: {
                                productCard(product, discussions: discussions)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) {
                                    productToDelete = product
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
        .sheet(isPresented: $showImportCatalog) {
            WASILCatalogImportSheet()
        }
        .confirmationDialog(
            "Delete Product?",
            isPresented: Binding(
                get: { productToDelete != nil },
                set: { if !$0 { productToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let product = productToDelete {
                    deleteProduct(product)
                    productToDelete = nil
                }
            }
            Button("Cancel", role: .cancel) { productToDelete = nil }
        } message: {
            Text("This product will be permanently deleted.")
        }
    }

    private func productCard(_ product: Product, discussions: Int) -> some View {
        WASILCard(padding: 14) {
            HStack(spacing: 12) {
                if let data = product.imageData, let uiImage = UIImage(data: data) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(WASILTheme.border, lineWidth: 1)
                        )
                } else {
                    WASILIconTile(
                        systemImage: "shippingbox.fill",
                        color: product.isActive ? WASILTheme.accent : WASILTheme.inkTertiary,
                        size: 48
                    )
                }

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .top, spacing: 8) {
                        Text(product.name)
                            .font(.system(.headline, design: .rounded, weight: .semibold))
                            .foregroundStyle(WASILTheme.inkPrimary)
                            .lineLimit(1)
                        Spacer()
                        if product.unitPrice > 0 {
                            Text(product.unitPrice.formatted(.currency(code: "SAR").precision(.fractionLength(0...2))))
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(WASILTheme.accent)
                        } else {
                            WASILPillBadge(
                                text: product.isActive ? "Active" : "Inactive",
                                color: product.isActive ? WASILTheme.success : WASILTheme.inkTertiary
                            )
                        }
                    }

                    HStack(spacing: 8) {
                        if !product.category.isEmpty {
                            Text(product.category)
                                .font(.caption)
                                .foregroundStyle(WASILTheme.inkSecondary)
                        }
                        if !product.sku.isEmpty {
                            Label(product.sku, systemImage: "barcode")
                                .font(.caption2.monospaced())
                                .foregroundStyle(WASILTheme.inkTertiary)
                        }
                        Spacer()
                        if product.unitPrice > 0 && !product.isActive {
                            WASILPillBadge(text: "Inactive", color: WASILTheme.inkTertiary)
                        }
                        if discussions > 0 {
                            Label("\(discussions)", systemImage: "bubble.left.and.bubble.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(WASILTheme.info)
                        }
                    }
                }
            }
        }
    }

    private func deleteProduct(_ product: Product) {
        for item in visitProducts where item.productID == product.id {
            modelContext.delete(item)
        }
        for opportunity in opportunities where opportunity.productID == product.id {
            opportunity.productID = nil
        }
        modelContext.delete(product)
        do {
            try modelContext.save()
        } catch {
            print("Delete product error: \(error)")
        }
    }
}

// MARK: - Product Details

struct ProductDetailView: View {
    let product: Product
    @State private var showEditProduct = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let data = product.imageData, let uiImage = UIImage(data: data) {
                    WASILCard(padding: 12) {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 240)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }

                WASILCard(padding: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            if product.imageData == nil {
                                WASILIconTile(
                                    systemImage: "shippingbox.fill",
                                    color: product.isActive ? WASILTheme.accent : WASILTheme.inkTertiary,
                                    size: 48
                                )
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(product.name)
                                    .font(.system(.title3, design: .rounded, weight: .bold))
                                    .foregroundStyle(WASILTheme.inkPrimary)
                                HStack(spacing: 8) {
                                    WASILPillBadge(
                                        text: product.isActive ? "Active" : "Inactive",
                                        color: product.isActive ? WASILTheme.success : WASILTheme.inkTertiary
                                    )
                                    if product.unitPrice > 0 {
                                        Text(product.unitPrice.formatted(.currency(code: "SAR").precision(.fractionLength(0...2))))
                                            .font(.subheadline.weight(.bold).monospacedDigit())
                                            .foregroundStyle(WASILTheme.accent)
                                    }
                                }
                            }
                            Spacer()
                        }

                        if !product.category.isEmpty || !product.sku.isEmpty || product.unitPrice > 0 {
                            Divider()
                            if product.unitPrice > 0 {
                                WASILDetailRow(
                                    icon: "banknote",
                                    label: "Unit Price",
                                    value: product.unitPrice.formatted(.currency(code: "SAR").precision(.fractionLength(0...2)))
                                )
                            }
                            if !product.category.isEmpty {
                                WASILDetailRow(icon: "folder", label: "Category", value: product.category)
                            }
                            if !product.sku.isEmpty {
                                WASILDetailRow(icon: "barcode", label: "SKU", value: product.sku)
                            }
                        }
                    }
                }

                if !product.notes.isEmpty {
                    WASILCard(padding: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Notes")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(WASILTheme.inkPrimary)
                            Text(product.notes)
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
        .navigationTitle("Product Details")
        .navigationBarTitleDisplayMode(.inline)
        .wasilHidesTabBar()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showEditProduct = true } label: { Image(systemName: "pencil") }
            }
        }
        .sheet(isPresented: $showEditProduct) {
            NavigationStack { EditProductView(product: product) }
        }
    }
}

// MARK: - Add Product

struct AddProductView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var name = ""
    @State private var category = ""
    @State private var sku = ""
    @State private var priceText = ""
    @State private var notes = ""
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var imageData: Data?

    var body: some View {
        NavigationStack {
            Form {
                Section("Product Photo") {
                    productPhotoPickerRow(imageData: $imageData, selectedItem: $selectedPhotoItem)
                }

                Section("Product Information") {
                    TextField("Product Name", text: $name)
                    TextField("Unit Price (SAR)", text: $priceText)
                        .keyboardType(.decimalPad)
                    TextField("Category", text: $category)
                    TextField("SKU", text: $sku)
                        .textInputAutocapitalization(.characters)
                }

                Section("Additional Notes") {
                    TextEditor(text: $notes).frame(minHeight: 100)
                }
            }
            .navigationTitle("New Product")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveProduct() }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func saveProduct() {
        let price = WASILNumberParser.parse(priceText) ?? 0
        let product = Product(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            category: category.trimmingCharacters(in: .whitespacesAndNewlines),
            unitPrice: price
        )
        product.sku = sku.trimmingCharacters(in: .whitespacesAndNewlines)
        product.imageData = imageData
        product.notes = notes
        modelContext.insert(product)
        do { try modelContext.save(); dismiss() } catch { print("Save product error: \(error)") }
    }
}

// MARK: - Edit Product

struct EditProductView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let product: Product

    @State private var name: String
    @State private var category: String
    @State private var sku: String
    @State private var priceText: String
    @State private var notes: String
    @State private var isActive: Bool
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var imageData: Data?

    init(product: Product) {
        self.product = product
        _name = State(initialValue: product.name)
        _category = State(initialValue: product.category)
        _sku = State(initialValue: product.sku)
        if product.unitPrice > 0 {
            let formatted = product.unitPrice.truncatingRemainder(dividingBy: 1) == 0
                ? String(format: "%.0f", product.unitPrice)
                : String(format: "%.2f", product.unitPrice)
            _priceText = State(initialValue: formatted)
        } else {
            _priceText = State(initialValue: "")
        }
        _notes = State(initialValue: product.notes)
        _isActive = State(initialValue: product.isActive)
        _imageData = State(initialValue: product.imageData)
    }

    var body: some View {
        Form {
            Section("Product Photo") {
                productPhotoPickerRow(imageData: $imageData, selectedItem: $selectedPhotoItem)
            }

            Section("Product Information") {
                TextField("Product Name", text: $name)
                TextField("Unit Price (SAR)", text: $priceText)
                    .keyboardType(.decimalPad)
                TextField("Category", text: $category)
                TextField("SKU", text: $sku).textInputAutocapitalization(.characters)
                Toggle("Active Product", isOn: $isActive)
            }
            Section("Additional Notes") {
                TextEditor(text: $notes).frame(minHeight: 100)
            }
        }
        .navigationTitle("Edit Product")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { saveChanges() }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func saveChanges() {
        product.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        product.category = category.trimmingCharacters(in: .whitespacesAndNewlines)
        product.sku = sku.trimmingCharacters(in: .whitespacesAndNewlines)
        product.unitPrice = WASILNumberParser.parse(priceText) ?? 0
        product.imageData = imageData
        product.notes = notes
        product.isActive = isActive
        do { try modelContext.save(); dismiss() } catch { print("Edit product error: \(error)") }
    }
}

// MARK: - Shared Product Photo Picker Row

@ViewBuilder
private func productPhotoPickerRow(imageData: Binding<Data?>, selectedItem: Binding<PhotosPickerItem?>) -> some View {
    HStack(spacing: 14) {
        if let data = imageData.wrappedValue, let uiImage = UIImage(data: data) {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFill()
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            WASILIconTile(systemImage: "photo.badge.plus", color: WASILTheme.accent, size: 64)
        }

        VStack(alignment: .leading, spacing: 8) {
            PhotosPicker(selection: selectedItem, matching: .images) {
                Label(imageData.wrappedValue == nil ? "Choose Photo" : "Change Photo", systemImage: "photo")
                    .font(.subheadline.weight(.semibold))
            }
            if imageData.wrappedValue != nil {
                Button(role: .destructive) {
                    imageData.wrappedValue = nil
                } label: {
                    Text("Remove Photo")
                        .font(.caption)
                }
            }
        }
    }
    .padding(.vertical, 4)
    .onChange(of: selectedItem.wrappedValue) { _, newItem in
        guard let newItem else { return }
        Task {
            if let data = try? await newItem.loadTransferable(type: Data.self),
               let img = UIImage(data: data) {
                let maxSide: CGFloat = 512
                let scale = min(1, maxSide / max(img.size.width, img.size.height))
                let target = CGSize(width: img.size.width * scale, height: img.size.height * scale)
                let renderer = UIGraphicsImageRenderer(size: target)
                imageData.wrappedValue = renderer.image { _ in
                    img.draw(in: CGRect(origin: .zero, size: target))
                }.jpegData(compressionQuality: 0.78)
            }
            selectedItem.wrappedValue = nil
        }
    }
}
