// ===================================
// Shortcut File Reader
// v0.0.4 BUILD 2026-12-02 10:58
// Opens a signed .shortcut file (the AEA archive Shortcuts hands to an action) and returns the shortcut's property list, entirely on the device with Apple's own archive framework.
// dev by @dastefster 🍒🔨
// ===================================

import AppleArchive
import CryptoKit
import Foundation
import Security
import System

// ===================================
// READER
// ===================================

nonisolated enum ShortcutFileReader {
    enum ReadError: Error {
        case notSigned
        case keyStep(String)
        case unreadable
        case noShortcutInside
    }

    // A plain shortcut (an iCloud download, an unsigned compile) is already a property list, binary or XML.
    // A signed one starts with these four bytes and must be opened first.
    static func readPlist(from data: Data) throws -> [String: Any] {
        return try parse(try readPlistData(from: data))
    }

    // The same, but as the plist's own bytes, which is what the decompiler takes.
    static func readPlistData(from data: Data) throws -> Data {
        guard data.starts(with: Array("AEA1".utf8)) else {
            do { _ = try parse(data) } catch { throw ReadError.notSigned }
            return data
        }

        // The archive framework reads from a file, so the shortcut sits in a temp file for as long as this call runs and no longer.
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try data.write(to: url, options: [.completeFileProtectionUntilFirstUserAuthentication])
        defer { try? FileManager.default.removeItem(at: url) }

        guard let file = ArchiveByteStream.fileStream(path: FilePath(url.path), mode: .readOnly, options: [], permissions: []) else {
            throw ReadError.unreadable
        }
        defer { try? file.close() }

        guard let context = try? ArchiveEncryptionContext(from: file) else { throw ReadError.unreadable }
        try context.setSigningPublicKey(try signingKey(in: context))

        guard let decrypted = ArchiveByteStream.decryptionStream(readingFrom: file, encryptionContext: context, flags: [], threadCount: 0) else {
            throw ReadError.unreadable
        }
        defer { try? decrypted.close() }

        return try shortcutPlist(inArchive: decrypted)
    }

    // ===================================
    // SIGNING KEY
    // ===================================

    // The file carries its own signing certificate. Reading a shortcut is not a trust decision (nothing here runs it),
    // so the key comes from the file instead of a pinned Apple key.
    private static func signingKey(in context: ArchiveEncryptionContext) throws -> P256.Signing.PublicKey {
        // One failure case per link in the chain, so a log line says exactly which step broke on a device.
        guard let auth = context.authData else { throw ReadError.keyStep("authData is nil") }
        guard let object = try? PropertyListSerialization.propertyList(from: auth, options: [], format: nil) else {
            throw ReadError.keyStep("authData is not a property list (\(auth.count) bytes, head \(auth.prefix(8).map { String(format: "%02x", $0) }.joined()))")
        }
        guard let plist = object as? [String: Any] else { throw ReadError.keyStep("authData plist is not a dictionary") }
        // Apple ID-signed shortcuts (what Shortcuts hands to an action on a phone) carry the key itself instead of a certificate chain.
        if let direct = plist["SigningPublicKey"] as? Data { return try publicKey(from: direct) }

        guard let rawChain = plist["SigningCertificateChain"] else { throw ReadError.keyStep("no SigningCertificateChain or SigningPublicKey, keys: \(plist.keys.sorted())") }
        guard let chain = rawChain as? [Data] else { throw ReadError.keyStep("chain is not [Data]: \(type(of: rawChain))") }
        guard let leaf = chain.first else { throw ReadError.keyStep("chain is empty") }
        guard let certificate = SecCertificateCreateWithData(nil, leaf as CFData) else { throw ReadError.keyStep("leaf is not a certificate (\(leaf.count) bytes)") }
        guard let key = SecCertificateCopyKey(certificate) else { throw ReadError.keyStep("certificate has no public key") }

        var error: Unmanaged<CFError>?
        guard let raw = SecKeyCopyExternalRepresentation(key, &error) as Data? else {
            throw ReadError.keyStep("key export failed: \(error?.takeRetainedValue().localizedDescription ?? "unknown")")
        }
        return try publicKey(from: raw)
    }

    // The encoding of a bare key is not documented, so every standard P-256 encoding is tried and a failure reports what it saw.
    private static func publicKey(from data: Data) throws -> P256.Signing.PublicKey {
        if let key = try? P256.Signing.PublicKey(x963Representation: data) { return key }
        if let key = try? P256.Signing.PublicKey(derRepresentation: data) { return key }
        if let key = try? P256.Signing.PublicKey(rawRepresentation: data) { return key }
        if let key = try? P256.Signing.PublicKey(compressedRepresentation: data) { return key }
        throw ReadError.keyStep("not a P-256 key (\(data.count) bytes, head \(data.prefix(8).map { String(format: "%02x", $0) }.joined()))")
    }

    // ===================================
    // ARCHIVE CONTENTS
    // ===================================

    // The decrypted stream is an Apple Archive holding one file, Shortcut.wflow.
    private static func shortcutPlist(inArchive stream: ArchiveByteStream) throws -> Data {
        guard let decoder = ArchiveStream.decodeStream(readingFrom: stream) else { throw ReadError.unreadable }
        defer { try? decoder.close() }

        let path = ArchiveHeader.FieldKey("PAT")
        let content = ArchiveHeader.FieldKey("DAT")

        while let header = try decoder.readHeader() {
            guard case .string(_, let name)? = header.field(forKey: path), name == "Shortcut.wflow",
                  case .blob(_, let size, _)? = header.field(forKey: content) else { continue }

            var bytes = [UInt8](repeating: 0, count: Int(size))
            try bytes.withUnsafeMutableBytes { try decoder.readBlob(key: content, into: $0) }
            return Data(bytes)
        }
        throw ReadError.noShortcutInside
    }

    private static func parse(_ data: Data) throws -> [String: Any] {
        guard let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            throw ReadError.noShortcutInside
        }
        return plist
    }
}
