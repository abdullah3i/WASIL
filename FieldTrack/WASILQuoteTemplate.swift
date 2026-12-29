import SwiftUI
import Foundation
import PDFKit
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import CoreGraphics

// MARK: - Company Quotation Template Storage & Settings

enum WASILQuoteTemplateStore {
    static let enabledKey = "wasilQuoteTemplateEnabled"
    static let nameKey = "wasilQuoteTemplateName"
    static let topMarginKey = "wasilQuoteTemplateTopMargin"
    static let bottomMarginKey = "wasilQuoteTemplateBottomMargin"
    static let sideMarginKey = "wasilQuoteTemplateSideMargin"
    static let languageKey = "wasilQuoteTemplateLang" // "auto", "ar", "en"
    static let repeatBackgroundKey = "wasilQuoteTemplateRepeatBG"

    private static var appSupportDir: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var templateURL: URL {
        appSupportDir.appendingPathComponent("wasil_company_quote_template.pdf")
    }

    static var stampURL: URL {
        appSupportDir.appendingPathComponent("wasil_company_quote_stamp.png")
    }

    static var hasTemplate: Bool {
        FileManager.default.fileExists(atPath: templateURL.path)
    }

    static var isActive: Bool {
        hasTemplate && UserDefaults.standard.bool(forKey: enabledKey)
    }

    static var topMargin: CGFloat {
        let val = UserDefaults.standard.double(forKey: topMarginKey)
        return val > 0 ? CGFloat(val) : 165
    }

    static var bottomMargin: CGFloat {
        let val = UserDefaults.standard.double(forKey: bottomMarginKey)
        return val > 0 ? CGFloat(val) : 95
    }

    static var sideMargin: CGFloat {
        let val = UserDefaults.standard.double(forKey: sideMarginKey)
        return val > 0 ? CGFloat(val) : 40
    }

    static var repeatBackgroundOnAllPages: Bool {
        if UserDefaults.standard.object(forKey: repeatBackgroundKey) == nil { return true }
        return UserDefaults.standard.bool(forKey: repeatBackgroundKey)
    }

    static var preferredIsArabic: Bool {
        let pref = UserDefaults.standard.string(forKey: languageKey) ?? "auto"
        if pref == "ar" { return true }
        if pref == "en" { return false }
        let appLang = UserDefaults.standard.string(forKey: "wasilLanguage") ?? "en"
        return appLang == "ar"
    }

    static func saveTemplate(from url: URL) throws -> Int {
        let ext = url.pathExtension.lowercased()
        let rawData = try Data(contentsOf: url)

        if ext == "pdf" || rawData.starts(with: [0x25, 0x50, 0x44, 0x46]) {
            guard let doc = PDFDocument(data: rawData), doc.pageCount > 0 else {
                throw NSError(domain: "WASILTemplate", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid PDF template file."])
            }
            try rawData.write(to: templateURL, options: .atomic)
        } else if let image = UIImage(data: rawData) {
            try saveTemplateImage(image, displayName: url.lastPathComponent)
            return 0
        } else {
            throw NSError(domain: "WASILTemplate", code: 2, userInfo: [NSLocalizedDescriptionKey: "Please choose a PDF or Image (PNG/JPG) company quotation form."])
        }

        UserDefaults.standard.set(true, forKey: enabledKey)
        UserDefaults.standard.set(url.lastPathComponent, forKey: nameKey)
        if UserDefaults.standard.double(forKey: topMarginKey) == 0 {
            UserDefaults.standard.set(165.0, forKey: topMarginKey)
        }
        if UserDefaults.standard.double(forKey: bottomMarginKey) == 0 {
            UserDefaults.standard.set(95.0, forKey: bottomMarginKey)
        }
        if UserDefaults.standard.double(forKey: sideMarginKey) == 0 {
            UserDefaults.standard.set(40.0, forKey: sideMarginKey)
        }
        return detectAcroFormFieldCount()
    }

    static func saveTemplateImage(_ image: UIImage, displayName: String = "Company-Letterhead.pdf") throws {
        let a4 = CGRect(x: 0, y: 0, width: 595, height: 842)
        let renderer = UIGraphicsPDFRenderer(bounds: a4)
        let pdfData = renderer.pdfData { ctx in
            ctx.beginPage()
            UIColor.white.setFill()
            ctx.fill(a4)

            let imgSize = image.size
            guard imgSize.width > 0 && imgSize.height > 0 else { return }
            let scale = min(a4.width / imgSize.width, a4.height / imgSize.height)
            let drawW = imgSize.width * scale
            let drawH = imgSize.height * scale
            let drawRect = CGRect(x: (a4.width - drawW) / 2, y: (a4.height - drawH) / 2, width: drawW, height: drawH)
            image.draw(in: drawRect)
        }
        try pdfData.write(to: templateURL, options: .atomic)
        UserDefaults.standard.set(true, forKey: enabledKey)
        UserDefaults.standard.set(displayName, forKey: nameKey)
        if UserDefaults.standard.double(forKey: topMarginKey) == 0 {
            UserDefaults.standard.set(165.0, forKey: topMarginKey)
        }
        if UserDefaults.standard.double(forKey: bottomMarginKey) == 0 {
            UserDefaults.standard.set(95.0, forKey: bottomMarginKey)
        }
        if UserDefaults.standard.double(forKey: sideMarginKey) == 0 {
            UserDefaults.standard.set(40.0, forKey: sideMarginKey)
        }
    }

    static func clearTemplate() {
        try? FileManager.default.removeItem(at: templateURL)
        UserDefaults.standard.set(false, forKey: enabledKey)
        UserDefaults.standard.removeObject(forKey: nameKey)
    }

    static func saveStamp(_ image: UIImage) {
        let maxSide: CGFloat = 500
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let target = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: target)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        if let png = resized.pngData() {
            try? png.write(to: stampURL, options: .atomic)
        }
    }

