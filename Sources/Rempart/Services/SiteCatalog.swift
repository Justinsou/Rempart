import Foundation

/// Un site proposé pendant la recherche.
struct SiteMatch: Identifiable, Hashable {
    let name: String
    let domain: String
    /// Vrai pour une adresse devinée (hors catalogue) : on ne va pas chercher son logo.
    let guessed: Bool
    var id: String { domain }
}

/// Catalogue des sites de divertissement et de distraction les plus courants (ordre ≈ popularité),
/// avec une recherche tolérante aux fautes : on n'a jamais à écrire l'adresse complète.
enum SiteCatalog {
    private struct Entry {
        let name: String
        let domain: String
        let aliases: String
        let key: String      // nom simplifié
        let label: String    // première partie de l'adresse, simplifiée
        let words: [String]
    }

    private static func entry(_ name: String, _ domain: String, _ aliases: String = "") -> Entry {
        let label = String(domain.split(separator: ".").first ?? "")
        let words = ([name, aliases].joined(separator: " ")).split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map { simplify(String($0)) }.filter { !$0.isEmpty }
        return Entry(name: name, domain: domain, aliases: aliases, key: simplify(name), label: simplify(label), words: words)
    }

    // MARK: Données
    private static let entries: [Entry] = [
        // Vidéo et streaming
        entry("YouTube", "youtube.com", "youtub yt video"),
        entry("Netflix", "netflix.com", "netflis serie film"),
        entry("Twitch", "twitch.tv", "stream live"),
        entry("Disney+", "disneyplus.com", "disney plus"),
        entry("Prime Video", "primevideo.com", "amazon prime"),
        entry("Crave", "crave.ca", "crave tv bell"),
        entry("Tou.tv", "ici.tou.tv", "toutv tou tv radio-canada"),
        entry("Noovo", "noovo.ca", "noovo"),
        entry("Apple TV", "tv.apple.com", "appletv"),
        entry("Max", "max.com", "hbo hbomax"),
        entry("Hulu", "hulu.com", ""),
        entry("Paramount+", "paramountplus.com", "paramount plus"),
        entry("Peacock", "peacocktv.com", ""),
        entry("Crunchyroll", "crunchyroll.com", "anime"),
        entry("Vimeo", "vimeo.com", ""),
        entry("Dailymotion", "dailymotion.com", ""),
        entry("Kick", "kick.com", "stream"),
        entry("Rumble", "rumble.com", ""),
        entry("Plex", "plex.tv", ""),
        entry("Tubi", "tubitv.com", ""),
        entry("Pluto TV", "pluto.tv", ""),
        entry("Molotov", "molotov.tv", ""),
        entry("Canal+", "canalplus.com", "canal plus"),
        entry("Arte", "arte.tv", ""),
        entry("Salto", "salto.fr", ""),
        entry("TF1", "tf1.fr", ""),
        entry("TVA+", "tvaplus.ca", "tva"),
        entry("Club illico", "clubillico.com", "illico videotron"),
        entry("RDS", "rds.ca", "sport"),
        entry("TSN", "tsn.ca", "sport"),
        entry("DAZN", "dazn.com", "sport"),
        entry("ESPN", "espn.com", "sport"),
        // Réseaux sociaux
        entry("Instagram", "instagram.com", "insta ig"),
        entry("TikTok", "tiktok.com", "tik tok"),
        entry("Facebook", "facebook.com", "fb"),
        entry("X", "x.com", "twitter tweet"),
        entry("Twitter", "twitter.com", "tweet x"),
        entry("Reddit", "reddit.com", "subreddit"),
        entry("Snapchat", "snapchat.com", "snap"),
        entry("Pinterest", "pinterest.com", "pin"),
        entry("LinkedIn", "linkedin.com", ""),
        entry("Threads", "threads.net", ""),
        entry("Bluesky", "bsky.app", "bsky"),
        entry("Mastodon", "mastodon.social", ""),
        entry("Tumblr", "tumblr.com", ""),
        entry("BeReal", "bereal.com", "be real"),
        entry("Discord", "discord.com", ""),
        entry("Telegram", "web.telegram.org", ""),
        entry("WhatsApp", "web.whatsapp.com", "wa"),
        entry("Messenger", "messenger.com", ""),
        entry("Quora", "quora.com", ""),
        entry("Imgur", "imgur.com", ""),
        entry("9GAG", "9gag.com", "9 gag"),
        entry("Tinder", "tinder.com", ""),
        entry("Bumble", "bumble.com", ""),
        entry("Hinge", "hinge.co", ""),
        // Actualités, forums, contenu sans fin
        entry("Hacker News", "news.ycombinator.com", "ycombinator hn"),
        entry("Medium", "medium.com", ""),
        entry("Substack", "substack.com", ""),
        entry("BuzzFeed", "buzzfeed.com", ""),
        entry("Le Journal de Montréal", "journaldemontreal.com", "jdm"),
        entry("La Presse", "lapresse.ca", ""),
        entry("TVA Nouvelles", "tvanouvelles.ca", ""),
        entry("Radio-Canada", "ici.radio-canada.ca", "ici rc"),
        entry("Le Devoir", "ledevoir.com", ""),
        entry("CBC", "cbc.ca", ""),
        entry("CNN", "cnn.com", ""),
        entry("BBC", "bbc.com", ""),
        entry("Le Monde", "lemonde.fr", ""),
        entry("Le Figaro", "lefigaro.fr", ""),
        entry("20 minutes", "20minutes.fr", ""),
        entry("Yahoo", "yahoo.com", ""),
        entry("Google Actualités", "news.google.com", "news"),
        // Musique et audio
        entry("Spotify", "spotify.com", "musique"),
        entry("Apple Music", "music.apple.com", ""),
        entry("Deezer", "deezer.com", ""),
        entry("SoundCloud", "soundcloud.com", "sound cloud"),
        entry("YouTube Music", "music.youtube.com", ""),
        entry("Bandcamp", "bandcamp.com", ""),
        entry("Audible", "audible.com", ""),
        entry("Pandora", "pandora.com", ""),
        entry("Tidal", "tidal.com", ""),
        // Jeux
        entry("Steam", "steampowered.com", "steam store valve"),
        entry("Epic Games", "epicgames.com", "epic fortnite"),
        entry("Roblox", "roblox.com", ""),
        entry("Minecraft", "minecraft.net", ""),
        entry("Fortnite", "fortnite.com", ""),
        entry("League of Legends", "leagueoflegends.com", "lol riot"),
        entry("Chess.com", "chess.com", "echecs chess"),
        entry("Lichess", "lichess.org", "echecs chess"),
        entry("Battle.net", "battle.net", "blizzard wow"),
        entry("PlayStation", "playstation.com", "ps5 psn"),
        entry("Xbox", "xbox.com", ""),
        entry("Nintendo", "nintendo.com", "switch"),
        entry("itch.io", "itch.io", ""),
        entry("Poki", "poki.com", ""),
        entry("Miniclip", "miniclip.com", ""),
        entry("Wordle", "nytimes.com", "nyt times wordle"),
        // Achats et distractions
        entry("Amazon", "amazon.com", "amazone"),
        entry("Amazon Canada", "amazon.ca", ""),
        entry("eBay", "ebay.com", ""),
        entry("AliExpress", "aliexpress.com", "ali express"),
        entry("Temu", "temu.com", ""),
        entry("Shein", "shein.com", ""),
        entry("Wish", "wish.com", ""),
        entry("Etsy", "etsy.com", ""),
        entry("Kijiji", "kijiji.ca", ""),
        entry("Facebook Marketplace", "facebook.com", "marketplace"),
        entry("Leboncoin", "leboncoin.fr", "le bon coin"),
        entry("Vinted", "vinted.com", ""),
        entry("Walmart", "walmart.ca", ""),
        entry("Costco", "costco.ca", ""),
        // Paris et argent à risque
        entry("Mise-o-jeu", "miseojeu.lotoquebec.com", "loto quebec mise o jeu"),
        entry("DraftKings", "draftkings.com", "paris sportifs"),
        entry("FanDuel", "fanduel.com", "paris sportifs"),
        entry("bet365", "bet365.com", "bet 365 paris"),
        entry("Betway", "betway.com", ""),
        entry("PokerStars", "pokerstars.com", "poker"),
        entry("Stake", "stake.com", "casino"),
        entry("Robinhood", "robinhood.com", "bourse"),
        entry("Coinbase", "coinbase.com", "crypto"),
        entry("Binance", "binance.com", "crypto"),
        // Contenu pour adultes (fréquemment bloqué)
        entry("Pornhub", "pornhub.com", "porn adulte"),
        entry("XVideos", "xvideos.com", "adulte"),
        entry("OnlyFans", "onlyfans.com", "adulte"),
        entry("xHamster", "xhamster.com", "adulte"),
        // Divers
        entry("Wikipedia", "wikipedia.org", "wiki"),
        entry("IMDb", "imdb.com", "film"),
        entry("Letterboxd", "letterboxd.com", "film"),
        entry("Goodreads", "goodreads.com", ""),
        entry("Pocket", "getpocket.com", ""),
        entry("Giphy", "giphy.com", "gif"),
        entry("Tenor", "tenor.com", "gif"),
        entry("Genius", "genius.com", "paroles lyrics"),
        entry("Strava", "strava.com", ""),
        entry("Duolingo", "duolingo.com", ""),
        entry("Pinterest Canada", "ca.pinterest.com", ""),
        entry("Notion", "notion.so", ""),
        entry("Gmail", "mail.google.com", "courriel email"),
        entry("Outlook", "outlook.com", "courriel email"),
        entry("Slack", "slack.com", ""),
        entry("Zoom", "zoom.us", ""),
        entry("ChatGPT", "chatgpt.com", "openai gpt ia"),
        entry("Claude", "claude.ai", "anthropic ia"),
        entry("Character.AI", "character.ai", "ia"),
        entry("Perplexity", "perplexity.ai", "ia"),
        entry("Gemini", "gemini.google.com", "google ia"),
    ]

