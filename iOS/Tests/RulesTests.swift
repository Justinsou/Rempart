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

    func testUnProcheAttendTrenteMinutes() throws {
        var d = try ready(["Ana"])
        XCTAssertThrowsError(try d.ask(minutes: 15, message: "", now: after(29))) {
            XCTAssertEqual($0 as? RuleError, .noUsableContact(after(30)))
        }
        XCTAssertNoThrow(try d.ask(minutes: 15, message: "", now: after(30)))
    }

    func testUnNouveauProcheNePassePasDevant() throws {
        var d = try ready(["Ana"])
        try d.addContact(name: "Ben", handle: "ben@exemple.ca", now: after(50))
        try d.ask(minutes: 15, message: "", now: after(79))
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
        try d.removeContact(d.contacts[0].id, now: t0)
        XCTAssertThrowsError(try d.removeContact(d.contacts[0].id, now: t0)) { XCTAssertEqual($0 as? RuleError, .alreadyLeaving) }
        XCTAssertThrowsError(try d.removeContact(d.contacts[1].id, now: t0)) { XCTAssertEqual($0 as? RuleError, .lastContact) }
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

    func testFinirUnePauseAvantLHeure() throws {
        var d = try ready()
        d.addSite("youtube.com")
        try d.ask(minutes: 60, message: "", now: after(60))
        XCTAssertNotNil(d.answer(d.request!.id, approved: true, now: after(61)))
        d.endPause()
        XCTAssertFalse(d.canLoosen(after(62)))
        XCTAssertThrowsError(try d.removeSite("youtube.com", now: after(62)))
    }

    func testAnnulerUnRetraitRemetLeSiteASaPlace() {
        var d = AppData()
        ["a.com", "b.com", "c.com"].forEach { d.addSite($0) }
        d.sites.remove(at: 1)
        d.addSite("b.com", at: 1)
        XCTAssertEqual(d.sites, ["a.com", "b.com", "c.com"])
        d.addSite("d.com", at: 99)
        XCTAssertEqual(d.sites.last, "d.com")
    }

    func testTitresSansMotSeul() {
        XCTAssertEqual("Accès à Temps d'écran".tied, "Accès à Temps\u{00A0}d'écran")
        XCTAssertEqual("Quoi bloquer ce soir ?".tied, "Quoi bloquer ce\u{00A0}soir\u{00A0}?")
        XCTAssertEqual("En pause".tied, "En pause")
    }

    func testContributionProposeeSansInsister() {
        let day = 1440.0
        var i = SupportInvite(since: t0)
        XCTAssertFalse(i.isDue(after(20 * 60)))
        XCTAssertTrue(i.isDue(after(day)))
        i.later = after(day)
        XCTAssertFalse(i.isDue(after(14 * day)))
        XCTAssertTrue(i.isDue(after(15 * day)))
        i.thanked = after(15 * day)
        XCTAssertFalse(i.isDue(after(2000 * day)))
    }

    func testCoordonneesDUnProche() {
        for ok in ["ana@exemple.ca", " 514 555-0101 ", "+33 6 12 34 56 78"] { XCTAssertTrue(Contact.isReachable(ok), ok) }
        for bad in ["", "ana@", "ana@exemple", "555", "514 allo 5550101"] { XCTAssertFalse(Contact.isReachable(bad), bad) }
    }

    func testUneAppEtSesSites() {
        XCTAssertEqual(AppSites.domains(bundleID: "com.hnc.Discord", name: "Discord").first, "discord.com")
        // App web de Safari : reconnue par son nom.
        XCTAssertEqual(AppSites.domains(bundleID: "com.apple.Safari.WebApp.1234", name: "YouTube"), ["youtube.com"])
        XCTAssertEqual(AppSites.domains(bundleID: "com.google.Chrome.app.abcd", name: "YouTube"), ["youtube.com"])
        XCTAssertEqual(AppSites.domains(bundleID: "com.apple.Music", name: "Musique"), [])
        XCTAssertEqual(AppSites.domains(bundleID: "com.exemple.notes", name: "Mes notes"), [])
        for d in AppSites.phoneApps { XCTAssertEqual(SiteAddress.normalize(d), d) }
    }

    func testUnProcheInviteDoitOuvrirSonLien() throws {
        var d = AppData()
        try d.addContact(name: "Ana", handle: "an@exemple.ca", now: t0, invite: true)
        d.onboarded = true
        XCTAssertFalse(d.contacts[0].isUsable(after(120)))
        XCTAssertThrowsError(try d.ask(minutes: 15, message: "", now: after(120))) { XCTAssertEqual($0 as? RuleError, .notJoined) }
        d.contacts[0].awaitingInvite = nil
        XCTAssertNoThrow(try d.ask(minutes: 15, message: "", now: after(120)))
    }

    func testLesAnciensProchesRestentPrets() throws {
        let old = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Ana","handle":"a@b.ca","added":0}"#
        let c = try JSONDecoder().decode(Contact.self, from: Data(old.utf8))
        XCTAssertTrue(c.joined)
    }

    func testUnProcheSansCoordonnees() throws {
        var d = AppData()
        try d.addContact(name: "Ana", now: t0)
        XCTAssertThrowsError(try d.addContact(name: "ana", now: t0)) { XCTAssertEqual($0 as? RuleError, .duplicateContact) }
        XCTAssertThrowsError(try d.addContact(name: "  ", now: t0)) { XCTAssertEqual($0 as? RuleError, .missingInfo) }
        XCTAssertEqual(d.contacts.count, 1)
    }

    func testRetirerUnProcheAttendTroisHeures() throws {
        var d = try ready(["Ana", "Ben"])
        let ana = d.contacts[0].id
        try d.removeContact(ana, now: after(60))
        XCTAssertThrowsError(try d.removeContact(d.contacts[1].id, now: after(60))) { XCTAssertEqual($0 as? RuleError, .lastContact) }
        d.refresh(after(60 + 179))
        XCTAssertEqual(d.contacts.count, 2)
        XCTAssertEqual(d.refresh(after(60 + 180)).map(\.name), ["Ana"])
        XCTAssertEqual(d.contacts.map(\.name), ["Ben"])
    }

    func testGarderUnProcheAnnuleLeRetrait() throws {
        var d = try ready(["Ana", "Ben"])
        try d.removeContact(d.contacts[0].id, now: after(60))
        d.keepContact(d.contacts[0].id)
        d.refresh(after(600))
        XCTAssertEqual(d.contacts.count, 2)
    }
}