    static func loadStamp() -> UIImage? {
        guard let data = try? Data(contentsOf: stampURL) else { return nil }
        return UIImage(data: data)
    }

    static func clearStamp() {
        try? FileManager.default.removeItem(at: stampURL)
    }

    static func detectAcroFormFieldCount() -> Int {
        guard let doc = PDFDocument(url: templateURL),
              let page = doc.page(at: 0) else { return 0 }
        return page.annotations.filter { $0.widgetFieldType == .text }.count
    }
}

// MARK: - Smart Quotation Template Filler (AcroForm + Vector Letterhead Overlay)

struct WASILQuoteTemplateFiller {

    struct RenderData {
        let number: String
        let issueDate: Date
        let validUntil: Date?
        let currencyCode: String
        let taxRate: Double
        let subtotalOverride: Double
        let notes: String
        let customerName: String
        let customerAddress: String
        let customerCity: String
        let customerPhone: String
        let items: [ItemRow]

        struct ItemRow {
            let title: String
            let sku: String
            let quantity: Double
            let unitPrice: Double
            let discountPercent: Double
            var lineTotal: Double { quantity * unitPrice * (1 - discountPercent / 100) }
        }

        var subtotal: Double {
            items.isEmpty ? subtotalOverride : items.reduce(0) { $0 + $1.lineTotal }
        }
        var tax: Double { subtotal * taxRate / 100 }
        var grandTotal: Double { subtotal + tax }
    }

    static func makeFilledPDF(quotation: SalesQuotation, organization: Organization, items: [QuotationLineItem]) -> Data? {
        let data = RenderData(
            number: quotation.number,
            issueDate: quotation.issueDate,
            validUntil: quotation.validUntil,
            currencyCode: quotation.currencyCode,
            taxRate: quotation.taxRate,
            subtotalOverride: quotation.subtotal,
            notes: quotation.notes,
            customerName: organization.name,
            customerAddress: organization.address,
            customerCity: organization.city,
            customerPhone: organization.phone,
            items: items.map {
                RenderData.ItemRow(
                    title: $0.title,
                    sku: $0.sku,
                    quantity: $0.quantity,
                    unitPrice: $0.unitPrice,
                    discountPercent: $0.discountPercent
                )
            }
        )
        return makeFilledPDF(data: data)
    }

    static func makeSamplePreviewPDF() -> Data? {
        let isAr = WASILQuoteTemplateStore.preferredIsArabic
        let sample = RenderData(
            number: "QT-2026-014",
            issueDate: Date(),
            validUntil: Calendar.current.date(byAdding: .day, value: 14, to: Date()),
            currencyCode: "SAR",
            taxRate: 15,
            subtotalOverride: 0,
            notes: isAr
                ? "الأسعار شاملة التركيب والتدريب، وضمان شامل لمدة سنتين."
                : "Prices include installation, training, and a 2-year full warranty.",
            customerName: isAr ? "مستشفى الملك فيصل التخصصي" : "King Faisal Specialist Hospital",
            customerAddress: isAr ? "حي المعذر الشمالي" : "Al Maather District",
            customerCity: isAr ? "الرياض" : "Riyadh",
            customerPhone: "+966 11 464 7272",
            items: [
                .init(
                    title: isAr ? "وحدة تعقيم مركزي أوتوماتيكية" : "Central Sterilization Unit Pro",
                    sku: "ST-400",
                    quantity: 1,
                    unitPrice: 85000,
                    discountPercent: 0
                ),
                .init(
                    title: isAr ? "مستشعر أشعة رقمي عالي الدقة" : "Digital X-Ray Sensor HD",
                    sku: "XR-220",
                    quantity: 2,
                    unitPrice: 12500,
                    discountPercent: 5
                )
            ]
        )
        return makeFilledPDF(data: sample)
    }

