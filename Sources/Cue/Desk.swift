import AppKit
import SwiftUI
import AVFoundation
import UniformTypeIdentifiers
import CueCore

enum Page: String, CaseIterable {
    case meeting = "Meeting"
    case profile = "My profile"
    case sources = "Sources"
    case history = "Conversation"
    case sharing = "Sharing"
    case settings = "Connections"
    var symbol: String {
        switch self {
        case .meeting: "waveform"
        case .profile: "person.crop.circle"
        case .sources: "book.closed"
        case .history: "text.bubble"
        case .sharing: "rectangle.on.rectangle"
        case .settings: "slider.horizontal.3"
        }
    }
}

enum SourceChoice: Equatable {
    case note(URL)
    case remote(GitHubSource,Bool)
    case history(CommitFeed,Bool)
    var key: String {
        switch self {
        case .note(let url): url.path
        case .remote(let source,_): source.key
        case .history(let feed,_): feed.key
        }
    }
    var label: String {
        switch self {
        case .note(let url): url.lastPathComponent
        case .remote(let source,_): "\(source.repo)/\(source.file)"
        case .history(let feed,_): "\(feed.repo) · commits"
        }
    }
    var schedule: RefreshSchedule {
        switch self {
        case .note: return .file
        case .history(let feed,let key): return .git(fixed:!feed.ref.isEmpty,authenticated:key)
        case .remote(let remote,let key): return .git(fixed:!remote.ref.isEmpty,authenticated:key)
        }
    }
    func load(known: CueCore.Document?) async throws -> CueCore.Document {
        switch self {
        case .note(let url): return try NoteReader.load(url)
        case .history(let feed,let useKey):
            let key = useKey ? try Credential.github.read() : nil
            if useKey && key == nil { throw CueError.credentials }
            return try await feed.load(token:key)
        case .remote(let source,let useKey):
            let key = useKey ? try Credential.github.read() : nil
            if useKey && key == nil { throw CueError.credentials }
            return try await source.load(token:key,known:known)
        }
    }
}

