import CloudKit
import Foundation

actor CloudSync {
    static let containerID = "iCloud.com.quartzo"

    private let container: CKContainer
    private let database: CKDatabase
    private let zoneID = CKRecordZone.ID(zoneName: "Quartzo", ownerName: CKCurrentUserDefaultName)
    private var zoneReady = false
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private var configID: CKRecord.ID { CKRecord.ID(recordName: "config", zoneID: zoneID) }
    private var sessionID: CKRecord.ID { CKRecord.ID(recordName: "session", zoneID: zoneID) }

    init() {
        container = CKContainer(identifier: Self.containerID)
        database = container.privateCloudDatabase
    }

    func accountAvailable() async -> Bool {
        (try? await container.accountStatus()) == .available
    }

    func fetch() async throws -> (config: SyncConfig?, session: SyncSession?) {
        try await ensureZone()
        let results = try await database.records(for: [configID, sessionID], desiredKeys: ["payload"])
        return (try decode(results[configID]), try decode(results[sessionID]))
    }

    func save(_ config: SyncConfig) async throws {
        try await save(config, as: configID)
    }

    func save(_ session: SyncSession) async throws {
        try await save(session, as: sessionID)
    }

    func subscribeToChanges() async throws {
        try await ensureZone()
        let subscription = CKRecordZoneSubscription(zoneID: zoneID, subscriptionID: "quartzo-changes")
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        subscription.notificationInfo = info
        _ = try await database.modifySubscriptions(saving: [subscription], deleting: [])
    }

    private func ensureZone() async throws {
        guard !zoneReady else { return }
        _ = try await database.modifyRecordZones(saving: [CKRecordZone(zoneID: zoneID)], deleting: [])
        zoneReady = true
    }

    private func save<T: Encodable>(_ value: T, as id: CKRecord.ID) async throws {
        try await ensureZone()
        let record = CKRecord(recordType: "QuartzoState", recordID: id)
        record["payload"] = String(decoding: try encoder.encode(value), as: UTF8.self)
        _ = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
    }

    private func decode<T: Decodable>(_ result: Result<CKRecord, Error>?) throws -> T? {
        switch result {
        case .none:
            return nil
        case .failure(let error as CKError) where error.code == .unknownItem:
            return nil
        case .failure(let error):
            throw error
        case .success(let record):
            guard let payload = record["payload"] as? String else { return nil }
            return try decoder.decode(T.self, from: Data(payload.utf8))
        }
    }
}
