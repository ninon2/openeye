import Foundation

/// Journal dont chaque entrée est écrite sur disque AVANT d'être considérée comme ajoutée.
/// Si l'écriture échoue, la chaîne en mémoire revient à son état précédent : la tête annoncée au parent
/// (Heartbeat) ne dépasse jamais ce qui est réellement enregistré, et l'appelant sait qu'il ne peut pas agir.
/// À utiliser depuis une seule file d'exécution.
public final class DurableJournal {
    public private(set) var chain: JournalChain
    private let signer: any Signer
    private let write: (Data) throws -> Void

    /// - Parameter write: écriture atomique du fichier complet (ancien fichier intact en cas d'échec).
    public init(chain: JournalChain, signer: any Signer, write: @escaping (Data) throws -> Void) {
        self.chain = chain
        self.signer = signer
        self.write = write
    }

    /// Ajoute, signe et écrit une entrée. En cas d'erreur, rien n'a changé.
    @discardableResult
    public func append(_ event: JournalEvent, data: Data = Data(), timestamp: UInt64) throws -> JournalEntry {
        let backup = chain
        do {
            let entry = try chain.append(event, data: data, timestamp: timestamp, signer: signer)
            try write(chain.encoded)
            return entry
        } catch let error as JournalError {
            chain = backup
            throw error
        } catch {
            chain = backup
            throw JournalError.writeFailed
        }
    }

    /// Purge des entrées trop anciennes, puis écriture. En cas d'erreur, rien n'a changé.
    public func purge(now: UInt64) throws {
        let backup = chain
        do {
            try chain.purge(now: now, signer: signer)
            guard chain.entries != backup.entries else { return }
            try write(chain.encoded)
        } catch let error as JournalError {
            chain = backup
            throw error
        } catch {
            chain = backup
            throw JournalError.writeFailed
        }
    }
}