    // MARK: Recherche

    /// Minuscules, sans accents, sans signes : « Crâve! » → « crave ».
    /// Le site dont le nom est exactement celui-là (« YouTube » → youtube.com), sinon nil.
    static func domain(named name: String) -> String? {
        let key = simplify(name)
        return key.isEmpty ? nil : entries.first { $0.key == key }?.domain
    }

    static func simplify(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .init(identifier: "fr_CA"))
            .lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// Jusqu'à `limit` sites : d'abord les meilleurs du catalogue, puis des adresses probables
    /// pour tout ce qui n'y est pas. `excluding` retire ce qui est déjà bloqué.
    @MainActor static func search(_ raw: String, limit: Int = 8, excluding listed: (String) -> Bool = { _ in false }) -> [SiteMatch] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let q = simplify(trimmed)
        guard !q.isEmpty else { return [] }

        let tokens = trimmed.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map { simplify(String($0)) }.filter { !$0.isEmpty }
        var scored: [(Int, Int, Entry)] = []   // score, rang, entrée
        for (rank, e) in entries.enumerated() where !listed(e.domain) {
            if let s = score(q, tokens, e) { scored.append((s, rank, e)) }
        }
        scored.sort { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1 < $1.1 }
        // Les correspondances approximatives ne s'ajoutent que s'il n'y a rien de solide.
        let strong = scored.filter { $0.0 >= 55 }
        if !strong.isEmpty { scored = strong }

