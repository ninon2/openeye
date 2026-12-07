import Foundation
import OpenEyeCore

/// Journal signé et chaîné, dans le conteneur sandbox de l'app (docs/journal.md).
/// Lisible par l'enfant depuis l'interface : c'est aussi un outil de transparence.
@MainActor
final class JournalStore: ObservableObject {
    @Published private(set) var entries: [JournalEntry] = []
    /// Message affiché si l'ancien fichier était illisible, ou si le journal n'est plus écrit.
    @Published private(set) var warning: String?

    private let journal: DurableJournal
    private let signer: MacSigner

    init(signer: MacSigner) {
        self.signer = signer
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("OpenEye", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let fileURL = folder.appendingPathComponent("journal.bin")

        var chain = JournalChain()
        var warning: String?
        if let data = try? Data(contentsOf: fileURL) {
            do {
                chain = try JournalChain(encoded: data)
            } catch {
                // On ne réécrit jamais par-dessus une preuve : l'ancien fichier est mis de côté.
                let aside = folder.appendingPathComponent("journal-illisible-\(wallClockMilliseconds()).bin")
                try? FileManager.default.moveItem(at: fileURL, to: aside)
                warning = "L'ancien journal était illisible : il a été mis de côté et un nouveau a commencé."
            }
        }
        // Écriture atomique : une coupure laisse l'ancien fichier complet.
        let journal = DurableJournal(chain: chain, signer: signer) { try $0.write(to: fileURL, options: [.atomic]) }
        // Purge des entrées de plus de 30 jours, écrite en un remplacement atomique.
        try? journal.purge(now: wallClockMilliseconds())
        if (try? journal.chain.encoded.write(to: fileURL, options: [.atomic])) == nil {
            warning = "Impossible d'enregistrer le journal."
        }
        self.journal = journal
        self.warning = warning
        entries = journal.chain.entries
    }

    var head: (seq: UInt64, hash: Data) { journal.chain.head }

    /// Renvoie faux si l'entrée n'a PAS pu être écrite : l'appelant ne doit alors pas agir (ouvrir une session,
    /// verrouiller). Une action sans trace dans le journal romprait la promesse de transparence.
    @discardableResult
    func append(_ event: JournalEvent, data: Data = Data()) -> Bool {
        do {
            try journal.append(event, data: data, timestamp: wallClockMilliseconds())
            entries = journal.chain.entries
            return true
        } catch {
            warning = "Impossible d'écrire dans le journal."
            return false
        }
    }

    func anchorProof(seq: UInt64) -> JournalAnchorProof { journal.chain.anchorProof(seq: seq) }

    func verify() -> JournalVerification {
        JournalChain.verify(journal.chain.entries, macIdentity: signer.publicKey)
    }
}

extension JournalEvent {
    var label: String {
        switch self {
        case .appStarted: return "App démarrée"
        case .paired: return "iPhone appairé"
        case .revoked: return "iPhone révoqué"
        case .sessionOpened: return "Visionnage ouvert (preuve Face ID)"
        case .sessionClosed: return "Visionnage fermé"
        case .captureStarted: return "Capture démarrée"
        case .captureStopped: return "Capture arrêtée"
        case .cameraStarted: return "Caméra partagée avec le parent"
        case .cameraStopped: return "Partage de la caméra arrêté"
        case .permissionDenied: return "Autorisation de capture refusée"
        case .authFailures: return "Paquets invalides en rafale"
        case .purgeCheckpoint: return "Purge des entrées de plus de 30 jours"
        case .lock: return "Écran verrouillé par le parent (preuve Face ID)"
        case .unlock: return "Écran déverrouillé par le parent (preuve Face ID)"
        }
    }
}
