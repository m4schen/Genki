import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Backup restore flow supporting `.genkibackup` and `.zip`, D-031 Q-1 conflict strategies,
/// and D-031 Q-2 corrupt-asset fail-closed with explicitly warned intact-only rescue (UC8).
struct BackupRestoreSheet: View {
    let initialURL: URL?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var phase: RestorePhase = .pickFile
    @State private var isPresentingImporter = false
    @State private var password = ""
    @State private var conflictStrategy: RestoreConflictStrategy = .keepLocal
    @State private var isConfirmingRescue = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Restore from Backup")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(isCompleted ? "Done" : "Cancel") {
                            dismiss()
                        }
                        .disabled(isLoading)
                    }
                }
                .fileImporter(
                    isPresented: $isPresentingImporter,
                    allowedContentTypes: [.genkiBackup, .zip]
                ) { result in
                    handlePickedFile(result)
                }
                .alert(
                    "Unable to Restore Backup",
                    isPresented: Binding(isPresenting: $errorMessage)
                ) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(errorMessage ?? "")
                }
                .task {
                    if let initialURL {
                        await loadArchive(from: initialURL)
                    }
                }
        }
    }

    private var isCompleted: Bool {
        if case .completed = phase { return true }
        return false
    }

    private var isLoading: Bool {
        if case .loading = phase { return true }
        return false
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .pickFile:
            ContentUnavailableView {
                Label("Restore from Backup", systemImage: "square.and.arrow.down")
            } description: {
                Text(
                    """
                    Choose a Genki encrypted backup (.genkibackup) or plain backup (.zip). \
                    Existing records on this device will never be deleted.
                    """
                )
            } actions: {
                Button("Choose Backup File") {
                    isPresentingImporter = true
                }
                .buttonStyle(.borderedProminent)
            }

        case .loading(let message):
            VStack(spacing: 14) {
                ProgressView()
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .needsPassword(let archiveData, let inlineError):
            RestorePasswordView(
                password: $password,
                inlineError: inlineError
            ) {
                Task { await inspectArchive(archiveData, password: password) }
            }

        case .damaged(let inspection):
            RestoreDamagedView(
                inspection: inspection,
                isConfirmingRescue: $isConfirmingRescue,
                onCancel: { dismiss() },
                onRescueConfirmed: {
                    conflictStrategy = .keepLocal
                    phase = .preview(inspection, allowPartialRescue: true)
                }
            )

        case .preview(let inspection, let allowPartialRescue):
            RestorePreviewView(
                inspection: inspection,
                allowPartialRescue: allowPartialRescue,
                conflictStrategy: $conflictStrategy
            ) {
                applyRestore(inspection, allowPartialRescue: allowPartialRescue)
            }

        case .completed(let result):
            RestoreCompletedView(result: result) {
                dismiss()
            }
        }
    }

    private func handlePickedFile(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            Task { await loadArchive(from: url) }
        case .failure(let error):
            if (error as? CocoaError)?.code == .userCancelled {
                return
            }
            errorMessage = error.localizedDescription
        }
    }

    private func loadArchive(from url: URL) async {
        phase = .loading("Reading backup file…")
        do {
            let archiveData = try await BackupFileReader.readArchiveDataAsync(from: url)
            guard let format = EncryptedArchiveCodec.detectFormat(of: archiveData) else {
                throw BackupError.unsupportedFormat
            }
            switch format {
            case .encryptedAEA:
                password = ""
                phase = .needsPassword(archiveData: archiveData, errorMessage: nil)
            case .plainZip:
                await inspectArchive(archiveData, password: nil)
            }
        } catch {
            phase = .pickFile
            errorMessage = error.localizedDescription
        }
    }

    private func inspectArchive(_ archiveData: Data, password: String?) async {
        phase = .loading("Verifying backup…")
        do {
            let localRecords = try modelContext
                .fetch(FetchDescriptor<HealthRecord>())
                .map { BackupMapper.makePackage(from: $0).record }
            let inspection = try await BackupRestoreEngine.inspectAsync(
                archiveData: archiveData,
                password: password,
                localRecords: localRecords
            )
            if inspection.hasDamagedRecords {
                phase = .damaged(inspection)
            } else {
                conflictStrategy = .keepLocal
                phase = .preview(inspection, allowPartialRescue: false)
            }
        } catch BackupError.wrongPassword {
            phase = .needsPassword(
                archiveData: archiveData,
                errorMessage: BackupError.wrongPassword.errorDescription
            )
        } catch BackupError.passwordRequired {
            phase = .needsPassword(
                archiveData: archiveData,
                errorMessage: BackupError.passwordRequired.errorDescription
            )
        } catch {
            phase = .pickFile
            errorMessage = error.localizedDescription
        }
    }

    private func applyRestore(_ inspection: BackupInspection, allowPartialRescue: Bool) {
        do {
            let result = try BackupRestoreEngine.apply(
                inspection,
                strategy: conflictStrategy,
                allowPartialRescue: allowPartialRescue,
                in: modelContext
            )
            phase = .completed(result)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private enum RestorePhase {
    case pickFile
    case loading(LocalizedStringResource)
    case needsPassword(archiveData: Data, errorMessage: String?)
    case damaged(BackupInspection)
    case preview(BackupInspection, allowPartialRescue: Bool)
    case completed(RestoreResult)
}