        var out: [SiteMatch] = []
        var seen = Set<String>()
        func add(_ m: SiteMatch) {
            guard !listed(m.domain), seen.insert(m.domain).inserted else { return }
            out.append(m)
        }

        // Une adresse complète tapée à la main passe en premier.
        if let typed = SiteAddress.normalize(trimmed) {
            add(SiteMatch(name: typed, domain: typed, guessed: !entries.contains { $0.domain == typed }))
        }
        // Peu d'adresses devinées quand on connaît déjà le site, plus quand on ne le connaît pas.
        let guessCount = strong.isEmpty ? 4 : 2
        for (_, _, e) in scored.prefix(max(limit - guessCount, 1)) {
            add(SiteMatch(name: e.name, domain: e.domain, guessed: false))
        }
        if q.count >= 2, !trimmed.contains(".") {
            var added = 0
            for tld in ["com", "ca", "tv", "net", "org"] where added < guessCount && out.count < limit {
                let before = out.count
                add(SiteMatch(name: "\(q).\(tld)", domain: "\(q).\(tld)", guessed: true))
                if out.count > before { added += 1 }
            }
        }
        return Array(out.prefix(limit))
    }

    private static func score(_ q: String, _ tokens: [String], _ e: Entry) -> Int? {
        if e.key == q || e.label == q { return 100 }
        if e.key.hasPrefix(q) || e.label.hasPrefix(q) { return 90 - min(e.key.count - q.count, 20) }
        if e.words.contains(where: { $0 == q }) { return 85 }
        if e.words.contains(where: { $0.hasPrefix(q) }) { return 75 }
        if q.count >= 3, e.key.contains(q) || e.label.contains(q) { return 60 }
        if q.count >= 3, e.words.contains(where: { $0.contains(q) }) { return 55 }
        // Plusieurs mots : « paris sportif » retrouve les sites dont les mots commencent ainsi.
        if tokens.count > 1, tokens.allSatisfy({ t in e.words.contains { $0.hasPrefix(t) } }) { return 70 }
        // Fautes de frappe : une ou deux lettres de travers.
        if q.count >= 4 {
            let limit = q.count >= 7 ? 2 : 1
            for target in [e.key, e.label] + e.words where target.count >= 3 {
                let head = String(target.prefix(q.count + 1))
                if distance(q, target) <= limit || distance(q, head) <= limit { return 45 - distance(q, target) }
            }
        }
        // Lettres dans l'ordre : « ytb » → YouTube.
        if q.count >= 3, q.first == e.key.first, isSubsequence(q, of: e.key) { return 35 }
        return nil
    }

    private static func isSubsequence(_ q: String, of text: String) -> Bool {
        var idx = text.startIndex
        for c in q {
            guard let found = text[idx...].firstIndex(of: c) else { return false }
            idx = text.index(after: found)
        }
        return true
    }

    /// Distance de Levenshtein.
    static func distance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var previous = Array(0...b.count)
        for i in 1...a.count {
            var current = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count {
                current[j] = min(previous[j] + 1, current[j - 1] + 1,
                                 previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            previous = current
        }
        return previous[b.count]
    }
}