    static func makeFilledPDF(data: RenderData) -> Data? {
        guard let templateDoc = PDFDocument(url: WASILQuoteTemplateStore.templateURL),
              let firstPage = templateDoc.page(at: 0) else {
            return nil
        }

        // Step 1: Check & fill interactive AcroForm fields if the company's PDF has them
        let acroResult = fillAcroFormFieldsIfPresent(on: firstPage, with: data)
        if acroResult.filledItemFields && acroResult.filledFieldCount >= 3 {
            // The PDF form itself already holds all fields & line items -> flatten cleanly + optional stamp!
            return flattenFilledTemplate(document: templateDoc, addStamp: true)
        }

        // Step 2: Vector Company Letterhead / Form Overlay inside calibrated safe printable zone
        let pageBounds = firstPage.bounds(for: .mediaBox)
        let pageWidth = max(pageBounds.width, 300)
        let pageHeight = max(pageBounds.height, 400)
        let targetRect = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)

        let topMargin = min(max(WASILQuoteTemplateStore.topMargin, 30), pageHeight * 0.55)
        let bottomMargin = min(max(WASILQuoteTemplateStore.bottomMargin, 30), pageHeight * 0.45)
        let sideMargin = min(max(WASILQuoteTemplateStore.sideMargin, 20), pageWidth * 0.20)
        let contentWidth = pageWidth - (sideMargin * 2)
        let maxY = pageHeight - bottomMargin
        let isArabic = WASILQuoteTemplateStore.preferredIsArabic
        let repeatBG = WASILQuoteTemplateStore.repeatBackgroundOnAllPages
        let stampImage = WASILQuoteTemplateStore.loadStamp()

        let inkDark = UIColor(white: 0.10, alpha: 1)
        let inkMuted = UIColor(white: 0.36, alpha: 1)
        let borderLight = UIColor(white: 0.82, alpha: 1)
        let headerBg = UIColor(white: 0.14, alpha: 1)
        let zebraBg = UIColor(white: 0.965, alpha: 0.85)
        let cardBg = UIColor(white: 0.975, alpha: 0.88)

        let renderer = UIGraphicsPDFRenderer(bounds: targetRect)
        return renderer.pdfData { context in
            var pageIndex = 0
            var y: CGFloat = topMargin

            func drawTemplateBackground(on ctx: CGContext, isFirstPage: Bool) {
                guard isFirstPage || repeatBG else {
                    UIColor.white.setFill()
                    ctx.fill(targetRect)
                    return
                }
                ctx.saveGState()
                UIColor.white.setFill()
                ctx.fill(targetRect)
                ctx.translateBy(x: 0, y: pageHeight)
                ctx.scaleBy(x: 1.0, y: -1.0)
                firstPage.draw(with: .mediaBox, to: ctx)
                ctx.restoreGState()
            }

            func beginPage() {
                context.beginPage()
                drawTemplateBackground(on: context.cgContext, isFirstPage: pageIndex == 0)
                pageIndex += 1
                y = topMargin
            }

            func makeParagraphStyle(alignment: NSTextAlignment? = nil, lineSpacing: CGFloat = 2) -> NSMutableParagraphStyle {
                let p = NSMutableParagraphStyle()
                p.alignment = alignment ?? (isArabic ? .right : .left)
                p.baseWritingDirection = isArabic ? .rightToLeft : .leftToRight
                p.lineSpacing = lineSpacing
                return p
            }

            func drawText(
                _ text: String,
                in rect: CGRect,
                size: CGFloat,
                bold: Bool = false,
                color: UIColor = inkDark,
                alignment: NSTextAlignment? = nil
            ) {
                let font = bold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: color,
                    .paragraphStyle: makeParagraphStyle(alignment: alignment)
                ]
                (text as NSString).draw(in: rect, withAttributes: attrs)
            }

            func measureHeight(_ text: String, width: CGFloat, size: CGFloat, bold: Bool = false) -> CGFloat {
                let font = bold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .paragraphStyle: makeParagraphStyle()
                ]
                let box = (text as NSString).boundingRect(
                    with: CGSize(width: width, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: attrs,
                    context: nil
                )
                return ceil(box.height)
            }

            func formatMoney(_ amount: Double) -> String {
                let num = amount.formatted(.number.precision(.fractionLength(2)))
                if data.currencyCode == "SAR" {
                    return isArabic ? "\(num) ر.س" : "\(num) SAR"
                }
                return "\(num) \(data.currencyCode)"
            }

            // Column layout (mirrors cleanly for Arabic RTL vs English LTR)
            let colIdxW: CGFloat = 26
            let colQtyW: CGFloat = 44
            let colPriceW: CGFloat = 86
            let colTotalW: CGFloat = 94
            let colItemW: CGFloat = max(120, contentWidth - colIdxW - colQtyW - colPriceW - colTotalW)

            struct ColRects {
                let idxX: CGFloat
                let itemX: CGFloat
                let qtyX: CGFloat
                let priceX: CGFloat
                let totalX: CGFloat
            }

