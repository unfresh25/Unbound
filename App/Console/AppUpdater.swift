import Foundation
import Observation
import OSLog
import Sparkle
import UnboundCore

/// Updates Unbound with Sparkle. Sparkle's own windows need a mouse, so this shows everything in
/// the console instead: a notice, a button in the menu and a confirmation.
@Observable
final class AppUpdater: NSObject, SPUUserDriver {
    @ObservationIgnored weak var console: ConsoleModel?

    private var updater: SPUUpdater?
    @ObservationIgnored private var stage = Stage.idle
    /// The newer version found; nil when there is none at hand.
    @ObservationIgnored private var version: String?
    /// The player already said yes, so the update goes ahead as soon as it's found.
    @ObservationIgnored private var confirmed = false
    @ObservationIgnored private var expectedBytes: UInt64 = 0
    @ObservationIgnored private var receivedBytes: UInt64 = 0
    @ObservationIgnored private let log = Logger(subsystem: "io.github.unbound", category: "update")

    /// What Sparkle is waiting for.
    private enum Stage {
        case idle
        case found((SPUUserUpdateChoice) -> Void)
        case downloading
        /// Downloaded and checked; answering closes Unbound and opens the new one.
        case ready((SPUUserUpdateChoice) -> Void)
    }

    var isAvailable: Bool { updater != nil }

    /// Starts the daily check. Debug builds never update: they would be replaced by the release.
    func start() {
        #if !DEBUG
        let updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: nil)
        do {
            try updater.start()
            self.updater = updater
        } catch {
            log.error("updates are off: \(String(describing: error), privacy: .public)")
        }
        #endif
    }

    /// "Buscar actualizaciones…" in the Mac menu bar.
    func check() {
        if case .downloading = stage { return }
        if let version {
            console?.offerUpdate(version)
        } else {
            updater?.checkForUpdates()
        }
    }

    /// The player confirmed. Nothing may be running that closing Unbound would interrupt.
    func install() async {
        if let reason = await console?.updateBlocker() {
            console?.flash(reason)
            return
        }
        switch stage {
        case .idle:
            // The last try failed: look again and go ahead.
            confirmed = true
            updater?.checkForUpdates()
        case .found(let reply):
            startDownload(reply)
        case .ready(let reply):
            reply(.install)
        case .downloading:
            break
        }
    }

    private func startDownload(_ reply: (SPUUserUpdateChoice) -> Void) {
        stage = .downloading
        confirmed = false
        expectedBytes = 0
        receivedBytes = 0
        console?.updateVersion = nil
        showProgress()
        reply(.install)
    }

    private func showProgress() {
        let version = version ?? ""
        guard expectedBytes > 0 else {
            console?.notice = String(localized: "Descargando Unbound \(version)…")
            return
        }
        let share = min(Double(receivedBytes) / Double(expectedBytes), 1)
        let text = String(localized: "Descargando Unbound \(version): \(share.formatted(.percent.precision(.fractionLength(0))))")
        if console?.notice != text { console?.notice = text }
    }

    // MARK: - SPUUserDriver

    /// Sparkle only asks when Info.plist doesn't already say to check.
    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: true, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        console?.notice = String(localized: "Buscando actualizaciones…")
    }

    func showUpdateFound(with appcastItem: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        let found = appcastItem.displayVersionString
        version = found
        if confirmed {
            startDownload(reply)
            return
        }
        stage = .found(reply)
        console?.notice = nil
        console?.updateVersion = found
        if state.userInitiated {
            console?.offerUpdate(found)
        } else {
            console?.flash(String(localized: "Unbound \(found) está disponible. Actualízalo desde el menú."))
        }
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}

    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}

    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        version = nil
        console?.updateVersion = nil
        console?.notice = nil
        console?.flash(String(localized: "Tienes la última versión de Unbound."))
        acknowledgement()
    }

    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        log.error("update failed: \(String(describing: error), privacy: .public)")
        console?.notice = nil
        // Keeps offering a version already found, to try again.
        console?.updateVersion = version
        console?.flash(version == nil
            ? String(localized: "No se pudo buscar actualizaciones.")
            : String(localized: "No se pudo actualizar Unbound."))
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {}

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        expectedBytes = expectedContentLength
    }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        receivedBytes += length
        showProgress()
    }

    func showDownloadDidStartExtractingUpdate() {
        console?.notice = String(localized: "Preparando la actualización…")
    }

    func showExtractionReceivedProgress(_ progress: Double) {}

    /// Goes ahead unless a game was opened meanwhile; then the menu offers it again.
    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        stage = .ready(reply)
        console?.notice = nil
        console?.updateVersion = version
        Task { await install() }
    }

    /// Sparkle asks Unbound to quit next; the quit flow closes Steam first.
    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {
        console?.updateVersion = nil
        console?.notice = String(localized: "Actualizando Unbound…")
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
        acknowledgement()
    }

    /// The session ended, whatever the reason.
    func dismissUpdateInstallation() {
        stage = .idle
        confirmed = false
    }

    func showUpdateInFocus() {
        if let version { console?.offerUpdate(version) }
    }
}
