import XCTest

final class RulesTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private func after(_ minutes: Double) -> Date { t0.addingTimeInterval(minutes * 60) }

    private func ready(_ names: [String] = ["Ana", "Ben", "Cléo"]) throws -> AppData {
        var d = AppData()
        for n in names { try d.addContact(name: n, handle: "\(n.lowercased().prefix(2))@exemple.ca", now: t0) }
        d.onboarded = true
        return d
    }

    func testTroisProchesMaximumEtPasDeDoublon() throws {
        var d = try ready(["Ana"])
        XCTAssertThrowsError(try d.addContact(name: "Ana 2", handle: "AN@exemple.ca", now: t0)) { XCTAssertEqual($0 as? RuleError, .duplicateContact) }
        try d.addContact(name: "Ben", handle: "+1 (514) 555-0101", now: t0)
        XCTAssertThrowsError(try d.addContact(name: "Ben", handle: "514 555 0101", now: t0)) { XCTAssertEqual($0 as? RuleError, .duplicateContact) }
        try d.addContact(name: "Cléo", handle: "c@exemple.ca", now: t0)
        XCTAssertThrowsError(try d.addContact(name: "Dan", handle: "d@exemple.ca", now: t0)) { XCTAssertEqual($0 as? RuleError, .tooManyContacts) }
        XCTAssertThrowsError(try d.addContact(name: "", handle: "x", now: t0)) { XCTAssertEqual($0 as? RuleError, .missingInfo) }
    }

    func testUnProcheAttendUneHeure() throws {
        var d = try ready(["Ana"])
        XCTAssertThrowsError(try d.ask(minutes: 15, message: "", now: after(59))) {
            XCTAssertEqual($0 as? RuleError, .noUsableContact(after(60)))
        }
        XCTAssertNoThrow(try d.ask(minutes: 15, message: "", now: after(60)))
    }

    func testUnNouveauProcheNePassePasDevant() throws {
        var d = try ready(["Ana"])
        try d.addContact(name: "Ben", handle: "ben@exemple.ca", now: after(50))
        try d.ask(minutes: 15, message: "", now: after(61))
        XCTAssertEqual(d.request?.contacts.map(\.name), ["Ana"])
    }

    func testEscaladePuisExpiration() throws {
        var d = try ready()
        let s = after(60)
        try d.ask(minutes: 30, message: "", now: s)
        let r = try XCTUnwrap(d.request)
        XCTAssertEqual(r.currentContact(s)?.name, "Ana")
        XCTAssertEqual(r.currentContact(s.addingTimeInterval(600))?.name, "Ben")
        XCTAssertEqual(r.currentContact(s.addingTimeInterval(1200))?.name, "Cléo")
        XCTAssertNil(d.answer(r.id, approved: true, now: s.addingTimeInterval(1800)))
        XCTAssertEqual(d.request?.status, .expired)
        XCTAssertFalse(d.isPaused(s.addingTimeInterval(1801)))
    }

    func testOuiOuvreUnePauseQuiSeTermine() throws {
        var d = try ready()
        d.addSite("youtube.com")
        XCTAssertThrowsError(try d.removeSite("youtube.com", now: after(60)))
        try d.ask(minutes: 15, message: "", now: after(60))
        XCTAssertThrowsError(try d.ask(minutes: 15, message: "", now: after(61))) { XCTAssertEqual($0 as? RuleError, .alreadyPending) }
        XCTAssertEqual(d.answer(d.request!.id, approved: true, now: after(62))?.end, after(77))
        XCTAssertTrue(d.canLoosen(after(70)))
        XCTAssertThrowsError(try d.ask(minutes: 15, message: "", now: after(70))) { XCTAssertEqual($0 as? RuleError, .alreadyPaused) }
        XCTAssertFalse(d.canLoosen(after(77)))
        d.refresh(after(77))
        XCTAssertNil(d.pause)
    }

    func testNonOuAnnulationNOuvreRien() throws {
        var d = try ready()
        try d.ask(minutes: 15, message: "", now: after(60))
        let id = d.request!.id
        XCTAssertNil(d.answer(id, approved: false, now: after(61)))
        XCTAssertNil(d.answer(id, approved: true, now: after(61)))
        try d.ask(minutes: 15, message: "", now: after(62))
        d.cancelRequest()
        XCTAssertNil(d.answer(d.request!.id, approved: true, now: after(63)))
        XCTAssertNil(d.pause)
    }

    func testLeDernierProcheReste() throws {
        var d = try ready(["Ana", "Ben"])
        try d.removeContact(d.contacts[0].id)
        XCTAssertThrowsError(try d.removeContact(d.contacts[0].id)) { XCTAssertEqual($0 as? RuleError, .lastContact) }
    }

    func testCeSoirJamaisSousLeMinimum() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "America/Toronto")!
        let late = cal.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 23, minute: 55))!
        let noon = cal.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 12))!
        XCTAssertEqual(PauseLength.day.minutes(from: late, calendar: cal), 15)
        XCTAssertEqual(PauseLength.day.minutes(from: noon, calendar: cal), 720)
    }

    func testRechercheDeSitesPartagee() async {
        let found = await SiteCatalog.search("youtub")
        XCTAssertEqual(found.first?.domain, "youtube.com")
        XCTAssertEqual(SiteAddress.normalize("https://www.Reddit.com/r/test"), "reddit.com")
        XCTAssertNil(SiteAddress.normalize("pas un site"))
    }
}