            let cols: ColRects = {
                if isArabic {
                    // Right-to-left: # | Item | Qty | Unit Price | Total
                    let idxX = sideMargin + contentWidth - colIdxW
                    let itemX = idxX - colItemW
                    let qtyX = itemX - colQtyW
                    let priceX = qtyX - colPriceW
                    let totalX = sideMargin
                    return ColRects(idxX: idxX, itemX: itemX, qtyX: qtyX, priceX: priceX, totalX: totalX)
                } else {
                    // Left-to-right: # | Item | Qty | Unit Price | Total
                    let idxX = sideMargin
                    let itemX = idxX + colIdxW
                    let qtyX = itemX + colItemW
                    let priceX = qtyX + colQtyW
                    let totalX = priceX + colPriceW
                    return ColRects(idxX: idxX, itemX: itemX, qtyX: qtyX, priceX: priceX, totalX: totalX)
                }
            }()

            func drawTableHeader() {
                let headerH: CGFloat = 24
                let barRect = CGRect(x: sideMargin, y: y, width: contentWidth, height: headerH)
                context.cgContext.setFillColor(headerBg.cgColor)
                UIBezierPath(roundedRect: barRect, cornerRadius: 4).fill()

                let textY = y + 6
                drawText("#", in: CGRect(x: cols.idxX + 2, y: textY, width: colIdxW - 4, height: 14), size: 8.5, bold: true, color: .white, alignment: .center)
                drawText(isArabic ? "البيان / المنتج" : "ITEM / DESCRIPTION", in: CGRect(x: cols.itemX + 6, y: textY, width: colItemW - 12, height: 14), size: 8.5, bold: true, color: .white)
                drawText(isArabic ? "الكمية" : "QTY", in: CGRect(x: cols.qtyX + 2, y: textY, width: colQtyW - 4, height: 14), size: 8.5, bold: true, color: .white, alignment: .center)
                drawText(isArabic ? "سعر الوحدة" : "UNIT PRICE", in: CGRect(x: cols.priceX + 4, y: textY, width: colPriceW - 8, height: 14), size: 8.5, bold: true, color: .white, alignment: isArabic ? .left : .right)
                drawText(isArabic ? "الإجمالي" : "TOTAL", in: CGRect(x: cols.totalX + 4, y: textY, width: colTotalW - 8, height: 14), size: 8.5, bold: true, color: .white, alignment: isArabic ? .left : .right)
                y += headerH + 2
            }

            // Start Page 1
            beginPage()

            // Only draw metadata header block if AcroForm didn't already fill metadata fields on the form
            if acroResult.filledFieldCount == 0 {
                // Title Strip
                let titleText = isArabic ? "عرض سعر — SALES QUOTATION" : "SALES QUOTATION"
                drawText(titleText, in: CGRect(x: sideMargin, y: y, width: contentWidth, height: 22), size: 14, bold: true, color: inkDark)
                y += 24

                // Clean 2-column Metadata Box (Customer Info + Quotation Info)
                let boxH: CGFloat = 68
                let boxRect = CGRect(x: sideMargin, y: y, width: contentWidth, height: boxH)
                context.cgContext.setFillColor(cardBg.cgColor)
                UIBezierPath(roundedRect: boxRect, cornerRadius: 6).fill()
                context.cgContext.setStrokeColor(borderLight.cgColor)
                context.cgContext.setLineWidth(0.6)
                UIBezierPath(roundedRect: boxRect, cornerRadius: 6).stroke()

                let halfW = (contentWidth - 24) / 2
                let clientX = isArabic ? (sideMargin + contentWidth - 10 - halfW) : (sideMargin + 10)
                let metaX = isArabic ? (sideMargin + 10) : (sideMargin + 14 + halfW)

                // Client block
                drawText(isArabic ? "العميل / الجهة" : "BILL TO / CLIENT", in: CGRect(x: clientX, y: y + 8, width: halfW, height: 12), size: 8, bold: true, color: inkMuted)
                drawText(data.customerName, in: CGRect(x: clientX, y: y + 22, width: halfW, height: 18), size: 11, bold: true, color: inkDark)
                let locLine = [data.customerAddress, data.customerCity, data.customerPhone].filter { !$0.isEmpty }.joined(separator: " · ")
                if !locLine.isEmpty {
                    drawText(locLine, in: CGRect(x: clientX, y: y + 41, width: halfW, height: 22), size: 8.5, color: inkMuted)
                }

                // Quote metadata block
                let dateFmt = data.issueDate.formatted(date: .abbreviated, time: .omitted)
                let validFmt = data.validUntil?.formatted(date: .abbreviated, time: .omitted)
                let qLine = isArabic ? "رقم العرض: \(data.number)" : "Quotation #: \(data.number)"
                let dLine = isArabic ? "التاريخ: \(dateFmt)" : "Date: \(dateFmt)"
                drawText(qLine, in: CGRect(x: metaX, y: y + 10, width: halfW, height: 16), size: 10, bold: true, color: inkDark)
                drawText(dLine, in: CGRect(x: metaX, y: y + 28, width: halfW, height: 14), size: 9, color: inkMuted)
                if let validFmt {
                    let vLine = isArabic ? "صالح حتى: \(validFmt)" : "Valid Until: \(validFmt)"
                    drawText(vLine, in: CGRect(x: metaX, y: y + 44, width: halfW, height: 14), size: 9, color: inkMuted)
                }

                y += boxH + 14
            } else {
                y += 8
            }

