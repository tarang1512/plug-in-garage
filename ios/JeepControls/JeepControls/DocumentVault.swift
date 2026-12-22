import Foundation
import SwiftUI
import CryptoKit
import UIKit
import VisionKit

// MARK: - Model

struct VaultDocument: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var title: String
    var kind: String            // "Licence", "Insurance", "Title", "Other"
    var createdAt: Date = Date()
    var fileName: String        // encrypted blob on disk
}

// MARK: - Store

/// Encrypted, on-device document vault.
///
/// Every page is scanned to an image, sealed with AES-GCM under a 256-bit key that
/// lives in the Keychain, and written to Application Support as ciphertext. There is
/// no upload path at all: the store has no network code, and nothing here is ever
/// included in a backup of the vehicle data.
@MainActor
final class DocumentVaultStore: ObservableObject {
    static let shared = DocumentVaultStore()

    @Published private(set) var documents: [VaultDocument] = []

    private let keychainService = "ai.patelbot.jeepcontrols.docvault"
    private let keychainAccount = "masterkey"

    private var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Vault", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var indexURL: URL { directory.appendingPathComponent("index.json") }

    init() { load() }

    // MARK: Key

    /// 32 random bytes, created once per install, stored device-only.
    private func masterKey() throws -> SymmetricKey {
        if let existing = readKey() { return SymmetricKey(data: existing) }
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let data = Data(bytes)
        writeKey(data)
        return SymmetricKey(data: data)
    }

    private func readKey() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }

    private func writeKey(_ data: Data) {
        // Device-only and unavailable after first unlock is the strictest useful
        // class here: the vault cannot be read from a backup on another device.
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        SecItemDelete(attributes as CFDictionary)
        SecItemAdd(attributes as CFDictionary, nil)
    }

    // MARK: Read / write

    func add(image: UIImage, title: String, kind: String) throws {
        guard let png = image.jpegData(compressionQuality: 0.85) else { return }
        let key = try masterKey()
        let sealed = try AES.GCM.seal(png, using: key)
        guard let combined = sealed.combined else { return }
        let fileName = UUID().uuidString + ".vault"
        try combined.write(to: directory.appendingPathComponent(fileName), options: .atomic)
        documents.insert(VaultDocument(title: title, kind: kind, fileName: fileName), at: 0)
        persistIndex()
    }

    func image(for document: VaultDocument) -> UIImage? {
        guard let key = try? masterKey(),
              let blob = try? Data(contentsOf: directory.appendingPathComponent(document.fileName)),
              let box = try? AES.GCM.SealedBox(combined: blob),
              let opened = try? AES.GCM.open(box, using: key) else { return nil }
        return UIImage(data: opened)
    }

    func delete(_ document: VaultDocument) {
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(document.fileName))
        documents.removeAll { $0.id == document.id }
        persistIndex()
    }

    func deleteAll() {
        for doc in documents {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(doc.fileName))
        }
        documents = []
        persistIndex()
    }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([VaultDocument].self, from: data) else { return }
        documents = decoded
    }

    private func persistIndex() {
        guard let data = try? JSONEncoder().encode(documents) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }
}

// MARK: - Scanner

/// `VNDocumentCameraViewController` gives edge detection, perspective correction and
/// multi-page capture for free, which is why the vault uses it rather than a raw
/// camera preview.
struct DocumentScanner: UIViewControllerRepresentable {
    var onScan: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    // VisionKit delivers these callbacks on the main thread; @preconcurrency keeps
    // the Swift 6 conformance check quiet without weakening the app's own code.
    @MainActor
    final class Coordinator: NSObject, @preconcurrency VNDocumentCameraViewControllerDelegate {
        private let parent: DocumentScanner
        init(_ parent: DocumentScanner) { self.parent = parent }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            // Multi-page scans become one document per page: separate cards are
            // easier to find later than a bundle nobody opens.
            for index in 0..<scan.pageCount {
                parent.onScan(scan.imageOfPage(at: index))
            }
            controller.dismiss(animated: true)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            controller.dismiss(animated: true)
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFailWithError error: Error) {
            controller.dismiss(animated: true)
        }
    }
}
