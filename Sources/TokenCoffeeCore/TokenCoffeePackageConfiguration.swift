import Foundation
import TokenEspresso
import TokenEspressoProviders

public extension CodexConfiguration {
    static func defaultConfiguration() -> CodexConfiguration {
        CodexConfiguration(clientID: "app_EMoamEEZ73f0CkXaXp7hrann", userAgent: "TokenCoffee")
    }
}

public extension QuotaSampleStore {
    static func defaultStore(fileManager: FileManager = .default) throws -> QuotaSampleStore {
        let baseURL = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directoryURL = baseURL.appendingPathComponent("TokenCoffee", isDirectory: true)
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        return QuotaSampleStore(fileURL: directoryURL.appendingPathComponent("quota-samples.jsonl"))
    }

}
