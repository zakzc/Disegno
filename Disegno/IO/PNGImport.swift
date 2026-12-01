import Foundation

/// Reads the diagram draw.io embeds in a PNG (`.drawio.png`): a `tEXt` chunk named `mxfile`, written percent-encoded.
enum PNGImport {
    private static let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]

    /// The `<mxfile>` text inside the PNG, or `nil` when the file is not a PNG or carries no diagram.
    static func drawioContent(in data: Data) -> Data? {
        let bytes = [UInt8](data)
        guard bytes.count >= signature.count + 12, bytes.starts(with: signature) else { return nil }
        var position = signature.count
        // Each chunk: 4-byte length, 4-byte type, body, 4-byte CRC.
        while position + 12 <= bytes.count {
            let length = bytes[position..<position + 4].reduce(0) { ($0 << 8) | Int($1) }
            let type = String(decoding: bytes[position + 4..<position + 8], as: UTF8.self)
            let bodyStart = position + 8
            guard length <= bytes.count - bodyStart - 4 else { return nil }
            let body = bytes[bodyStart..<bodyStart + length]
            if type == "tEXt" || type == "iTXt", let text = value(of: body, international: type == "iTXt"), let content = diagram(in: text) {
                return content
            }
            if type == "IEND" { return nil }
            position = bodyStart + length + 4
        }
        return nil
    }

    /// The text of an `mxfile` chunk body, or `nil` for any other keyword (or a compressed iTXt).
    private static func value(of body: ArraySlice<UInt8>, international: Bool) -> String? {
        guard let end = body.firstIndex(of: 0), String(decoding: body[body.startIndex..<end], as: UTF8.self) == "mxfile" else { return nil }
        var start = end + 1
        if international {
            // Compression flag, method, then two zero-terminated strings (language, translated keyword).
            guard start + 2 <= body.endIndex, body[start] == 0 else { return nil }
            start += 2
            for _ in 0..<2 {
                guard let zero = body[start...].firstIndex(of: 0) else { return nil }
                start = zero + 1
            }
        }
        return String(decoding: body[start...], as: UTF8.self)
    }

    private static func diagram(in text: String) -> Data? {
        let decoded = text.contains("<") ? text : (text.removingPercentEncoding ?? text)
        guard decoded.contains("<mxfile") || decoded.contains("<mxGraphModel") else { return nil }
        return Data(decoded.utf8)
    }
}