/// Adresse saisie → domaine seul, ou nil. Partagé avec l'app iPhone.
enum SiteAddress {
    static func normalize(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let u = URLComponents(string: s), let h = u.host { s = h }
        s = s.replacingOccurrences(of: "https://", with: "").replacingOccurrences(of: "http://", with: "")
        if let slash = s.firstIndex(of: "/") { s = String(s[..<slash]) }
        if s.hasPrefix("www.") { s = String(s.dropFirst(4)) }
        let regex = #"^([a-z0-9-]+\.)+[a-z]{2,}$"#
        return s.range(of: regex, options: .regularExpression) != nil ? s : nil
    }
}

/// Une app et ses sites : bloquer l'app bloque aussi ses sites, sinon on la rouvre dans un navigateur.
/// Partagé avec l'app iPhone.
enum AppSites {
    /// Apps Mac connues, y compris les apps iPhone et iPad installées sur un Mac à puce Apple.
    private static let byBundle: [String: [String]] = [
        "com.hnc.Discord": ["discord.com", "discord.gg", "discordapp.com"],
        "com.spotify.client": ["spotify.com"],
        "com.valvesoftware.steam": ["steampowered.com", "steamcommunity.com"],
        "com.epicgames.EpicGamesLauncher": ["epicgames.com"],
        "com.roblox.RobloxPlayer": ["roblox.com"],
        "com.amazon.aiv.AIVApp": ["primevideo.com"],
        "com.facebook.archon": ["messenger.com", "facebook.com"],
        "net.whatsapp.WhatsApp": ["whatsapp.com"],
        "ru.keepcoder.Telegram": ["telegram.org"],
        "org.telegram.desktop": ["telegram.org"],
        "com.apple.TV": ["tv.apple.com"],
        "com.google.ios.youtube": ["youtube.com"],
        "com.burbn.instagram": ["instagram.com"],
        "com.burbn.barcelona": ["threads.net"],
        "com.zhiliaoapp.musically": ["tiktok.com"],
        "com.facebook.Facebook": ["facebook.com"],
        "com.atebits.Tweetie2": ["x.com", "twitter.com"],
        "com.reddit.Reddit": ["reddit.com"],
        "com.toyopagroup.picaboo": ["snapchat.com"],
        "pinterest": ["pinterest.com"],
        "com.linkedin.LinkedIn": ["linkedin.com"],
    ]