            // Line Items Table
            if !data.items.isEmpty {
                drawTableHeader()
                for (index, item) in data.items.enumerated() {
                    var label = item.sku.isEmpty ? item.title : "\(item.title)  [\(item.sku)]"
                    if item.discountPercent > 0 {
                        let discWord = isArabic ? "خصم" : "Disc"
                        label += " (\(discWord) \(item.discountPercent.formatted())%)"
                    }
                    let textH = measureHeight(label, width: colItemW - 12, size: 9.2)
                    let rowH = max(22, textH + 10)

                    if y + rowH > maxY - 20 {
                        beginPage()
                        drawTableHeader()
                    }

                    let rowRect = CGRect(x: sideMargin, y: y, width: contentWidth, height: rowH)
                    if index % 2 == 1 {
                        context.cgContext.setFillColor(zebraBg.cgColor)
                        context.cgContext.fill(rowRect)
                    }

                    let textY = y + 5
                    drawText("\(index + 1)", in: CGRect(x: cols.idxX + 2, y: textY, width: colIdxW - 4, height: rowH - 6), size: 9, color: inkMuted, alignment: .center)
                    drawText(label, in: CGRect(x: cols.itemX + 6, y: textY, width: colItemW - 12, height: rowH - 6), size: 9.2, color: inkDark)
                    drawText(item.quantity.formatted(.number.precision(.fractionLength(0...2))), in: CGRect(x: cols.qtyX + 2, y: textY, width: colQtyW - 4, height: 16), size: 9, color: inkDark, alignment: .center)
                    drawText(item.unitPrice.formatted(.number.precision(.fractionLength(2))), in: CGRect(x: cols.priceX + 4, y: textY, width: colPriceW - 8, height: 16), size: 9, color: inkDark, alignment: isArabic ? .left : .right)
                    drawText(item.lineTotal.formatted(.number.precision(.fractionLength(2))), in: CGRect(x: cols.totalX + 4, y: textY, width: colTotalW - 8, height: 16), size: 9, bold: true, color: inkDark, alignment: isArabic ? .left : .right)

                    // Row separator line
                    context.cgContext.setStrokeColor(borderLight.cgColor)
                    context.cgContext.setLineWidth(0.5)
                    context.cgContext.move(to: CGPoint(x: sideMargin, y: y + rowH))
                    context.cgContext.addLine(to: CGPoint(x: sideMargin + contentWidth, y: y + rowH))
                    context.cgContext.strokePath()

                    y += rowH
                }
            }

            // Summary Box (Subtotal + VAT + Grand Total) & Optional Stamp
            let summaryHeight: CGFloat = 86
            if y + summaryHeight + 16 > maxY {
                beginPage()
            }
            y += 14

            let totalsW: CGFloat = min(235, contentWidth * 0.52)
            let totalsX: CGFloat = isArabic ? sideMargin : (sideMargin + contentWidth - totalsW)
            let totalsRect = CGRect(x: totalsX, y: y, width: totalsW, height: summaryHeight)

            context.cgContext.setFillColor(cardBg.cgColor)
            UIBezierPath(roundedRect: totalsRect, cornerRadius: 6).fill()
            context.cgContext.setStrokeColor(borderLight.cgColor)
            context.cgContext.setLineWidth(0.7)
            UIBezierPath(roundedRect: totalsRect, cornerRadius: 6).stroke()

            func drawTotalRow(label: String, value: String, rowY: CGFloat, bold: Bool = false, size: CGFloat = 9.5) {
                let half = (totalsW - 20) / 2
                let labelX = isArabic ? (totalsX + totalsW - 10 - half) : (totalsX + 10)
                let valX = isArabic ? (totalsX + 10) : (totalsX + 10 + half)
                drawText(label, in: CGRect(x: labelX, y: rowY, width: half, height: 18), size: size, bold: bold, color: bold ? inkDark : inkMuted, alignment: isArabic ? .right : .left)
                drawText(value, in: CGRect(x: valX, y: rowY, width: half, height: 18), size: size, bold: bold, color: inkDark, alignment: isArabic ? .left : .right)
            }

            drawTotalRow(label: isArabic ? "المجموع الفرعي" : "Subtotal", value: formatMoney(data.subtotal), rowY: y + 10)
            drawTotalRow(label: isArabic ? "الضريبة (\(data.taxRate.formatted())%)" : "VAT (\(data.taxRate.formatted())%)", value: formatMoney(data.tax), rowY: y + 30)

            context.cgContext.setStrokeColor(borderLight.cgColor)
            context.cgContext.setLineWidth(0.7)
            context.cgContext.move(to: CGPoint(x: totalsX + 10, y: y + 52))
            context.cgContext.addLine(to: CGPoint(x: totalsX + totalsW - 10, y: y + 52))
            context.cgContext.strokePath()

            drawTotalRow(label: isArabic ? "الإجمالي النهائي" : "GRAND TOTAL", value: formatMoney(data.grandTotal), rowY: y + 58, bold: true, size: 11)

