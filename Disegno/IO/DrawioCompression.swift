import Compression
import Foundation

/// draw.io page compression: percent-encode → raw deflate → Base64 (and the reverse).
enum DrawioCompression {
    enum Failure: Error, Equatable {
        case invalidBase64
        case invalidDeflate
        case invalidPercentEncoding
        case invalidText
        /// The inflated page is bigger than the limit (a possible decompression bomb).
        case tooLarge
    }

    /// Characters `encodeURIComponent` leaves alone.
    private static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()"
    )

    static let defaultMaxOutputBytes = 256 * 1024 * 1024

    static func decompress(_ text: String, maxOutputBytes: Int = defaultMaxOutputBytes) throws -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let packed = Data(base64Encoded: trimmed) else { throw Failure.invalidBase64 }
        let inflated = try inflate(packed, limit: maxOutputBytes)
        guard let encoded = String(data: inflated, encoding: .utf8) else { throw Failure.invalidText }
        guard let xml = encoded.removingPercentEncoding else { throw Failure.invalidPercentEncoding }
        return xml
    }

    static func compress(_ xml: String) throws -> String {
        guard let encoded = xml.addingPercentEncoding(withAllowedCharacters: unreserved) else {
            throw Failure.invalidText
        }
        let packed = try (Data(encoded.utf8) as NSData).compressed(using: .zlib) as Data
        return packed.base64EncodedString()
    }

    /// Raw deflate (`COMPRESSION_ZLIB` has no zlib header) with a cap on the output size.
    private static func inflate(_ data: Data, limit: Int) throws -> Data {
        let placeholder = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
        defer { placeholder.deallocate() }
        var stream = compression_stream(
            dst_ptr: placeholder, dst_size: 0, src_ptr: UnsafePointer(placeholder), src_size: 0, state: nil
        )
        guard compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else {
            throw Failure.invalidDeflate
        }
        defer { compression_stream_destroy(&stream) }

        let chunkSize = 64 * 1024
        let chunk = UnsafeMutablePointer<UInt8>.allocate(capacity: chunkSize)
        defer { chunk.deallocate() }
        var output = Data()

        return try data.withUnsafeBytes { (source: UnsafeRawBufferPointer) -> Data in
            guard let base = source.bindMemory(to: UInt8.self).baseAddress else { throw Failure.invalidDeflate }
            stream.src_ptr = base
            stream.src_size = source.count
            while true {
                stream.dst_ptr = chunk
                stream.dst_size = chunkSize
                let status = compression_stream_process(&stream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
                output.append(chunk, count: chunkSize - stream.dst_size)
                if output.count > limit { throw Failure.tooLarge }
                switch status {
                case COMPRESSION_STATUS_OK: continue
                case COMPRESSION_STATUS_END: return output
                default: throw Failure.invalidDeflate
                }
            }
        }
    }
}
