//
//  RetiredSchemaTests.swift
//  LocoKit2
//
//  Created by Claude on 2026-12-25
//
//  A host app that never trains activity models can do without the sample indexes and spatial
//  triggers that serve training. Retiring them has to hold against everything that creates schema
//  from the registry: the audit, the launch-time repair's plan, and a table rebuild.

import XCTest
import GRDB
@testable import LocoKit2

final class RetiredSchemaTests: XCTestCase {

    private static let sourceIndex = "LocomotionSample_on_source"
    private static let compositeIndex =
        "LocomotionSample_on_date_rtreeId_confirmedActivityType_xyAcceleration_zAcceleration_stepHz"
    private static let insertTrigger = "LocomotionSample_AFTER_INSERT_coordinates"
    private static let retired: Set<String> = [sourceIndex, compositeIndex, insertTrigger]

    override func tearDown() {
        Database.retiredSchemaNames = []
    }

    /// A store with the initial schema and every registry trigger, separate from the shared pool.
    private func makeDatabase() throws -> DatabaseQueue {
        let database = try DatabaseQueue()
        var migrator = DatabaseMigrator()
        Database.highlander.addInitialSchema(to: &migrator)
        Database.highlander.addDelayedMigrations(to: &migrator)
        try migrator.migrate(database)
        try database.write { try Database.createMissingTriggers(in: $0) }
        return database
    }

    private func dropRetired(in db: GRDB.Database) throws {
        try db.execute(sql: "DROP INDEX IF EXISTS \(Self.sourceIndex)")
        try db.execute(sql: "DROP INDEX IF EXISTS \(Self.compositeIndex)")
        try db.execute(sql: "DROP TRIGGER IF EXISTS \(Self.insertTrigger)")
    }

    private func live(in db: GRDB.Database) throws -> Set<String> {
        Set(try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type IN ('index', 'trigger')"))
    }

    func testDroppedSchemaIsADefectUntilItIsRetired() throws {
        let database = try makeDatabase()
        try database.write { db in
            XCTAssertTrue(try Database.auditSchema(in: db).isClean)
            try dropRetired(in: db)
            let audit = try Database.auditSchema(in: db)
            XCTAssertEqual(Set(audit.missingIndexes), [Self.sourceIndex, Self.compositeIndex])
            XCTAssertEqual(audit.missingTriggers, [Self.insertTrigger])

            Database.registerRetiredSchema(Self.retired)
            XCTAssertTrue(try Database.auditSchema(in: db).isClean)
            XCTAssertTrue(try Database.repairPlan(in: db).builds.isEmpty)
            try Database.createMissingTriggers(in: db)
            XCTAssertTrue(try live(in: db).isDisjoint(with: Self.retired))
        }
    }

    func testARebuildDoesNotBringRetiredSchemaBack() throws {
        Database.registerRetiredSchema(Self.retired)
        let database = try makeDatabase()
        try database.write { db in
            let columns = try db.columns(in: "LocomotionSample").map { "\"\($0.name)\"" }.joined(separator: ", ")
            try Database.rebuildTable(
                "LocomotionSample", in: db, define: Database.defineLocomotionSampleTable,
                copySQL: { "INSERT INTO \"\($0)\" (\(columns)) SELECT \(columns) FROM LocomotionSample" })
            let names = try live(in: db)
            XCTAssertTrue(names.isDisjoint(with: Self.retired))
            XCTAssertFalse(names.contains { $0.hasPrefix("LocomotionSample_new_") })
            XCTAssertTrue(names.contains("LocomotionSample_on_timelineItemId"))
            XCTAssertTrue(try Database.auditSchema(in: db).isClean)
        }
    }

    func testRepairDropsAStrayWhoseCanonicalIsRetired() throws {
        Database.registerRetiredSchema(Self.retired)
        let database = try makeDatabase()
        try database.write { db in
            try dropRetired(in: db)
            try db.execute(sql: "CREATE INDEX LocomotionSample_new_on_source ON LocomotionSample(source)")
            let plan = try Database.repairPlan(in: db)
            XCTAssertTrue(plan.builds.isEmpty)
            XCTAssertEqual(plan.drops.map(\.stray), ["LocomotionSample_new_on_source"])
            for drop in plan.drops { try Database.drop(drop, in: db) }
            XCTAssertTrue(try Database.auditSchema(in: db).isClean)
            XCTAssertTrue(try live(in: db).isDisjoint(with: Self.retired))
        }
    }
}