            // Draw Optional Company Stamp / Signature opposite the totals box
            if let stampImage {
                let stampSize: CGFloat = min(92, summaryHeight + 4)
                let stampX: CGFloat = isArabic ? (sideMargin + contentWidth - stampSize - 6) : (sideMargin + 6)
                let stampRect = CGRect(x: stampX, y: y - 2, width: stampSize, height: stampSize)
                stampImage.draw(in: aspectFitRect(for: stampImage.size, inside: stampRect))
            }

            y += summaryHeight + 14

            // Notes
            if !data.notes.isEmpty {
                let notesH = measureHeight(data.notes, width: contentWidth, size: 9) + 20
                if y + notesH > maxY {
                    beginPage()
                }
                drawText(isArabic ? "الشروط والملاحظات" : "Terms & Notes", in: CGRect(x: sideMargin, y: y, width: contentWidth, height: 15), size: 9.5, bold: true, color: inkDark)
                y += 16
                drawText(data.notes, in: CGRect(x: sideMargin, y: y, width: contentWidth, height: max(20, maxY - y)), size: 9, color: inkMuted)
            }
        }
    }

    // MARK: - AcroForm Interactive Field Matcher

    private static func fillAcroFormFieldsIfPresent(on page: PDFPage, with data: RenderData) -> (filledFieldCount: Int, filledItemFields: Bool) {
        let textFields = page.annotations.filter { $0.widgetFieldType == .text }
        guard !textFields.isEmpty else { return (0, false) }

        var count = 0
        var filledItem = false
        let dateStr = data.issueDate.formatted(date: .abbreviated, time: .omitted)
        let validStr = data.validUntil?.formatted(date: .abbreviated, time: .omitted) ?? ""
        let moneyFmt: (Double) -> String = { $0.formatted(.number.precision(.fractionLength(2))) }

        for field in textFields {
            let rawName = (field.fieldName ?? "").lowercased()
            guard !rawName.isEmpty else { continue }

            // Check indexed line item fields (e.g. item_1, desc1, qty_1, price_1, total_1)
            if let idx = extractTrailingIndex(from: rawName), idx >= 1 && idx <= data.items.count {
                let item = data.items[idx - 1]
                if matches(rawName, ["item", "desc", "product", "name", "البيان", "المنتج", "الصنف"]) {
                    field.widgetStringValue = item.sku.isEmpty ? item.title : "\(item.title) [\(item.sku)]"
                    count += 1; filledItem = true; continue
                } else if matches(rawName, ["sku", "code", "part", "الرمز", "الكود"]) {
                    field.widgetStringValue = item.sku
                    count += 1; filledItem = true; continue
                } else if matches(rawName, ["qty", "quantity", "الكمية"]) {
                    field.widgetStringValue = item.quantity.formatted(.number.precision(.fractionLength(0...2)))
                    count += 1; filledItem = true; continue
                } else if matches(rawName, ["unit", "price", "rate", "السعر"]) {
                    field.widgetStringValue = moneyFmt(item.unitPrice)
                    count += 1; filledItem = true; continue
                } else if matches(rawName, ["total", "amount", "المجموع", "الإجمالي"]) {
                    field.widgetStringValue = moneyFmt(item.lineTotal)
                    count += 1; filledItem = true; continue
                }
            }

            // General metadata fields
            if matches(rawName, ["quote", "quotation", "ref", "number", "no", "رقم"]) && !matches(rawName, ["phone", "tel", "vat", "tax"]) {
                field.widgetStringValue = data.number; count += 1
            } else if matches(rawName, ["valid", "expiry", "expire", "صالح", "انتهاء"]) {
                field.widgetStringValue = validStr; count += 1
            } else if matches(rawName, ["date", "التاريخ", "تاريخ"]) {
                field.widgetStringValue = dateStr; count += 1
            } else if matches(rawName, ["client", "customer", "company", "org", "attention", "to", "العميل", "الجهة", "الشركة", "السادة"]) {
                field.widgetStringValue = data.customerName; count += 1
            } else if matches(rawName, ["address", "city", "location", "العنوان", "المدينة"]) {
                field.widgetStringValue = [data.customerAddress, data.customerCity].filter { !$0.isEmpty }.joined(separator: ", "); count += 1
            } else if matches(rawName, ["phone", "tel", "mobile", "جوال", "هاتف"]) {
                field.widgetStringValue = data.customerPhone; count += 1
            } else if matches(rawName, ["subtotal", "sub_total", "المجموع الفرعي"]) {
                field.widgetStringValue = moneyFmt(data.subtotal); count += 1
            } else if matches(rawName, ["vat", "tax", "الضريبة", "ضريبة"]) {
                field.widgetStringValue = moneyFmt(data.tax); count += 1
            } else if matches(rawName, ["total", "grand", "net", "الإجمالي", "الاجمالي"]) {
                field.widgetStringValue = moneyFmt(data.grandTotal); count += 1
            } else if matches(rawName, ["note", "term", "remark", "ملاحظ", "شروط"]) {
                field.widgetStringValue = data.notes; count += 1
            }
        }
        return (count, filledItem)
    }

    private static func flattenFilledTemplate(document: PDFDocument, addStamp: Bool) -> Data? {
        guard let first = document.page(at: 0) else { return document.dataRepresentation() }
        let stamp = addStamp ? WASILQuoteTemplateStore.loadStamp() : nil
        let bounds = first.bounds(for: .mediaBox)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)
        return renderer.pdfData { ctx in
            for idx in 0..<document.pageCount {
                guard let page = document.page(at: idx) else { continue }
                let pageBounds = page.bounds(for: .mediaBox)
                ctx.beginPage(withBounds: pageBounds, pageInfo: [:])
                let cg = ctx.cgContext
                cg.saveGState()
                cg.translateBy(x: 0, y: pageBounds.height)
                cg.scaleBy(x: 1, y: -1)
                page.draw(with: .mediaBox, to: cg)
                cg.restoreGState()
                if idx == document.pageCount - 1, let stamp {
                    let sRect = CGRect(x: pageBounds.width - 120, y: pageBounds.height - WASILQuoteTemplateStore.bottomMargin - 86, width: 86, height: 86)
                    stamp.draw(in: aspectFitRect(for: stamp.size, inside: sRect))
                }
            }
        }
    }

    private static func extractTrailingIndex(from fieldName: String) -> Int? {
        let digits = fieldName.reversed().prefix { $0.isNumber }.reversed()
        guard !digits.isEmpty else { return nil }
        return Int(String(digits))
    }

    private static func matches(_ fieldName: String, _ keys: [String]) -> Bool {
        keys.contains { fieldName.contains($0) }
    }

    private static func aspectFitRect(for imageSize: CGSize, inside rect: CGRect) -> CGRect {
        guard imageSize.width > 0 && imageSize.height > 0 else { return rect }
        let scale = min(rect.width / imageSize.width, rect.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h)
    }
}