    /// Sites d'une app Mac : par son identifiant, sinon par son nom exact
    /// (apps web créées avec Safari ou Chrome, qui portent le nom du site).
    static func domains(bundleID: String, name: String) -> [String] {
        if let known = byBundle[bundleID] { return known }
        let apple = bundleID.hasPrefix("com.apple.") && !bundleID.hasPrefix("com.apple.Safari.WebApp.")
        guard !apple, let d = SiteCatalog.domain(named: name) else { return [] }
        return [d]
    }

    /// Sites qui ont aussi une app sur iPhone : iOS ne dit pas quelles apps sont choisies,
    /// alors on propose de les cocher à la main.
    static let phoneApps: Set<String> = [
        "youtube.com", "instagram.com", "tiktok.com", "facebook.com", "x.com", "twitter.com", "reddit.com",
        "snapchat.com", "pinterest.com", "threads.net", "discord.com", "linkedin.com", "netflix.com",
        "twitch.tv", "disneyplus.com", "primevideo.com", "crave.ca", "ici.tou.tv", "noovo.ca", "max.com",
        "crunchyroll.com", "spotify.com", "kick.com", "roblox.com", "chess.com", "amazon.com", "temu.com",
        "shein.com", "aliexpress.com", "kijiji.ca", "tinder.com", "9gag.com", "bsky.app", "tumblr.com",
        "bereal.com", "draftkings.com", "bet365.com", "espn.com", "rds.ca", "tvanouvelles.ca",
        "journaldemontreal.com", "tvaplus.ca", "clubillico.com",
    ]
}

/// Proposés avant même de chercher. Partagé avec l'app iPhone.
enum Suggestions {
    static let sites: [(name: String, domain: String)] = [
        ("YouTube", "youtube.com"), ("Instagram", "instagram.com"),
        ("TikTok", "tiktok.com"), ("Facebook", "facebook.com"),
        ("X", "x.com"), ("Reddit", "reddit.com"), ("Netflix", "netflix.com"),
        ("Twitch", "twitch.tv"), ("Disney+", "disneyplus.com"),
        ("Snapchat", "snapchat.com"), ("Pinterest", "pinterest.com"),
        ("Threads", "threads.net"), ("Discord", "discord.com"),
        ("LinkedIn", "linkedin.com"), ("Prime Video", "primevideo.com"),
        ("Crave", "crave.ca"), ("Tou.tv", "ici.tou.tv"), ("Noovo", "noovo.ca"),
        ("Max", "max.com"), ("Crunchyroll", "crunchyroll.com"),
        ("Spotify", "spotify.com"), ("Kick", "kick.com"),
        ("Steam", "steampowered.com"), ("Roblox", "roblox.com"),
        ("Epic Games", "epicgames.com"), ("Chess.com", "chess.com"),
        ("Amazon", "amazon.com"), ("Temu", "temu.com"), ("Shein", "shein.com"),
        ("AliExpress", "aliexpress.com"), ("Kijiji", "kijiji.ca"),
        ("Tinder", "tinder.com"), ("9GAG", "9gag.com"), ("Twitter", "twitter.com"),
        ("Journal de Montréal", "journaldemontreal.com"), ("TVA Nouvelles", "tvanouvelles.ca"),
        ("RDS", "rds.ca"), ("ESPN", "espn.com"),
        ("DraftKings", "draftkings.com"), ("bet365", "bet365.com")
    ]
}

extension String {
    /// Garde les deux derniers mots ensemble : jamais un mot seul sur la dernière ligne d'un titre.
    /// Un « ? » ou un « ! » seul ne compte pas comme un mot.
    var tied: String {
        var words = split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        guard words.count > 2 else { return self }
        var end = words.removeLast()
        if end.count == 1, words.count > 2 { end = words.removeLast() + "\u{00A0}" + end }
        return words.joined(separator: " ") + "\u{00A0}" + end
    }
}