@MainActor final class Desk: ObservableObject {
    @Published var page: Page = .meeting {
        didSet { if page != oldValue { hoverCard(false); updateWindows() } }
    }
    @Published var meeting = Meeting()
    @Published var consent = Consent()
    @Published var locked = false
    @Published var presenting = false
    @Published var preparingFeed = false
    @Published var sharingMessage = ""
    @Published var shareApproved = false
    let presenter = Presenter()
    let windowCheck = ShareProbe()
    @Published var probing = false
    @Published var practicing = false
    @Published var probeResult = ""
    var feedWork: Task<Void,Never>?
    var feedIdentity = UUID()
    @Published var running = false
    @Published var starting = false
    @Published var message = ""
    @Published var hasSpeech = false
    @Published var installing = false
    @Published var proof = false
    @Published var reading = false
    @Published var textSize: CGFloat = 23
    func toggleReading() {
        guard meeting.visible != nil, !locked else { return }
        reading.toggle()
        if reading { proof = false }
        updateHold()
        updateWindows()
    }
    @Published var pin = false
    private var overCard = false
    @Published var demoStep: Int?
    @Published var elapsed = 0
    @Published var name = "Nazeeh"
    @Published var identity: Profile?
    @Published var draft = Profile()
    @Published var draftChanged = false
    @Published var library = ProfileBook()
    @Published var profileMessage = ""
    func snapshotCancelled() { snapshot.cancel(); allowSnapshot = false; speech.stopSpeaking(at:.immediate) }
    @Published var entries = [SourceChoice]()
    @Published var sourceState = [String:String]()
    @Published var sync = true
    @Published var voiceExample = false
    private let speech = AVSpeechSynthesizer()
    @Published var provider = ProviderConfig(.local) {
        didSet { if provider != oldValue { invalidateProvider() } }
    }
    @Published var shareText = false {
        didSet {
            if !shareText { matchEnabled = false; cancelRank() }
            else if !oldValue { consent.confirmed = false; modelRequests = 0 }
        }
    }
    @Published var matchEnabled = false {
        didSet {
            if matchEnabled != oldValue {
                consent.confirmed = false
                if !matchEnabled { cancelRank() }
            }
        }
    }
    @Published var suggestedCard: Reply?
    @Published var matching = false
    private var selectedCard: (PromptMatch,Citation)?
    var canSearchAnswers: Bool {
        guard !isDemo, !locked, !matching, matchEnabled, !meeting.hidden, advisorReady,
              provider.advisor != .local, modelRequests < 25 else { return false }
        return meeting.matchingPrompts() != nil
    }
    func searchAnswers() {
        guard canSearchAnswers, let plan = meeting.matchingPrompts() else { return }
        cancelRank()
        matching = true
        modelRequests += 1
        let ticket = UUID(), config = provider
        rankTicket = ticket
        rankTask = Task {
            defer { if rankTicket == ticket { matching = false } }
            do {
                let choice = try await config.rank(plan.input)
                guard !Task.isCancelled, ticket == rankTicket, meeting.generation == plan.generation else { return }
                if let choice, let reply = meeting.matchedAnswer(plan,choice:choice) {
                    selectedCard = (plan,choice)
                    suggestedCard = reply
                    if !proof { showProof() }
                } else { message = "No close match. Try a different question in My profile." }
                providerState = "Checked saved questions · \(modelRequests) of 25 requests"
            } catch {
                guard !Task.isCancelled, ticket == rankTicket else { return }
                providerState = CueError.message(error)
                message = providerState
                verified = false
            }
        }
    }
    func chooseAnswer() {
        guard let (plan,choice) = selectedCard, advisorReady, matchEnabled else { return }
        let before = meeting.generation
        if meeting.useMatch(plan,choice:choice) {
            if proof { showProof() }
            changed(from:before)
        } else { cancelRank() }
    }
    @Published var verified = false
    @Published var checking = false
    @Published var providerState = ""
    @Published var ranked: Citation?
    @Published var keyWarning = ""
    @Published var typedQuestion = ""
    @Published var allowSnapshot = false
    private var refreshWork = [String:Task<Void,Never>]()
    private var tickets = [String:UUID]()
    private var startWork: Task<Void,Never>?
    private var playback: Task<Void,Never>?
    private var rankTask: Task<Void,Never>?
    private var verification: Task<Void,Never>?
    private var verifyTicket: UUID?
    private var rankTicket: UUID?
    private var modelRequests = 0
    private var lastRanking: String?
    private var begin: Date?
    private var syncTick = 0
    private var checkedAt = [String:Int]()
    private var blockedPolls = Set<String>()
    private let capture = Capture()
    private let snapshot = WindowText()
    var updateWindows: () -> Void = {}
    var showSetup: () -> Void = {}
    var collapse: () -> Void = {}
    var showProof: () -> Void = {}
    var hideAll: () -> Void = {}
    var isDemo: Bool { demoStep != nil }
    var status: String {
        if practicing { return "Practice slide" }
        if probing { return "Checking sharing" }
        if isDemo { return "Rehearsal" }
        if starting { return "Starting" }
        if running { return "Listening" }
        if meeting.paused { return "Paused" }
        return "Capture off"
    }
    var stopped: Bool { !running && !starting && !isDemo }
    var advisorReady: Bool { provider.advisor == .local || (verified && (!provider.advisor.external || shareText)) }

    func checkSpeech() {
        Task { hasSpeech = await SpeechAssets.installed() }
    }
    func installSpeech() {
        guard !installing else { return }
        installing = true
        Task {
            defer { installing = false }
            do { try await SpeechAssets.install(); message = "English speech recognition is ready" }
            catch { message = CueError.speech.rawValue }
            checkSpeech()
        }
    }