// MARK: - Live PDFKit Preview Component

struct WASILPDFKitPreviewView: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = .secondarySystemBackground
        view.document = PDFDocument(data: data)
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        uiView.document = PDFDocument(data: data)
    }
}

// MARK: - Full-Screen PDF Preview Sheet (used in Quotation Detail & Template Settings)

struct WASILPDFPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: LocalizedStringKey
    let pdfData: Data
    let shareURL: URL?

    var body: some View {
        NavigationStack {
            WASILPDFKitPreviewView(data: pdfData)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                    if let shareURL {
                        ToolbarItem(placement: .topBarTrailing) {
                            ShareLink(item: shareURL) {
                                Image(systemName: "square.and.arrow.up")
                            }
                        }
                    }
                }
        }
    }
}

// MARK: - Company Quotation Template Setup & Live Calibration Screen

struct WASILQuoteTemplateSettingsView: View {
    @AppStorage(WASILQuoteTemplateStore.enabledKey) private var isEnabled = false
    @AppStorage(WASILQuoteTemplateStore.nameKey) private var templateName = ""
    @AppStorage(WASILQuoteTemplateStore.topMarginKey) private var topMargin: Double = 165
    @AppStorage(WASILQuoteTemplateStore.bottomMarginKey) private var bottomMargin: Double = 95
    @AppStorage(WASILQuoteTemplateStore.sideMarginKey) private var sideMargin: Double = 40
    @AppStorage(WASILQuoteTemplateStore.languageKey) private var languageMode = "auto"
    @AppStorage(WASILQuoteTemplateStore.repeatBackgroundKey) private var repeatBG = true

    @State private var hasTemplate = WASILQuoteTemplateStore.hasTemplate
    @State private var acroFieldCount = WASILQuoteTemplateStore.detectAcroFormFieldCount()
    @State private var stampImage: UIImage? = WASILQuoteTemplateStore.loadStamp()

