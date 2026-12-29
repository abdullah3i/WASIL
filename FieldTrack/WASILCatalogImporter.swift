import SwiftUI
import SwiftData
import Foundation
import UniformTypeIdentifiers
import PDFKit
import Vision
import Compression
import PhotosUI
import UIKit
import CoreGraphics

// MARK: - Imported Product Draft

nonisolated struct ImportedProductDraft: Identifiable, Sendable {
    let id: UUID
    var isSelected: Bool
    var name: String
    var priceText: String
    var sku: String
    var category: String
    var notes: String
    var imageData: Data?
    var sourceHint: String

    init(
        id: UUID = UUID(),
        isSelected: Bool = true,
        name: String,
        unitPrice: Double = 0,
        sku: String = "",
        category: String = "",
        notes: String = "",
        imageData: Data? = nil,
        sourceHint: String = ""
    ) {
        self.id = id
        self.isSelected = isSelected
        self.name = name
        if unitPrice > 0 {
            self.priceText = unitPrice.truncatingRemainder(dividingBy: 1) == 0
                ? String(format: "%.0f", unitPrice)
                : String(format: "%.2f", unitPrice)
        } else {
            self.priceText = ""
        }
        self.sku = sku
        self.category = category
        self.notes = notes
        self.imageData = imageData
        self.sourceHint = sourceHint
    }

    var parsedPrice: Double {
        let trimmed = priceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        return WASILCatalogParser.extractPrice(from: trimmed) ?? 0
    }
}

nonisolated struct CatalogImportResult: Sendable {
    let fileName: String
    let formatLabel: String
    let drafts: [ImportedProductDraft]
    let warningMessage: String?
}

// MARK: - Pure-Swift ZIP Archive Reader (Powers .xlsx & .docx natively with zero external dependencies)