    func start() {
        guard stopped, !probing else { return }
        do { try consent.validate() } catch { message = CueError.message(error); return }
        if consent.engine == .apple && !hasSpeech { message = CueError.speech.rawValue; return }
        message = ""
        starting = true
        let settings = consent
        let offset = (meeting.turns.map(\.end).max() ?? -0.5) + 0.5
        meeting.resume()
        updateWindows()
        startWork = Task { [weak self] in
            guard let self else { return }
            do {
                try await capture.start(settings,offset:offset) { [weak self] event in
                    guard let self else { return }
                    switch event {
                    case .success(let turn):
                        let before = self.meeting.generation
                        self.meeting.ingest(turn)
                        self.changed(from:before)
                    case .failure(let error):
                        self.stop(with:CueError.message(error))
                    }
                }
                try Task.checkCancellation()
                running = true
                starting = false
                begin = Date()
                if !provider.advisor.external { modelRequests = 0 }
                updateWindows()
            } catch is CancellationError {} catch {
                guard !Task.isCancelled else { return }
                stop(with: error is CueError ? CueError.message(error) : CueError.permission.rawValue)
            }
        }
    }
    func tick() {
        guard !isDemo else { return }
        capture.check()
        if let begin { elapsed = Int(Date().timeIntervalSince(begin)) }
        let before = meeting.generation
        meeting.tick()
        changed(from:before)
        syncTick += 1
        if sync && !isDemo && !meeting.paused && !meeting.hidden {
            let publicCount = entries.filter { $0.schedule == .git(fixed:false,authenticated:false) }.count
            for entry in entries {
                guard !blockedPolls.contains(entry.key), refreshWork[entry.key] == nil,
                      let interval = entry.schedule.interval(publicCount:publicCount),
                      syncTick - (checkedAt[entry.key] ?? 0) >= interval else { continue }
                refresh(entry)
            }
        }
    }
    func changed(from old: UInt64) {
        guard old != meeting.generation else { return }
        if meeting.reply == nil && (proof || pin || meeting.holding) { clearHold() }
        cancelRank()
        updateWindows()
        if !isDemo && meeting.pending == nil { rank() }
    }
    func stop(with reason: String = "Capture paused. Confirm consent to start again.") {
        let wasSample = isDemo
        clearHold()
        stopFeed()
        sync = false
        verifyTicket = nil
        verification?.cancel()
        checking = false
        speech.stopSpeaking(at:.immediate)
        startWork?.cancel()
        startWork = nil
        playback?.cancel()
        playback = nil
        snapshot.cancel()
        capture.stop()
        stopRefresh()
        cancelRank()
        running = false
        starting = false
        begin = nil
        consent.confirmed = false
        consent.sendAudio = false
        shareText = false
        allowSnapshot = false
        stopProbe()
        if isDemo {
            let old = meeting
            meeting = Meeting(name:name)
            meeting.apply(identity)
            meeting.automatic = old.automatic
            meeting.retention = old.retention
            meeting.readingTime = old.readingTime
            meeting.hide(old.hidden)
            demoStep = nil
        }
        meeting.pause()
        proof = false
        message = wasSample ? "" : reason
        if wasSample { meeting.resume() }
        updateWindows()
    }
    func erase() {
        stop(with:"Session cleared. Saved keys are managed in Connections.")
        meeting.erase()
        consent = Consent()
        let active = identity?.id
        identity = library.profiles.first(where:{ $0.id == active })
        draft = identity ?? Profile()
        draftChanged = false
        profileMessage = ""
        name = identity?.name ?? "Nazeeh"
        meeting.apply(identity)
        meeting.pause()
        typedQuestion = ""
        entries.removeAll()
        sourceState.removeAll()
        checkedAt.removeAll()
        blockedPolls.removeAll()
        elapsed = 0
        modelRequests = 0
        lastRanking = nil
        page = .meeting
        updateWindows()
    }
    func changeName(_ value: String) {
        guard stopped, meeting.turns.isEmpty, entries.isEmpty else { return }
        name = String(value.prefix(40))
        meeting.name = name
    }