    @State private var showingFileImporter = false
    @State private var selectedTemplatePhoto: PhotosPickerItem?
    @State private var selectedStampPhoto: PhotosPickerItem?
    @State private var previewPDFData: Data?
    @State private var showingFullPreview = false
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        WASILIconTile(
                            systemImage: hasTemplate ? "doc.badge.checkmark" : "doc.badge.plus",
                            color: hasTemplate ? WASILTheme.success : WASILTheme.accent,
                            size: 46
                        )
                        VStack(alignment: .leading, spacing: 3) {
                            Text(hasTemplate ? (templateName.isEmpty ? String(localized: "Company Quotation Form") : templateName) : String(localized: "No Company Form Saved"))
                                .font(.subheadline.weight(.bold))
                                .lineLimit(1)
                            if hasTemplate {
                                Text(acroFieldCount > 0
                                    ? String(localized: "Interactive PDF form (\(acroFieldCount) fillable fields detected)")
                                    : String(localized: "Saved as your official quotation letterhead"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                Text("Upload your company's official PDF or letterhead photo once—WASIL will fill it automatically on every quotation.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 4)

                    if hasTemplate {
                        Toggle("Use Company Form Automatically", isOn: $isEnabled)
                    }
                }
            } header: {
                Text("Official Company Form")
            }

            Section("Upload / Replace Form") {
                Button {
                    showingFileImporter = true
                } label: {
                    Label("Upload Company PDF or Image", systemImage: "folder.badge.plus")
                }

                PhotosPicker(selection: $selectedTemplatePhoto, matching: .images) {
                    Label("Choose Letterhead from Photos", systemImage: "photo.on.rectangle")
                }

                if hasTemplate {
                    Button(role: .destructive) {
                        WASILQuoteTemplateStore.clearTemplate()
                        hasTemplate = false
                        acroFieldCount = 0
                        previewPDFData = nil
                    } label: {
                        Label("Remove Company Form", systemImage: "trash")
                    }
                }
            }

            if hasTemplate {
                Section("Company Stamp / Signature (Optional)") {
                    HStack(spacing: 14) {
                        if let stampImage {
                            Image(uiImage: stampImage)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 56, height: 56)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        } else {
                            WASILIconTile(systemImage: "signature", color: WASILTheme.info, size: 56)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            PhotosPicker(selection: $selectedStampPhoto, matching: .images) {
                                Label(stampImage == nil ? "Add Stamp / Signature" : "Change Stamp / Signature", systemImage: "photo")
                                    .font(.subheadline.weight(.semibold))
                            }
                            if stampImage != nil {
                                Button(role: .destructive) {
                                    WASILQuoteTemplateStore.clearStamp()
                                    stampImage = nil
                                    refreshPreview()
                                } label: {
                                    Text("Remove Stamp")
                                        .font(.caption)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Form Alignment & Margins") {
                    Picker("Filled Text Language", selection: $languageMode) {
                        Text("Match App").tag("auto")
                        Text("العربية").tag("ar")
                        Text("English").tag("en")
                    }
                    .pickerStyle(.segmented)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Header Space (Top)")
                            Spacer()
                            Text("\(Int(topMargin)) pt")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $topMargin, in: 50...340, step: 5)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Footer Space (Bottom)")
                            Spacer()
                            Text("\(Int(bottomMargin)) pt")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $bottomMargin, in: 40...240, step: 5)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Side Margins")
                            Spacer()
                            Text("\(Int(sideMargin)) pt")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $sideMargin, in: 20...72, step: 2)
                    }

                    Toggle("Repeat letterhead on extra pages", isOn: $repeatBG)
                }

                Section("Live Filled Preview") {
                    if let previewPDFData {
                        WASILPDFKitPreviewView(data: previewPDFData)
                            .frame(height: 360)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(WASILTheme.border, lineWidth: 1)
                            )

                        Button {
                            showingFullPreview = true
                        } label: {
                            Label("Open Full-Screen Preview", systemImage: "arrow.up.left.and.arrow.down.right")
                        }
                    }
                }
            }
        }
        .navigationTitle("Quotation Template")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { refreshPreview() }
        .onChange(of: topMargin) { _, _ in refreshPreview() }
        .onChange(of: bottomMargin) { _, _ in refreshPreview() }
        .onChange(of: sideMargin) { _, _ in refreshPreview() }
        .onChange(of: languageMode) { _, _ in refreshPreview() }
        .onChange(of: repeatBG) { _, _ in refreshPreview() }
        .fileImporter(
            isPresented: $showingFileImporter,
            allowedContentTypes: [.pdf, .image],
            allowsMultipleSelection: false
        ) { result in
            handleTemplateFile(result)
        }
        .onChange(of: selectedTemplatePhoto) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let img = UIImage(data: data) {
                    do {
                        try WASILQuoteTemplateStore.saveTemplateImage(img, displayName: "Company-Letterhead.pdf")
                        hasTemplate = true
                        acroFieldCount = 0
                        refreshPreview()
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
                selectedTemplatePhoto = nil
            }
        }
        .onChange(of: selectedStampPhoto) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let img = UIImage(data: data) {
                    WASILQuoteTemplateStore.saveStamp(img)
                    stampImage = WASILQuoteTemplateStore.loadStamp()
                    refreshPreview()
                }
                selectedStampPhoto = nil
            }
        }
        .sheet(isPresented: $showingFullPreview) {
            if let previewPDFData {
                WASILPDFPreviewSheet(title: "Sample Filled Quotation", pdfData: previewPDFData, shareURL: nil)
            }
        }
        .alert("Quotation Template", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func handleTemplateFile(_ result: Result<[URL], Error>) {
        do {
            let urls = try result.get()
            guard let url = urls.first else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let fields = try WASILQuoteTemplateStore.saveTemplate(from: url)
            hasTemplate = true
            acroFieldCount = fields
            refreshPreview()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func refreshPreview() {
        guard WASILQuoteTemplateStore.hasTemplate else {
            previewPDFData = nil
            return
        }
        previewPDFData = WASILQuoteTemplateFiller.makeSamplePreviewPDF()
    }
}