nonisolated struct WASILZipReader: Sendable {
    struct Entry: Sendable {
        let name: String
        let compressionMethod: UInt16
        let compressedSize: Int
        let uncompressedSize: Int
        let localHeaderOffset: Int
    }

    private let data: Data
    let entries: [String: Entry]

    init?(data: Data) {
        self.data = data
        guard data.count >= 22 else { return nil }

        // Find End of Central Directory (0x06054b50) scanning backward from end
        let maxSearch = min(data.count - 22, 65557)
        var eocdOffset: Int? = nil
        for i in stride(from: data.count - 22, through: max(0, data.count - 22 - maxSearch), by: -1) {
            if data[i] == 0x50 && data[i + 1] == 0x4B && data[i + 2] == 0x05 && data[i + 3] == 0x06 {
                eocdOffset = i
                break
            }
        }
        guard let eocd = eocdOffset else { return nil }

        let totalEntries = Int(Self.readUInt16(data, at: eocd + 10))
        let cdOffset = Int(Self.readUInt32(data, at: eocd + 16))
        guard cdOffset >= 0 && cdOffset < data.count else { return nil }

        var map: [String: Entry] = [:]
        var cursor = cdOffset
        for _ in 0..<totalEntries {
            guard cursor + 46 <= data.count,
                  data[cursor] == 0x50 && data[cursor + 1] == 0x4B &&
                  data[cursor + 2] == 0x01 && data[cursor + 3] == 0x02 else { break }

            let method = Self.readUInt16(data, at: cursor + 10)
            let compSize = Int(Self.readUInt32(data, at: cursor + 20))
            let uncompSize = Int(Self.readUInt32(data, at: cursor + 24))
            let nameLen = Int(Self.readUInt16(data, at: cursor + 28))
            let extraLen = Int(Self.readUInt16(data, at: cursor + 30))
            let commentLen = Int(Self.readUInt16(data, at: cursor + 32))
            let localOffset = Int(Self.readUInt32(data, at: cursor + 42))

            let nameStart = cursor + 46
            let nameEnd = nameStart + nameLen
            guard nameEnd <= data.count else { break }

            let name = String(data: data[nameStart..<nameEnd], encoding: .utf8) ?? ""
            map[name] = Entry(
                name: name,
                compressionMethod: method,
                compressedSize: compSize,
                uncompressedSize: uncompSize,
                localHeaderOffset: localOffset
            )
            cursor = nameEnd + extraLen + commentLen
        }
        self.entries = map
    }

    func extract(_ path: String) -> Data? {
        let normalized = path.hasPrefix("/") ? String(path.dropFirst()) : path
        guard let entry = entries[normalized] else { return nil }
        let lh = entry.localHeaderOffset
        guard lh + 30 <= data.count,
              data[lh] == 0x50 && data[lh + 1] == 0x4B &&
              data[lh + 2] == 0x03 && data[lh + 3] == 0x04 else { return nil }

        let nameLen = Int(Self.readUInt16(data, at: lh + 26))
        let extraLen = Int(Self.readUInt16(data, at: lh + 28))
        let payloadStart = lh + 30 + nameLen + extraLen
        let payloadEnd = payloadStart + entry.compressedSize
        guard payloadStart >= 0 && payloadEnd <= data.count else { return nil }

        let slice = data.subdata(in: payloadStart..<payloadEnd)
        if entry.compressionMethod == 0 {
            return slice
        } else if entry.compressionMethod == 8 {
            return Self.inflateRawDeflate(slice, expectedSize: entry.uncompressedSize)
        }
        return nil
    }

    func entryNames(matching prefix: String) -> [String] {
        entries.keys.filter { $0.hasPrefix(prefix) }.sorted()
    }

    private static func readUInt16(_ data: Data, at offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private static func readUInt32(_ data: Data, at offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }

    private static func inflateRawDeflate(_ compressed: Data, expectedSize: Int) -> Data? {
        guard !compressed.isEmpty else { return Data() }
        var dstCapacity = max(expectedSize + 256, compressed.count * 4, 4096)
        for _ in 0..<5 {
            var dst = Data(count: dstCapacity)
            let decodedCount: Int = compressed.withUnsafeBytes { srcBuf in
                guard let srcPtr = srcBuf.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return dst.withUnsafeMutableBytes { dstBuf in
                    guard let dstPtr = dstBuf.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                    return compression_decode_buffer(dstPtr, dstCapacity, srcPtr, compressed.count, nil, COMPRESSION_ZLIB)
                }
            }
            if decodedCount > 0 && decodedCount < dstCapacity {
                dst.count = decodedCount
                return dst
            }
            if decodedCount == dstCapacity {
                dstCapacity *= 2
                continue
            }
            return nil
        }
        return nil
    }
}

// MARK: - Universal Offline Catalog Parser Engine

nonisolated enum WASILCatalogParser {

    static func parseFile(at url: URL) async -> CatalogImportResult {
        let fileName = url.lastPathComponent
        let ext = url.pathExtension.lowercased()

        guard let rawData = try? Data(contentsOf: url) else {
            return CatalogImportResult(
                fileName: fileName,
                formatLabel: ext.uppercased(),
                drafts: [],
                warningMessage: "Could not read file data."
            )
        }

        switch ext {
        case "pdf":
            return await parsePDF(data: rawData, fileName: fileName)
        case "xlsx", "xlsm":
            return parseXLSX(data: rawData, fileName: fileName)
        case "docx":
            return parseDOCX(data: rawData, fileName: fileName)
        case "csv", "tsv":
            return parseDelimitedText(data: rawData, fileName: fileName, defaultDelimiter: ext == "tsv" ? "\t" : nil)
        case "txt", "md", "json":
            return parsePlainOrJSON(data: rawData, fileName: fileName, ext: ext)
        case "png", "jpg", "jpeg", "heic", "heif", "webp", "bmp", "tif", "tiff":
            return await parseImageData(rawData, fileName: fileName)
        default:
            // Universal fallback: try ZIP (Office), PDF magic bytes, Image, or NSAttributedString (RTF/DOC/HTML)
            if rawData.starts(with: [0x25, 0x50, 0x44, 0x46]) { // %PDF
                return await parsePDF(data: rawData, fileName: fileName)
            }
            if let zip = WASILZipReader(data: rawData) {
                if zip.entries["word/document.xml"] != nil {
                    return parseDOCX(data: rawData, fileName: fileName)
                }
                if !zip.entryNames(matching: "xl/worksheets/").isEmpty {
                    return parseXLSX(data: rawData, fileName: fileName)
                }
            }
            if UIImage(data: rawData) != nil {
                return await parseImageData(rawData, fileName: fileName)
            }
            return parseAttributedFallback(url: url, data: rawData, fileName: fileName, ext: ext)
        }
    }

    static func parseImageData(_ data: Data, fileName: String) async -> CatalogImportResult {
        guard let image = UIImage(data: data), let cgImage = image.cgImage else {
            return CatalogImportResult(fileName: fileName, formatLabel: "IMAGE", drafts: [], warningMessage: "Unsupported image format.")
        }
        let thumb = compressThumbnail(image)
        let lines = await recognizeTextLines(in: cgImage)
        var drafts = extractProductsFromTextLines(lines, sourceHint: "OCR")
        if drafts.count == 1 {
            drafts[0].imageData = thumb
        } else if drafts.isEmpty {
            let fallbackName = (fileName as NSString).deletingPathExtension
            drafts = [ImportedProductDraft(name: fallbackName.isEmpty ? "Scanned Product" : fallbackName, imageData: thumb, sourceHint: "Image")]
        } else {
            // Attach image thumbnail to the first item if single-item sheet, or keep optional
            if drafts.count <= 3 {
                for idx in drafts.indices {
                    drafts[idx].imageData = thumb
                }
            }
        }
        return CatalogImportResult(fileName: fileName, formatLabel: "IMAGE · OCR", drafts: drafts, warningMessage: nil)
    }

    // MARK: - 1. PDF Parser (PDFKit + Embedded XObject Images + Vision OCR fallback)

    private static func parsePDF(data: Data, fileName: String) async -> CatalogImportResult {
        guard let doc = PDFDocument(data: data) else {
            return CatalogImportResult(fileName: fileName, formatLabel: "PDF", drafts: [], warningMessage: "Could not open PDF document.")
        }

        let maxPages = min(doc.pageCount, 60)
        var allDrafts: [ImportedProductDraft] = []

        for pageIndex in 0..<maxPages {
            guard let page = doc.page(at: pageIndex) else { continue }
            let pageHint = "Page \(pageIndex + 1)"

            // 1) Extract embedded raster images directly from PDF XObjects
            var pageImages = extractEmbeddedImages(from: page)

            // 2) Extract text (or run Vision OCR if scanned/image-only PDF)
            var rawText = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if rawText.count < 12, let rendered = renderPDFPage(page, scale: 2.0), let cg = rendered.cgImage {
                let ocrLines = await recognizeTextLines(in: cg)
                rawText = ocrLines.joined(separator: "\n")
                if pageImages.isEmpty {
                    if let snap = compressThumbnail(rendered) {
                        pageImages.append(snap)
                    }
                }
            }

            let lines = rawText
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }

            var pageDrafts = extractProductsFromTextLines(lines, sourceHint: pageHint)

            // If a PDF page looks like a single-product datasheet (didn't match multi-row list), build 1 product card from page
            if pageDrafts.isEmpty && !lines.isEmpty {
                if let single = extractSingleCardProduct(from: lines, sourceHint: pageHint) {
                    pageDrafts = [single]
                }
            }

            // Pair extracted embedded images with page products
            if !pageImages.isEmpty && !pageDrafts.isEmpty {
                if pageDrafts.count == 1 {
                    pageDrafts[0].imageData = pageImages.first
                } else {
                    for idx in 0..<min(pageDrafts.count, pageImages.count) {
                        pageDrafts[idx].imageData = pageImages[idx]
                    }
                }
            }

            allDrafts.append(contentsOf: pageDrafts)
        }

        let warning: String? = doc.pageCount > maxPages
            ? "Processed first \(maxPages) of \(doc.pageCount) pages."
            : (allDrafts.isEmpty ? "No product lines were automatically detected. You can add rows manually below." : nil)

        return CatalogImportResult(fileName: fileName, formatLabel: "PDF (\(doc.pageCount)p)", drafts: allDrafts, warningMessage: warning)
    }

    private static func renderPDFPage(_ page: PDFPage, scale: CGFloat) -> UIImage? {
        let bounds = page.bounds(for: .mediaBox)
        guard bounds.width > 0 && bounds.height > 0 else { return nil }
        let targetSize = CGSize(width: min(bounds.width * scale, 1800), height: min(bounds.height * scale, 2400))
        let drawScale = min(targetSize.width / bounds.width, targetSize.height / bounds.height)
        let finalSize = CGSize(width: bounds.width * drawScale, height: bounds.height * drawScale)

        let renderer = UIGraphicsImageRenderer(size: finalSize)
        return renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: finalSize))
            ctx.cgContext.translateBy(x: 0, y: finalSize.height)
            ctx.cgContext.scaleBy(x: drawScale, y: -drawScale)
            page.draw(with: .mediaBox, to: ctx.cgContext)
        }
    }

    private static func extractEmbeddedImages(from page: PDFPage) -> [Data] {
        guard let pageRef = page.pageRef,
              let pageDict = pageRef.dictionary else { return [] }

        var resourcesDict: CGPDFDictionaryRef?
        guard CGPDFDictionaryGetDictionary(pageDict, "Resources", &resourcesDict),
              let resources = resourcesDict else { return [] }

        var xObjectsDict: CGPDFDictionaryRef?
        guard CGPDFDictionaryGetDictionary(resources, "XObject", &xObjectsDict),
              let xObjects = xObjectsDict else { return [] }

        final class Collector {
            var images: [Data] = []
        }

        let collector = Collector()
        let contextPtr = Unmanaged.passUnretained(collector).toOpaque()

        CGPDFDictionaryApplyFunction(xObjects, { _, object, info in
            guard let info else { return }
            let box = Unmanaged<Collector>.fromOpaque(info).takeUnretainedValue()
            guard box.images.count < 16 else { return }

            var stream: CGPDFStreamRef?
            guard CGPDFObjectGetValue(object, .stream, &stream), let pdfStream = stream,
                  let dict = CGPDFStreamGetDictionary(pdfStream) else { return }

            var subtype: UnsafePointer<CChar>?
            guard CGPDFDictionaryGetName(dict, "Subtype", &subtype),
                  let subtype, String(cString: subtype) == "Image" else { return }

            var width: CGPDFInteger = 0
            var height: CGPDFInteger = 0
            CGPDFDictionaryGetInteger(dict, "Width", &width)
            CGPDFDictionaryGetInteger(dict, "Height", &height)
            // Skip tiny bullets/logos and extreme thin bars
            guard width >= 64 && height >= 64 else { return }
            let aspect = Double(max(width, height)) / Double(max(min(width, height), 1))
            guard aspect < 5.5 else { return }

            var format: CGPDFDataFormat = .raw
            guard let cfData = CGPDFStreamCopyData(pdfStream, &format) else { return }
            let raw = cfData as Data

            if format == .jpegEncoded || format == .JPEG2000 {
                if let img = UIImage(data: raw), let thumb = WASILCatalogParser.compressThumbnail(img) {
                    box.images.append(thumb)
                }
            } else if format == .raw {
                var bpc: CGPDFInteger = 8
                CGPDFDictionaryGetInteger(dict, "BitsPerComponent", &bpc)
                guard bpc == 8 else { return }
                let pixelCount = width * height
                let bytesPerPixel = raw.count / max(pixelCount, 1)
                guard bytesPerPixel == 3 || bytesPerPixel == 1 || bytesPerPixel == 4 else { return }
                let colorSpace: CGColorSpace = bytesPerPixel == 1 ? CGColorSpaceCreateDeviceGray() : CGColorSpaceCreateDeviceRGB()
                let bitmapInfo: CGBitmapInfo = bytesPerPixel == 4
                    ? CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue)
                    : CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue)
                if let provider = CGDataProvider(data: raw as CFData),
                   let cgImg = CGImage(
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bitsPerPixel: bytesPerPixel * 8,
                    bytesPerRow: width * bytesPerPixel,
                    space: colorSpace,
                    bitmapInfo: bitmapInfo,
                    provider: provider,
                    decode: nil,
                    shouldInterpolate: true,
                    intent: .defaultIntent
                   ) {
                    let uiImg = UIImage(cgImage: cgImg)
                    if let thumb = WASILCatalogParser.compressThumbnail(uiImg) {
                        box.images.append(thumb)
                    }
                }
            }
        }, contextPtr)

        return collector.images
    }

    // MARK: - 2. Excel (.xlsx) Parser (SharedStrings + Worksheets + Embedded Drawing Images)

    private static func parseXLSX(data: Data, fileName: String) -> CatalogImportResult {
        guard let zip = WASILZipReader(data: data) else {
            return CatalogImportResult(fileName: fileName, formatLabel: "EXCEL", drafts: [], warningMessage: "Invalid Excel (.xlsx) archive.")
        }

        // 1) Shared Strings
        let sharedStrings: [String]
        if let ssData = zip.extract("xl/sharedStrings.xml") {
            sharedStrings = XLSXSharedStringsParser.parse(ssData)
        } else {
            sharedStrings = []
        }

        // 2) Embedded Images mapped by 0-based row index (xl/drawings/drawing1.xml + rels)
        let rowImages = extractXLSXRowImages(zip: zip)

        // 3) Parse Worksheets
        let sheetPaths = zip.entryNames(matching: "xl/worksheets/sheet")
            .filter { $0.hasSuffix(".xml") }

        var allDrafts: [ImportedProductDraft] = []
        for (sheetIdx, path) in sheetPaths.enumerated() {
            guard let xmlData = zip.extract(path) else { continue }
            let rows = XLSXSheetParser.parse(xmlData, sharedStrings: sharedStrings)
            let sheetDrafts = mapTableRowsToDrafts(
                rows,
                rowImages: sheetIdx == 0 ? rowImages : [:],
                sourcePrefix: sheetPaths.count > 1 ? "Sheet \(sheetIdx + 1) · Row" : "Row"
            )
            allDrafts.append(contentsOf: sheetDrafts)
        }

        return CatalogImportResult(
            fileName: fileName,
            formatLabel: "EXCEL (.xlsx)",
            drafts: allDrafts,
            warningMessage: allDrafts.isEmpty ? "No product rows detected in this workbook." : nil
        )
    }

    private static func extractXLSXRowImages(zip: WASILZipReader) -> [Int: Data] {
        var result: [Int: Data] = [:]
        let drawingPaths = zip.entryNames(matching: "xl/drawings/drawing").filter { $0.hasSuffix(".xml") }
        guard let drawingPath = drawingPaths.first, let drawingData = zip.extract(drawingPath) else { return result }

        let drawingName = (drawingPath as NSString).lastPathComponent
        let relsPath = "xl/drawings/_rels/\(drawingName).rels"
        guard let relsData = zip.extract(relsPath) else { return result }

        let relMap = OOXMLRelsParser.parse(relsData) // rId -> "../media/image1.png"
        let anchors = XLSXDrawingParser.parse(drawingData) // [(row: Int, rId: String)]

        for anchor in anchors {
            guard let target = relMap[anchor.rId] else { continue }
            let cleanTarget = target.replacingOccurrences(of: "../", with: "xl/")
            let path = cleanTarget.hasPrefix("xl/") ? cleanTarget : "xl/media/\((target as NSString).lastPathComponent)"
            if let imgBytes = zip.extract(path), let img = UIImage(data: imgBytes), let thumb = compressThumbnail(img) {
                if result[anchor.row] == nil {
                    result[anchor.row] = thumb
                }
            }
        }
        return result
    }

    // MARK: - 3. Word (.docx) Parser (Tables + Embedded Images + Paragraphs)

    private static func parseDOCX(data: Data, fileName: String) -> CatalogImportResult {
        guard let zip = WASILZipReader(data: data),
              let docXML = zip.extract("word/document.xml") else {
            return CatalogImportResult(fileName: fileName, formatLabel: "WORD", drafts: [], warningMessage: "Invalid Word (.docx) archive.")
        }

        // Map rId -> compressed thumbnail image bytes
        var mediaByRelID: [String: Data] = [:]
        if let relsData = zip.extract("word/_rels/document.xml.rels") {
            let rels = OOXMLRelsParser.parse(relsData)
            for (rId, target) in rels {
                let path = target.hasPrefix("word/") ? target : "word/\(target)"
                if let bytes = zip.extract(path), let img = UIImage(data: bytes), let thumb = compressThumbnail(img) {
                    mediaByRelID[rId] = thumb
                }
            }
        }

        let parsed = DOCXDocumentParser.parse(docXML)
        var drafts: [ImportedProductDraft] = []

        // A) Prefer tables (most Word price lists / product catalogs use tables)
        for (tableIdx, table) in parsed.tables.enumerated() {
            var rows: [[String]] = []
            var rowImages: [Int: Data] = [:]
            for (rIdx, row) in table.enumerated() {
                rows.append(row.cells)
                if let rId = row.imageRelID, let img = mediaByRelID[rId] {
                    rowImages[rIdx] = img
                }
            }
            let prefix = parsed.tables.count > 1 ? "Table \(tableIdx + 1) · Row" : "Row"
            drafts.append(contentsOf: mapTableRowsToDrafts(rows, rowImages: rowImages, sourcePrefix: prefix))
        }

        // B) If no tables produced products, parse paragraphs + inline images
        if drafts.isEmpty {
            let lines = parsed.paragraphs.map(\.text).filter { !$0.isEmpty }
            drafts = extractProductsFromTextLines(lines, sourceHint: "Word")
            let orderedImages = parsed.paragraphs.compactMap { $0.imageRelID.flatMap { mediaByRelID[$0] } }
            if !orderedImages.isEmpty && !drafts.isEmpty {
                for idx in 0..<min(drafts.count, orderedImages.count) {
                    drafts[idx].imageData = orderedImages[idx]
                }
            }
        }

        return CatalogImportResult(
            fileName: fileName,
            formatLabel: "WORD (.docx)",
            drafts: drafts,
            warningMessage: drafts.isEmpty ? "No product rows detected in this Word document." : nil
        )
    }

    // MARK: - 4. CSV / TSV / Plain Text / JSON Parser

    private static func parseDelimitedText(data: Data, fileName: String, defaultDelimiter: Character?) -> CatalogImportResult {
        let text = decodeTextBestEffort(data)
        let delimiter = defaultDelimiter ?? detectDelimiter(in: text)
        let rows = parseCSVRows(text, delimiter: delimiter)
        let drafts = mapTableRowsToDrafts(rows, rowImages: [:], sourcePrefix: "Row")
        return CatalogImportResult(
            fileName: fileName,
            formatLabel: delimiter == "\t" ? "TSV" : "CSV",
            drafts: drafts,
            warningMessage: drafts.isEmpty ? "No product rows detected in this CSV file." : nil
        )
    }

    private static func parsePlainOrJSON(data: Data, fileName: String, ext: String) -> CatalogImportResult {
        if ext == "json",
           let json = try? JSONSerialization.jsonObject(with: data) {
            let list: [[String: Any]]
            if let arr = json as? [[String: Any]] {
                list = arr
            } else if let dict = json as? [String: Any],
                      let arr = (dict["products"] ?? dict["items"] ?? dict["catalog"]) as? [[String: Any]] {
                list = arr
            } else {
                list = []
            }
            if !list.isEmpty {
                let drafts: [ImportedProductDraft] = list.enumerated().compactMap { idx, item in
                    let name = (item["name"] ?? item["title"] ?? item["product"] ?? item["الاسم"] ?? item["المنتج"]) as? String ?? ""
                    let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !cleanName.isEmpty else { return nil }
                    let priceVal: Double = {
                        if let d = item["unitPrice"] as? Double ?? item["price"] as? Double { return d }
                        if let i = item["unitPrice"] as? Int ?? item["price"] as? Int { return Double(i) }
                        if let s = (item["unitPrice"] ?? item["price"] ?? item["السعر"]) as? String {
                            return Self.extractPrice(from: s) ?? 0
                        }
                        return 0
                    }()
                    let sku = (item["sku"] ?? item["code"] ?? item["الرمز"]) as? String ?? ""
                    let category = (item["category"] ?? item["الفئة"]) as? String ?? ""
                    let notes = (item["notes"] ?? item["description"] ?? item["الوصف"]) as? String ?? ""
                    return ImportedProductDraft(name: cleanName, unitPrice: priceVal, sku: sku, category: category, notes: notes, sourceHint: "JSON #\(idx + 1)")
                }
                return CatalogImportResult(fileName: fileName, formatLabel: "JSON", drafts: drafts, warningMessage: nil)
            }
        }

        let text = decodeTextBestEffort(data)
        // If text looks tabular (commas/tabs/semicolons consistently), parse as CSV
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let tabOrCommaCount = lines.prefix(8).filter { $0.contains("\t") || $0.contains(",") || $0.contains(";") }.count
        if lines.count >= 2 && tabOrCommaCount >= max(2, lines.prefix(8).count / 2) {
            return parseDelimitedText(data: data, fileName: fileName, defaultDelimiter: nil)
        }

        let drafts = extractProductsFromTextLines(lines, sourceHint: "Text")
        return CatalogImportResult(fileName: fileName, formatLabel: "TEXT", drafts: drafts, warningMessage: nil)
    }

    private static func parseAttributedFallback(url: URL, data: Data, fileName: String, ext: String) -> CatalogImportResult {
        var text = ""
        if let attr = try? NSAttributedString(url: url, options: [:], documentAttributes: nil) {
            text = attr.string
        } else {
            text = decodeTextBestEffort(data)
        }
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let drafts = extractProductsFromTextLines(lines, sourceHint: ext.isEmpty ? "File" : ext.uppercased())
        return CatalogImportResult(
            fileName: fileName,
            formatLabel: ext.isEmpty ? "FILE" : ext.uppercased(),
            drafts: drafts,
            warningMessage: drafts.isEmpty ? "Could not automatically extract structured rows from this file format. Try saving it as PDF, Word (.docx), Excel (.xlsx), or CSV." : nil
        )
    }

    // MARK: - Smart Table Column Mapping (Arabic + English)

    private static func mapTableRowsToDrafts(_ rawRows: [[String]], rowImages: [Int: Data], sourcePrefix: String) -> [ImportedProductDraft] {
        // Keep original row index so Excel/Word rowImages stay aligned!
        let indexedRows: [(rowIndex: Int, cells: [String])] = rawRows.enumerated().compactMap { idx, cells in
            let cleaned = cells.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            guard cleaned.contains(where: { !$0.isEmpty }) else { return nil }
            return (idx, cleaned)
        }
        guard !indexedRows.isEmpty else { return [] }

        var nameCol: Int?
        var priceCol: Int?
        var skuCol: Int?
        var categoryCol: Int?
        var notesCol: Int?
        var headerPos: Int?

        // Scan top 5 rows for Arabic/English column headers
        for pos in 0..<min(5, indexedRows.count) {
            let cells = indexedRows[pos].cells.map { $0.lowercased() }
            var foundAny = false
            for (cIdx, h) in cells.enumerated() {
                if nameCol == nil && matchesAny(h, ["name", "product", "item", "title", "device", "equipment", "الاسم", "اسم المنتج", "المنتج", "الصنف", "الجهاز", "البيان"]) {
                    nameCol = cIdx; foundAny = true
                } else if priceCol == nil && matchesAny(h, ["price", "cost", "sar", "amount", "rate", "unit", "السعر", "سعر", "التكلفة", "القيمة", "ريال", "المبلغ"]) {
                    priceCol = cIdx; foundAny = true
                } else if skuCol == nil && matchesAny(h, ["sku", "code", "part", "model", "ref", "id", "barcode", "الرمز", "الكود", "الموديل", "رقم الصنف", "الرقم التسلسلي"]) {
                    skuCol = cIdx; foundAny = true
                } else if categoryCol == nil && matchesAny(h, ["category", "type", "group", "dept", "brand", "الفئة", "التصنيف", "القسم", "المجموعة", "النوع", "الشركة"]) {
                    categoryCol = cIdx; foundAny = true
                } else if notesCol == nil && matchesAny(h, ["note", "desc", "spec", "detail", "ملاحظ", "وصف", "مواصفات", "تفاصيل"]) {
                    notesCol = cIdx; foundAny = true
                }
            }
            if foundAny && (nameCol != nil || priceCol != nil) {
                headerPos = pos
                break
            }
        }

        let startPos = (headerPos ?? -1) + 1
        guard startPos < indexedRows.count else { return [] }

        // If no explicit header was found, infer columns from data rows
        if nameCol == nil {
            let sample = indexedRows[startPos..<min(indexedRows.count, startPos + 10)]
            let maxCols = sample.map(\.cells.count).max() ?? 0
            var bestTextCol = 0
            var bestTextScore = -1
            for col in 0..<maxCols {
                var textScore = 0
                var numericScore = 0
                for row in sample where col < row.cells.count {
                    let v = row.cells[col]
                    guard !v.isEmpty else { continue }
                    if extractPrice(from: v) != nil && v.count <= 18 {
                        numericScore += 1
                    } else if v.count >= 3 && !isPureIndexNumber(v) {
                        textScore += v.count
                    }
                }
                if textScore > bestTextScore {
                    bestTextScore = textScore
                    bestTextCol = col
                }
                if priceCol == nil && numericScore >= max(1, sample.count / 2) && col != bestTextCol {
                    priceCol = col
                }
            }
            nameCol = bestTextCol
        }

        var drafts: [ImportedProductDraft] = []
        for pos in startPos..<indexedRows.count {
            let (origRowIdx, cells) = indexedRows[pos]
            let name = cellValue(cells, at: nameCol)
            guard !name.isEmpty, !isPureIndexNumber(name) else { continue }
            // Skip subtotal / total footer rows
            let lowerName = name.lowercased()
            if matchesAny(lowerName, ["total", "subtotal", "grand total", "الإجمالي", "المجموع"]) && cells.count <= 4 {
                continue
            }

            var price: Double = 0
            if let pCol = priceCol {
                price = extractPrice(from: cellValue(cells, at: pCol)) ?? 0
            } else {
                // Scan other columns for a price-like number
                for (cIdx, val) in cells.enumerated() where cIdx != nameCol && cIdx != skuCol {
                    if let p = extractPrice(from: val), p > 0 {
                        price = p
                        break
                    }
                }
            }

            let sku = cellValue(cells, at: skuCol)
            let category = cellValue(cells, at: categoryCol)
            let notes = cellValue(cells, at: notesCol)
            let img = rowImages[origRowIdx]

            drafts.append(ImportedProductDraft(
                name: name,
                unitPrice: price,
                sku: sku,
                category: category,
                notes: notes,
                imageData: img,
                sourceHint: "\(sourcePrefix) \(origRowIdx + 1)"
            ))
        }
        return drafts
    }

    // MARK: - Smart Free-Text / PDF / OCR Product Extractor

    private static func extractProductsFromTextLines(_ lines: [String], sourceHint: String) -> [ImportedProductDraft] {
        var drafts: [ImportedProductDraft] = []
        var pendingName: String?
        var pendingSKU: String = ""

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard line.count >= 2 else { continue }
            if isNoiseLine(line) { continue }

            // Check if this line itself contains a price + product name (e.g. "Dental X-Ray Sensor  14,500 SAR" or "جهاز تعقيم مركزي - 25000 ريال")
            if let match = findPriceMatch(in: line) {
                let remaining = removeRange(match.range, from: line)
                    .replacingOccurrences(of: "|", with: " ")
                    .replacingOccurrences(of: "—", with: " ")
                    .replacingOccurrences(of: "–", with: " ")
                    .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "-:•·/")))

                let (cleanName, detectedSKU) = splitNameAndSKU(remaining)
                if cleanName.count >= 2 && !isPureIndexNumber(cleanName) {
                    drafts.append(ImportedProductDraft(
                        name: cleanName,
                        unitPrice: match.price,
                        sku: detectedSKU.isEmpty ? pendingSKU : detectedSKU,
                        sourceHint: sourceHint
                    ))
                    pendingName = nil
                    pendingSKU = ""
                } else if let prevName = pendingName, prevName.count >= 2 {
                    drafts.append(ImportedProductDraft(
                        name: prevName,
                        unitPrice: match.price,
                        sku: pendingSKU,
                        sourceHint: sourceHint
                    ))
                    pendingName = nil
                    pendingSKU = ""
                }
            } else {
                // Might be a SKU line or a product title line preceding a price line
                if let skuOnly = extractStandaloneSKU(from: line) {
                    pendingSKU = skuOnly
                } else if line.count >= 3 && line.count <= 95 && !isPureIndexNumber(line) {
                    let (cleanName, detectedSKU) = splitNameAndSKU(line)
                    pendingName = cleanName
                    if !detectedSKU.isEmpty { pendingSKU = detectedSKU }
                }
            }
        }
        return drafts
    }

    private static func extractSingleCardProduct(from lines: [String], sourceHint: String) -> ImportedProductDraft? {
        let useful = lines.filter { !isNoiseLine($0) && !isPureIndexNumber($0) }
        guard let title = useful.first(where: { $0.count >= 3 && $0.count <= 100 }) else { return nil }
        var price: Double = 0
        var sku = ""
        for line in useful {
            if price == 0, let m = findPriceMatch(in: line) { price = m.price }
            if sku.isEmpty, let s = extractStandaloneSKU(from: line) { sku = s }
        }
        let notes = useful.dropFirst().prefix(4).joined(separator: " · ")
        return ImportedProductDraft(name: title, unitPrice: price, sku: sku, notes: notes, sourceHint: sourceHint)
    }

    // MARK: - On-Device Vision OCR (Arabic + English)

    private static func recognizeTextLines(in cgImage: CGImage) async -> [String] {
        await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { req, _ in
                let observations = (req.results as? [VNRecognizedTextObservation]) ?? []
                // Sort top-to-bottom, grouping lines cleanly
                let sorted = observations.sorted { a, b in
                    if abs(a.boundingBox.midY - b.boundingBox.midY) > 0.018 {
                        return a.boundingBox.midY > b.boundingBox.midY
                    }
                    return a.boundingBox.minX < b.boundingBox.minX
                }
                var lines: [String] = []
                var currentY: CGFloat?
                var currentParts: [String] = []

                for obs in sorted {
                    guard let text = obs.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines),
                          !text.isEmpty else { continue }
                    if let cy = currentY, abs(obs.boundingBox.midY - cy) <= 0.018 {
                        currentParts.append(text)
                    } else {
                        if !currentParts.isEmpty {
                            lines.append(currentParts.joined(separator: "  "))
                        }
                        currentY = obs.boundingBox.midY
                        currentParts = [text]
                    }
                }
                if !currentParts.isEmpty {
                    lines.append(currentParts.joined(separator: "  "))
                }
                continuation.resume(returning: lines)
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["ar-SA", "en-US"]
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(returning: [])
            }
        }
    }

    // MARK: - Helper Utilities

    private static func compressThumbnail(_ image: UIImage) -> Data? {
        let maxSide: CGFloat = 512
        let size = image.size
        guard size.width > 0 && size.height > 0 else { return nil }
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: target)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.78)
    }

    private static func normalizeDigits(_ s: String) -> String {
        let arabicIndic: [Character: Character] = [
            "٠": "0", "١": "1", "٢": "2", "٣": "3", "٤": "4",
            "٥": "5", "٦": "6", "٧": "7", "٨": "8", "٩": "9",
            "۰": "0", "۱": "1", "۲": "2", "۳": "3", "۴": "4",
            "۵": "5", "۶": "6", "۷": "7", "۸": "8", "۹": "9",
            "٫": ".", "٬": ","
        ]
        return String(s.map { arabicIndic[$0] ?? $0 })
    }

    static func extractPrice(from text: String) -> Double? {
        let norm = normalizeDigits(text).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !norm.isEmpty else { return nil }
        // Strip currency labels
        let cleaned = norm
            .replacingOccurrences(of: "SAR", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "SR", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "USD", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "EUR", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "ريال سعودي", with: "")
            .replacingOccurrences(of: "ريال", with: "")
            .replacingOccurrences(of: "ر.س", with: "")
            .replacingOccurrences(of: "﷼", with: "")
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: "€", with: "")
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let val = Double(cleaned), val >= 0 && val < 100_000_000 else { return nil }
        return val
    }

    private static func findPriceMatch(in line: String) -> (price: Double, range: NSRange)? {
        let norm = normalizeDigits(line)
        let ns = norm as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        // Priority 1: Explicit currency + number or number + currency
        let currencyPatterns = [
            #"(?:SAR|SR|USD|EUR|﷼|\$|€|ر\.س|ريال)\s*([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)"#,
            #"([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)\s*(?:SAR|SR|USD|EUR|﷼|\$|€|ر\.س|ريال)"#
        ]
        for pat in currencyPatterns {
            if let regex = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]),
               let match = regex.firstMatch(in: norm, range: fullRange),
               match.numberOfRanges >= 2 {
                let numStr = ns.substring(with: match.range(at: 1)).replacingOccurrences(of: ",", with: "")
                if let val = Double(numStr), val > 0 && val < 50_000_000 {
                    return (val, match.range)
                }
            }
        }

        // Priority 2: Trailing decimal or thousands-formatted price at end of line (e.g. "Monitor Pro  12,500" or "Catheter  45.50")
        let trailingPattern = #"(?:^|[\s\-:|])([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{1,2})?|[0-9]+\.[0-9]{2}|[0-9]{2,6})\s*$"#
        if let regex = try? NSRegularExpression(pattern: trailingPattern),
           let match = regex.firstMatch(in: norm, range: fullRange),
           match.numberOfRanges >= 2 {
            let numStr = ns.substring(with: match.range(at: 1)).replacingOccurrences(of: ",", with: "")
            if let val = Double(numStr), val > 0 && val < 50_000_000 {
                // Avoid confusing bare years like 2024..2030 without currency or decimals
                if !(numStr.count == 4 && val >= 2020 && val <= 2035 && !numStr.contains(".")) {
                    return (val, match.range)
                }
            }
        }
        return nil
    }

    private static func removeRange(_ range: NSRange, from string: String) -> String {
        let norm = normalizeDigits(string) as NSString
        guard range.location != NSNotFound && range.location + range.length <= norm.length else { return string }
        let prefix = norm.substring(to: range.location)
        let suffix = norm.substring(from: range.location + range.length)
        return (prefix + " " + suffix).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func splitNameAndSKU(_ text: String) -> (String, String) {
        let ns = text as NSString
        let pattern = #"(?:SKU|CODE|REF|P/N|PART|MODEL|الكود|الرمز)[:#\s\-]*([A-Z0-9\-_]{3,20})"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
           match.numberOfRanges >= 2 {
            let sku = ns.substring(with: match.range(at: 1))
            let cleaned = removeRange(match.range, from: text)
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "()-:|")))
            return (cleaned, sku)
        }
        return (text.trimmingCharacters(in: .whitespacesAndNewlines), "")
    }

    private static func extractStandaloneSKU(from text: String) -> String? {
        let (_, sku) = splitNameAndSKU(text)
        if !sku.isEmpty { return sku }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"^[A-Z]{2,5}[-_]?[0-9]{2,8}[A-Z0-9\-]*$"#
        if trimmed.range(of: pattern, options: .regularExpression) != nil {
            return trimmed
        }
        return nil
    }

    private static func isPureIndexNumber(_ text: String) -> Bool {
        let norm = normalizeDigits(text).trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".#)")))
        return !norm.isEmpty && norm.allSatisfy(\.isNumber) && norm.count <= 4
    }

    private static func isNoiseLine(_ line: String) -> Bool {
        let lower = line.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.contains("www.") { return true }
        if matchesAny(lower, ["page ", "صفحة ", "price list", "قائمة الأسعار", "catalog", "كتالوج", "confidential", "all rights reserved"]) && line.count < 45 {
            return true
        }
        return false
    }

    private static func matchesAny(_ text: String, _ keywords: [String]) -> Bool {
        keywords.contains { text.contains($0) }
    }

    private static func cellValue(_ cells: [String], at index: Int?) -> String {
        guard let index, index >= 0 && index < cells.count else { return "" }
        return cells[index].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decodeTextBestEffort(_ data: Data) -> String {
        if var utf8 = String(data: data, encoding: .utf8) {
            if utf8.hasPrefix("\u{FEFF}") { utf8.removeFirst() }
            return utf8
        }
        if let utf16 = String(data: data, encoding: .utf16) { return utf16 }
        let winArabic = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.windowsArabic.rawValue)))
        if let ar = String(data: data, encoding: winArabic) { return ar }
        return String(decoding: data, as: UTF8.self)
    }

    private static func detectDelimiter(in text: String) -> Character {
        let firstLine = text.components(separatedBy: .newlines).first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) ?? ""
        let commas = firstLine.filter { $0 == "," }.count
        let semis = firstLine.filter { $0 == ";" }.count
        let tabs = firstLine.filter { $0 == "\t" }.count
        if tabs >= commas && tabs >= semis && tabs > 0 { return "\t" }
        if semis > commas { return ";" }
        return ","
    }

    private static func parseCSVRows(_ text: String, delimiter: Character) -> [[String]] {
        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var inQuotes = false
        let chars = Array(text)
        var i = 0

        while i < chars.count {
            let ch = chars[i]
            if inQuotes {
                if ch == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        currentField.append("\"")
                        i += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    currentField.append(ch)
                }
            } else {
                if ch == "\"" {
                    inQuotes = true
                } else if ch == delimiter {
                    currentRow.append(currentField)
                    currentField = ""
                } else if ch == "\r" || ch == "\n" {
                    if ch == "\r" && i + 1 < chars.count && chars[i + 1] == "\n" { i += 1 }
                    currentRow.append(currentField)
                    rows.append(currentRow)
                    currentRow = []
                    currentField = ""
                } else {
                    currentField.append(ch)
                }
            }
            i += 1
        }
        if !currentField.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentField)
            rows.append(currentRow)
        }
        return rows
    }
}