    func rehearse() {
        guard stopped, !presenting, !preparingFeed, !probing, entries.isEmpty, meeting.turns.isEmpty, meeting.documents.isEmpty else { return }
        snapshot.cancel()
        allowSnapshot = false
        stopRefresh()
        cancelRank()
        verifyTicket = nil
        verification?.cancel()
        checking = false
        let auto = meeting.automatic
        let retain = meeting.retention
        let reading = meeting.readingTime
        meeting = Meeting(name:name)
        meeting.automatic = auto
        meeting.retention = retain
        meeting.readingTime = reading
        demoStep = 0
        consent.confirmed = false
        consent.sendAudio = false
        message = "Synthetic example. Microphone and system audio capture are off."
        Rehearsal.step(0,into:&meeting)
        advance()
        playback = Task { [weak self] in
            do {
                try await Task.sleep(for:.seconds(6))
                self?.advance(automatic:true)
                try await Task.sleep(for:.seconds(8))
                self?.advance(automatic:true)
            } catch {}
        }
    }
    func advance(automatic: Bool = false) {
        guard let step = demoStep, step < 3 else { return }
        if !automatic { playback?.cancel() }
        Rehearsal.step(step+1,into:&meeting)
        if step == 0 && !meeting.automatic { meeting.hotkey() }
        demoStep = step+1
        if voiceExample && !locked && !meeting.hidden {
            let script = [Rehearsal.question,"Correction. " + Rehearsal.revision,Rehearsal.dispute]
            let utterance = AVSpeechUtterance(string:script[step])
            utterance.voice = AVSpeechSynthesisVoice(language:step == 1 ? "en-GB" : "en-US")
            speech.stopSpeaking(at:.immediate)
            speech.speak(utterance)
        }
        updateWindows()
    }
    func showStep(_ step: Int) {
        guard isDemo, !meeting.hidden, !locked, (1...3).contains(step) else { return }
        playback?.cancel()
        speech.stopSpeaking(at:.immediate)
        clearHold()
        let options = (meeting.automatic,meeting.retention,meeting.readingTime)
        meeting = Meeting(name:name)
        (meeting.automatic,meeting.retention,meeting.readingTime) = options
        for index in 0...step {
            Rehearsal.step(index,into:&meeting)
            if index == 1 && !meeting.automatic { meeting.hotkey() }
        }
        demoStep = step
        updateWindows()
    }
    func hoverCard(_ value: Bool) {
        guard value != overCard else { return }
        overCard = value
        updateHold()
    }
    func togglePin() { pin.toggle(); updateHold() }
    func updateHold() {
        let hold = meeting.visible != nil && (reading || pin || proof || overCard)
        if meeting.holding != hold { meeting.hold(hold) }
    }
    func clearHold() {
        reading = false
        overCard = false
        pin = false
        proof = false
        meeting.hold(false)
    }
    func correct(_ original: Turn, words: String,channel: Origin, speaker: String) throws {
        guard !isDemo else { return }
        let old = meeting.generation
        try meeting.edit(original.id,text:words,channel:channel,speaker:speaker)
        changed(from:old)
    }
    func forgetTurn(_ id: String) {
        let old = meeting.generation
        meeting.forgetTurn(id)
        changed(from:old)
    }
    func dismiss() {
        cancelRank()
        meeting.dismiss()
        clearHold()
        updateWindows()
    }
    func toggleHidden() {
        guard !locked else { return }
        let hide = !meeting.hidden
        meeting.hide(hide)
        clearHold()
        cancelRank()
        if hide { stopFeed(); snapshot.cancel(); speech.stopSpeaking(at:.immediate); stopRefresh(); hideAll() }
        updateWindows()
    }
    func request(_ action: QuickAction = .answer) {
        guard !meeting.paused, !meeting.hidden, !probing else { return }
        let previous = meeting.generation
        if reading { reading = false; updateHold() }
        meeting.perform(action)
        changed(from:previous)
    }
    func ask() {
        guard !meeting.hidden, !isDemo, !probing, !typedQuestion.isEmpty else { return }
        guard Safety.clean(typedQuestion) != nil else {
            message = "Question withheld. Remove sensitive text or shorten it."
            return
        }
        if meeting.paused { meeting.resume() }
        let previous = meeting.generation
        meeting.ask(typedQuestion,force:true)
        if previous == meeting.generation { message = "Question withheld. Remove sensitive text or shorten it." }
        else { typedQuestion = ""; changed(from:previous) }
    }
    func add(_ choice: SourceChoice) {
        guard !isDemo, entries.count < 8, !entries.contains(where: { $0.key == choice.key }) else { return }
        if meeting.paused { meeting.resume() }
        meeting.reselect(choice.key)
        entries.append(choice)
        refresh(choice)
    }
    func proofSources(_ reply: Reply) -> [SourceChoice] {
        guard !isDemo else { return [] }
        return entries.filter { item in
            guard let document = meeting.documents[item.key] else { return false }
            return reply.evidence.contains(where:{ document.citations.contains($0) })
        }
    }
    func refresh(_ choice: SourceChoice) {
        let key = choice.key
        guard !isDemo, !meeting.hidden, entries.contains(choice) else { return }
        refreshWork[key]?.cancel()
        checkedAt[key] = syncTick
        blockedPolls.remove(key)
        let id = UUID()
        tickets[key] = id
        sourceState[key] = "Checking…"
        refreshWork[key] = Task {
            defer { if tickets[key] == id { refreshWork[key] = nil } }
            do {
                let doc = try await choice.load(known:meeting.documents[key])
                guard !Task.isCancelled, tickets[key] == id else { return }
                let before = meeting.generation
                let applied = meeting.replace(doc)
                if !applied && meeting.documents[key]?.revision != doc.revision {
                    meeting.unavailable(key)
                    sourceState[key] = "Older than the last verified revision. Check the source before reselecting."
                } else {
                    let stale = Date().timeIntervalSince(doc.date) > 30*86400
                    sourceState[key] = "\(stale ? "Older than 30 days" : "Checked") · \(doc.revision.prefix(8)) · \(doc.citations.count) lines"
                }
                changed(from:before)
            } catch {
                guard !Task.isCancelled, tickets[key] == id else { return }
                if meeting.documents[key] != nil {
                    meeting.unavailable(key)
                    clearHold()
                    cancelRank()
                }
                let stop = RefreshSchedule.pauseAfter(error)
                if stop { blockedPolls.insert(key) }
                sourceState[key] = "Excluded · " + CueError.message(error) + (stop ? " Use Refresh to retry." : "")
                updateWindows()
            }
        }
    }
    func stopRefresh() {
        for (key,job) in refreshWork { job.cancel(); sourceState[key] = "Check cancelled" }
        tickets.removeAll()
        refreshWork.removeAll()
    }
    func remove(_ key: String) {
        tickets[key] = nil
        refreshWork.removeValue(forKey:key)?.cancel()
        checkedAt[key] = nil
        blockedPolls.remove(key)
        entries.removeAll { $0.key == key }
        sourceState[key] = nil
        meeting.forget(key)
        clearHold()
        cancelRank()
        updateWindows()
    }
    func chooseNote() {
        let panel = NSOpenPanel()
        panel.title = "Select Markdown notes for this meeting"
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [UTType(filenameExtension:"md") ?? .plainText]
        if panel.runModal() == .OK {
            let pending = panel.urls.filter { url in !entries.contains(where:{ $0.key == url.path }) }
            guard entries.count + pending.count <= 8 else {
                message = "Choose up to \(8-entries.count) more files. Nothing was added."
                return
            }
            for url in pending { add(.note(url)) }
        }
    }
    func readWindow() {
        guard allowSnapshot, !isDemo, !meeting.hidden else { return }
        allowSnapshot = false
        snapshot.choose { [weak self] result in
            guard let self, !self.meeting.hidden, !self.isDemo else { return }
            switch result {
            case .success(let doc):
                self.meeting.reselect(doc.key)
                let previous = self.meeting.generation
                self.meeting.replace(doc)
                self.changed(from:previous)
            case .failure: self.message = "Couldn’t read the selected window. Check screen recording access."
            }
        }
    }
    func invalidateProvider() {
        verifyTicket = nil
        verification?.cancel()
        lastRanking = nil
        verified = false
        checking = false
        providerState = ""
        shareText = false
        cancelRank()
    }
    func verify() {
        guard !isDemo, !locked, !meeting.hidden else { return }
        invalidateProvider()
        let client = provider
        let ticket = UUID()
        verifyTicket = ticket
        checking = true
        providerState = "Checking with a synthetic question…"
        verification = Task {
            defer { if ticket == verifyTicket { checking = false } }
            do {
                let time = try await client.verify()
                guard ticket == verifyTicket else { return }
                verified = true
                providerState = String(format:"Verified · %.2f s for the sample",time)
            } catch {
                if ticket == verifyTicket { providerState = CueError.message(error) }
            }
        }
    }
    private func rank() {
        guard advisorReady, provider.advisor != .local, modelRequests < 25,
              let input = meeting.rankingSelection() else { return }
        let fingerprint = Safety.digest(Data(input.prompt.utf8))
        guard lastRanking != fingerprint else { return }
        lastRanking = fingerprint
        modelRequests += 1
        let ticket = UUID(), generation = meeting.generation
        let config = provider
        rankTicket = ticket
        rankTask = Task {
            do {
                let result = try await config.rank(input)
                guard !Task.isCancelled, ticket == rankTicket, generation == meeting.generation else { return }
                if let result, !meeting.claims.contains(where: { $0.citation == result }) { return }
                ranked = result
                providerState = "Evidence ranked · \(modelRequests) of 25 requests"
            } catch {
                if ticket == rankTicket && !Task.isCancelled { verified = false; providerState = CueError.message(error) }
            }
        }
    }
    func cancelRank() {
        matching = false
        selectedCard = nil
        suggestedCard = nil
        ranked = nil
        rankTicket = nil
        rankTask?.cancel()
        rankTask = nil
    }
}