// MARK: - OOXML Helpers (XLSX & DOCX XML Parsers)

private nonisolated final class OOXMLRelsParser: NSObject, XMLParserDelegate {
    private var map: [String: String] = [:]

    static func parse(_ data: Data) -> [String: String] {
        let delegate = OOXMLRelsParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.map
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        if elementName == "Relationship",
           let id = attributeDict["Id"],
           let target = attributeDict["Target"] {
            map[id] = target
        }
    }
}

private nonisolated final class XLSXSharedStringsParser: NSObject, XMLParserDelegate {
    private var strings: [String] = []
    private var current = ""
    private var inT = false

    static func parse(_ data: Data) -> [String] {
        let delegate = XLSXSharedStringsParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.strings
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        if elementName == "si" { current = "" }
        else if elementName == "t" { inT = true }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inT { current.append(string) }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "t" { inT = false }
        else if elementName == "si" { strings.append(current) }
    }
}

private nonisolated final class XLSXSheetParser: NSObject, XMLParserDelegate {
    private let sharedStrings: [String]
    private var rows: [[String]] = []
    private var currentRowMap: [Int: String] = [:]
    private var currentColIndex = 0
    private var currentCellType = ""
    private var currentText = ""
    private var captureText = false

    init(sharedStrings: [String]) {
        self.sharedStrings = sharedStrings
    }

    static func parse(_ data: Data, sharedStrings: [String]) -> [[String]] {
        let delegate = XLSXSheetParser(sharedStrings: sharedStrings)
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.rows
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        switch elementName {
        case "row":
            currentRowMap = [:]
            currentColIndex = 0
        case "c":
            currentCellType = attributeDict["t"] ?? ""
            currentText = ""
            if let ref = attributeDict["r"] {
                currentColIndex = columnIndex(from: ref)
            }
        case "v", "t":
            captureText = true
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if captureText { currentText.append(string) }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        switch elementName {
        case "v", "t":
            captureText = false
        case "c":
            let value: String
            if currentCellType == "s", let idx = Int(currentText.trimmingCharacters(in: .whitespacesAndNewlines)),
               idx >= 0 && idx < sharedStrings.count {
                value = sharedStrings[idx]
            } else {
                value = currentText
            }
            currentRowMap[currentColIndex] = value
            currentColIndex += 1
        case "row":
            let maxCol = currentRowMap.keys.max() ?? -1
            if maxCol >= 0 {
                var arr = Array(repeating: "", count: maxCol + 1)
                for (col, val) in currentRowMap { arr[col] = val }
                rows.append(arr)
            } else {
                rows.append([])
            }
        default:
            break
        }
    }

    private func columnIndex(from cellRef: String) -> Int {
        var result = 0
        for scalar in cellRef.unicodeScalars {
            if scalar.value >= 65 && scalar.value <= 90 {
                result = result * 26 + Int(scalar.value - 64)
            } else if scalar.value >= 97 && scalar.value <= 122 {
                result = result * 26 + Int(scalar.value - 96)
            } else {
                break
            }
        }
        return max(0, result - 1)
    }
}

private nonisolated final class XLSXDrawingParser: NSObject, XMLParserDelegate {
    struct Anchor { let row: Int; let rId: String }
    private var anchors: [Anchor] = []
    private var inFrom = false
    private var inRow = false
    private var rowText = ""
    private var currentRow: Int?
    private var currentRelID: String?

    static func parse(_ data: Data) -> [Anchor] {
        let delegate = XLSXDrawingParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.anchors
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let local = elementName.components(separatedBy: ":").last ?? elementName
        if local == "twoCellAnchor" || local == "oneCellAnchor" {
            currentRow = nil
            currentRelID = nil
        } else if local == "from" {
            inFrom = true
        } else if local == "row" && inFrom {
            inRow = true
            rowText = ""
        } else if local == "blip" {
            if let rId = attributeDict["r:embed"] ?? attributeDict["embed"] {
                currentRelID = rId
            }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inRow { rowText.append(string) }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let local = elementName.components(separatedBy: ":").last ?? elementName
        if local == "row" && inRow {
            inRow = false
            currentRow = Int(rowText.trimmingCharacters(in: .whitespacesAndNewlines))
        } else if local == "from" {
            inFrom = false
        } else if local == "twoCellAnchor" || local == "oneCellAnchor" {
            if let r = currentRow, let rId = currentRelID {
                anchors.append(Anchor(row: r, rId: rId))
            }
        }
    }
}

private nonisolated final class DOCXDocumentParser: NSObject, XMLParserDelegate {
    struct TableRow {
        var cells: [String]
        var imageRelID: String?
    }
    struct Paragraph {
        var text: String
        var imageRelID: String?
    }
    struct Result {
        var tables: [[TableRow]]
        var paragraphs: [Paragraph]
    }

    private var tables: [[TableRow]] = []
    private var currentTable: [TableRow] = []
    private var currentRowCells: [String] = []
    private var currentRowImage: String?
    private var currentCellText = ""

    private var paragraphs: [Paragraph] = []
    private var currentParaText = ""
    private var currentParaImage: String?

    private var inTable = false
    private var inCell = false
    private var inText = false

    static func parse(_ data: Data) -> Result {
        let delegate = DOCXDocumentParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return Result(tables: delegate.tables, paragraphs: delegate.paragraphs)
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let local = elementName.components(separatedBy: ":").last ?? elementName
        switch local {
        case "tbl":
            inTable = true
            currentTable = []
        case "tr":
            currentRowCells = []
            currentRowImage = nil
        case "tc":
            inCell = true
            currentCellText = ""
        case "p":
            if !inTable {
                currentParaText = ""
                currentParaImage = nil
            }
        case "t":
            inText = true
        case "tab":
            if inCell { currentCellText.append(" ") } else { currentParaText.append("\t") }
        case "br":
            if inCell { currentCellText.append(" ") } else { currentParaText.append("\n") }
        case "blip":
            if let rId = attributeDict["r:embed"] ?? attributeDict["embed"] {
                if inTable {
                    if currentRowImage == nil { currentRowImage = rId }
                } else {
                    if currentParaImage == nil { currentParaImage = rId }
                }
            }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard inText else { return }
        if inCell {
            currentCellText.append(string)
        } else if !inTable {
            currentParaText.append(string)
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let local = elementName.components(separatedBy: ":").last ?? elementName
        switch local {
        case "t":
            inText = false
        case "p":
            if inCell {
                if !currentCellText.isEmpty && !currentCellText.hasSuffix(" ") {
                    currentCellText.append(" ")
                }
            } else if !inTable {
                let trimmed = currentParaText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty || currentParaImage != nil {
                    paragraphs.append(Paragraph(text: trimmed, imageRelID: currentParaImage))
                }
            }
        case "tc":
            inCell = false
            currentRowCells.append(currentCellText.trimmingCharacters(in: .whitespacesAndNewlines))
        case "tr":
            currentTable.append(TableRow(cells: currentRowCells, imageRelID: currentRowImage))
        case "tbl":
            inTable = false
            if !currentTable.isEmpty { tables.append(currentTable) }
        default:
            break
        }
    }
}

// MARK: - Interactive Catalog Import & Review Sheet

struct WASILCatalogImportSheet: View {
    enum DuplicatePolicy: String, CaseIterable, Identifiable {
        case updateExisting = "Update existing"
        case skipDuplicates = "Skip duplicates"
        case importAll = "Import all as new"
        var id: String { rawValue }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var existingProducts: [Product]

    @State private var showingFileImporter = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var editingPhotoDraftID: UUID?
    @State private var replacementPhotoItem: PhotosPickerItem?

    @State private var isParsing = false
    @State private var result: CatalogImportResult?
    @State private var drafts: [ImportedProductDraft] = []
    @State private var duplicatePolicy: DuplicatePolicy = .updateExisting
    @State private var errorMessage: String?

    private var selectedCount: Int {
        drafts.filter { $0.isSelected && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    }

    var body: some View {
        NavigationStack {
            Group {
                if isParsing {
                    VStack(spacing: 16) {
                        ProgressView()
                            .scaleEffect(1.2)
                            .tint(WASILTheme.accent)
                        Text("Analyzing catalog file...")
                            .font(.headline)
                            .foregroundStyle(WASILTheme.inkPrimary)
                        Text("Extracting product names, prices, SKUs, and embedded images offline.")
                            .font(.caption)
                            .foregroundStyle(WASILTheme.inkSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(WASILTheme.canvas)
                } else if result == nil {
                    pickerLandingView
                } else {
                    reviewDraftsView
                }
            }
            .navigationTitle("Import Product Catalog")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                if result != nil && !isParsing {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Import (\(selectedCount))") {
                            commitImport()
                        }
                        .disabled(selectedCount == 0)
                        .fontWeight(.semibold)
                    }
                }
            }
            .fileImporter(
                isPresented: $showingFileImporter,
                allowedContentTypes: [.item],
                allowsMultipleSelection: false
            ) { fileResult in
                handlePickedFile(fileResult)
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    isParsing = true
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        let parsed = await Task.detached(priority: .userInitiated) {
                            await WASILCatalogParser.parseImageData(data, fileName: "Catalog-Photo.jpg")
                        }.value
                        applyParsedResult(parsed)
                    } else {
                        isParsing = false
                        errorMessage = String(localized: "Could not read selected photo.")
                    }
                    selectedPhotoItem = nil
                }
            }
            .photosPicker(
                isPresented: Binding(
                    get: { editingPhotoDraftID != nil },
                    set: { if !$0 { editingPhotoDraftID = nil } }
                ),
                selection: $replacementPhotoItem,
                matching: .images
            )
            .onChange(of: replacementPhotoItem) { _, newItem in
                guard let newItem, let targetID = editingPhotoDraftID else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let img = UIImage(data: data),
                       let thumb = compressPickedImage(img),
                       let idx = drafts.firstIndex(where: { $0.id == targetID }) {
                        drafts[idx].imageData = thumb
                    }
                    replacementPhotoItem = nil
                    editingPhotoDraftID = nil
                }
            }
            .alert("Import", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    // MARK: - Landing Picker View

    private var pickerLandingView: some View {
        ScrollView {
            VStack(spacing: 16) {
                WASILCard(padding: 20) {
                    VStack(spacing: 14) {
                        WASILIconTile(systemImage: "doc.viewfinder.fill", color: WASILTheme.accent, size: 58)

                        Text("Import from Any Catalog File")
                            .font(.system(.title3, design: .rounded, weight: .bold))
                            .foregroundStyle(WASILTheme.inkPrimary)
                            .multilineTextAlignment(.center)

                        Text("Supports PDF brochures, Word (.docx), Excel (.xlsx), CSV, text lists, and price-list photos—automatically extracting product names, prices, SKUs, and embedded product images offline.")
                            .font(.subheadline)
                            .foregroundStyle(WASILTheme.inkSecondary)
                            .multilineTextAlignment(.center)

                        HStack(spacing: 8) {
                            formatPill("PDF", color: WASILTheme.danger)
                            formatPill("Word", color: WASILTheme.info)
                            formatPill("Excel", color: WASILTheme.success)
                            formatPill("CSV", color: WASILTheme.accent)
                            formatPill("Photo", color: WASILTheme.warning)
                        }
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity)
                }

                Button {
                    showingFileImporter = true
                } label: {
                    WASILCard(padding: 16) {
                        HStack(spacing: 14) {
                            WASILIconTile(systemImage: "folder.fill", color: WASILTheme.accent, size: 44)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Choose File (PDF / Word / Excel / CSV)")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(WASILTheme.inkPrimary)
                                Text("Pick from iCloud Drive, Google Drive, or On My iPhone")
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
                .buttonStyle(WASILPressButtonStyle())

                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    WASILCard(padding: 16) {
                        HStack(spacing: 14) {
                            WASILIconTile(systemImage: "photo.on.rectangle.angled", color: WASILTheme.info, size: 44)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Scan Price List from Photos")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(WASILTheme.inkPrimary)
                                Text("Extract Arabic & English product names and prices via OCR")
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
                .buttonStyle(WASILPressButtonStyle())
            }
            .padding(16)
            .wasilReadableWidth()
        }
        .background(WASILTheme.canvas.ignoresSafeArea())
    }

    // MARK: - Review & Edit Extracted Products View

    private var reviewDraftsView: some View {
        List {
            if let res = result {
                Section {
                    HStack(spacing: 12) {
                        WASILIconTile(systemImage: "doc.text.fill", color: WASILTheme.accent, size: 40)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(res.fileName)
                                .font(.subheadline.weight(.bold))
                                .lineLimit(1)
                            HStack(spacing: 8) {
                                WASILPillBadge(text: LocalizedStringKey(res.formatLabel), color: WASILTheme.accent)
                                Text("\(drafts.count) items detected")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button("Change") {
                            result = nil
                            drafts = []
                        }
                        .font(.caption.weight(.semibold))
                    }

                    if let warning = res.warningMessage {
                        Label(warning, systemImage: "info.circle")
                            .font(.caption)
                            .foregroundStyle(WASILTheme.warning)
                    }

                    Picker("Duplicates", selection: $duplicatePolicy) {
                        ForEach(DuplicatePolicy.allCases) { policy in
                            Text(LocalizedStringKey(policy.rawValue)).tag(policy)
                        }
                    }
                    .font(.subheadline)

                    HStack {
                        Button("Select All") {
                            for i in drafts.indices { drafts[i].isSelected = true }
                        }
                        .font(.caption.weight(.semibold))
                        Spacer()
                        Button("Deselect All") {
                            for i in drafts.indices { drafts[i].isSelected = false }
                        }
                        .font(.caption.weight(.semibold))
                        Spacer()
                        Button {
                            drafts.append(ImportedProductDraft(name: "", sourceHint: "Manual"))
                        } label: {
                            Label("Add Row", systemImage: "plus.circle")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .buttonStyle(.borderless)
                }
            }

            Section("Review & Edit Products") {
                if drafts.isEmpty {
                    VStack(spacing: 10) {
                        Text("No products found automatically.")
                            .font(.subheadline.weight(.semibold))
                        Button {
                            drafts.append(ImportedProductDraft(name: "", sourceHint: "Manual"))
                        } label: {
                            Label("Add Product Row", systemImage: "plus")
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                } else {
                    ForEach($drafts) { $draft in
                        draftEditorRow(draft: $draft)
                    }
                    .onDelete { offsets in
                        drafts.remove(atOffsets: offsets)
                    }
                }
            }
        }
    }

    private func draftEditorRow(draft: Binding<ImportedProductDraft>) -> some View {
        let isDuplicate = matchesExistingProduct(draft.wrappedValue) != nil
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    draft.isSelected.wrappedValue.toggle()
                } label: {
                    Image(systemName: draft.isSelected.wrappedValue ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(draft.isSelected.wrappedValue ? WASILTheme.accent : WASILTheme.inkTertiary)
                }
                .buttonStyle(.plain)

                // Product Thumbnail (tap to change or add photo)
                Button {
                    editingPhotoDraftID = draft.id
                } label: {
                    if let data = draft.imageData.wrappedValue, let uiImage = UIImage(data: data) {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 48, height: 48)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(WASILTheme.border, lineWidth: 1)
                            )
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(WASILTheme.surfaceElevated)
                                .frame(width: 48, height: 48)
                            Image(systemName: "photo.badge.plus")
                                .font(.subheadline)
                                .foregroundStyle(WASILTheme.inkTertiary)
                        }
                    }
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 4) {
                    TextField("Product Name", text: draft.name)
                        .font(.subheadline.weight(.semibold))
                    HStack(spacing: 6) {
                        if !draft.sourceHint.wrappedValue.isEmpty {
                            Text(draft.sourceHint.wrappedValue)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        if isDuplicate {
                            WASILPillBadge(text: "Exists", color: WASILTheme.warning)
                        }
                    }
                }

                if draft.imageData.wrappedValue != nil {
                    Button(role: .destructive) {
                        draft.imageData.wrappedValue = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 10) {
                HStack(spacing: 4) {
                    Text("SAR")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(WASILTheme.accent)
                    TextField("Price", text: draft.priceText)
                        .keyboardType(.decimalPad)
                        .font(.subheadline.monospacedDigit())
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(WASILTheme.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                TextField("SKU", text: draft.sku)
                    .textInputAutocapitalization(.characters)
                    .font(.caption.monospaced())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(WASILTheme.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                TextField("Category", text: draft.category)
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(WASILTheme.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(.vertical, 4)
        .opacity(draft.isSelected.wrappedValue ? 1 : 0.45)
    }

    private func formatPill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(color.opacity(0.14))
            .clipShape(Capsule())
    }

    // MARK: - Actions

    private func handlePickedFile(_ fileResult: Result<[URL], Error>) {
        do {
            let urls = try fileResult.get()
            guard let url = urls.first else { return }
            isParsing = true

            // Copy file into a temporary local URL while we hold security scope so async detached parsing stays safe
            let access = url.startAccessingSecurityScopedResource()
            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("\(UUID().uuidString)-\(url.lastPathComponent)")
            do {
                try FileManager.default.copyItem(at: url, to: tempURL)
            } catch {
                if access { url.stopAccessingSecurityScopedResource() }
                isParsing = false
                errorMessage = error.localizedDescription
                return
            }
            if access { url.stopAccessingSecurityScopedResource() }

            Task {
                let parsed = await Task.detached(priority: .userInitiated) {
                    defer { try? FileManager.default.removeItem(at: tempURL) }
                    return await WASILCatalogParser.parseFile(at: tempURL)
                }.value
                applyParsedResult(parsed)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func applyParsedResult(_ parsed: CatalogImportResult) {
        result = parsed
        drafts = parsed.drafts
        isParsing = false
    }

    private func matchesExistingProduct(_ draft: ImportedProductDraft) -> Product? {
        let nameKey = draft.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let skuKey = draft.sku.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return existingProducts.first { prod in
            if !skuKey.isEmpty && prod.sku.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == skuKey {
                return true
            }
            return !nameKey.isEmpty && prod.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == nameKey
        }
    }

    private func commitImport() {
        for draft in drafts where draft.isSelected {
            let cleanName = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanName.isEmpty else { continue }
            let cleanSKU = draft.sku.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanCategory = draft.category.trimmingCharacters(in: .whitespacesAndNewlines)
            let price = draft.parsedPrice

            if let existing = matchesExistingProduct(draft) {
                switch duplicatePolicy {
                case .skipDuplicates:
                    continue
                case .updateExisting:
                    if price > 0 { existing.unitPrice = price }
                    if !cleanSKU.isEmpty { existing.sku = cleanSKU }
                    if !cleanCategory.isEmpty { existing.category = cleanCategory }
                    if let img = draft.imageData { existing.imageData = img }
                    if !draft.notes.isEmpty && existing.notes.isEmpty { existing.notes = draft.notes }
                case .importAll:
                    let product = Product(name: cleanName, category: cleanCategory, unitPrice: price)
                    product.sku = cleanSKU
                    product.imageData = draft.imageData
                    product.notes = draft.notes
                    modelContext.insert(product)
                }
            } else {
                let product = Product(name: cleanName, category: cleanCategory, unitPrice: price)
                product.sku = cleanSKU
                product.imageData = draft.imageData
                product.notes = draft.notes
                modelContext.insert(product)
            }
        }
        do {
            try modelContext.save()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func compressPickedImage(_ image: UIImage) -> Data? {
        let maxSide: CGFloat = 512
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let target = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: target)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }.jpegData(compressionQuality: 0.78)
    }
}
