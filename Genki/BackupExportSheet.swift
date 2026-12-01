import SwiftUI
import UniformTypeIdentifiers

/// Backup export flow: Encrypted (`.genkibackup`, default) or Plain (`.zip`) (UC7, D-022, D-023, D-032).
struct BackupExportSheet: View {
    let records: [HealthRecord]

    @Environment(\.dismiss) private var dismiss

    @State private var form = BackupExportFormState()
    @State private var isGenerating = false
    @State private var exportDocument: BackupFileDocument?
    @State private var exportFileName = ""
    @State private var exportContentType: UTType = .genkiBackup
    @State private var pendingRecordCount = 0
    @State private var pendingByteCount = 0
    @State private var isPresentingExporter = false
    @State private var completedSummary: ExportSummary?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                if let summary = completedSummary {
                    BackupExportCompletedView(summary: summary) {
                        dismiss()
                    }
                } else {
                    exportForm
                }
            }
            .navigationTitle("Export Backup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(completedSummary == nil ? "Cancel" : "Done") {
                        dismiss()
                    }
                    .disabled(isGenerating)
                }
            }
            .fileExporter(
                isPresented: $isPresentingExporter,
                document: exportDocument,
                contentType: exportContentType,
                defaultFilename: exportFileName
            ) { result in
                handleExportResult(result)
            }
            .onChange(of: isPresentingExporter) { _, isPresented in
                if !isPresented {
                    exportDocument = nil
                }
            }
            .alert(
                "Unable to Export Backup",
                isPresented: Binding(isPresenting: $errorMessage)
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private var exportForm: some View {
        Form {
            Section {
                Picker("Backup Format", selection: $form.format) {
                    ForEach(BackupFormatOption.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("Backup Format")
            } footer: {
                Text(
                    form.format == .encrypted
                        ? "Creates a password-encrypted .genkibackup file containing all records and original images."
                        : "Creates an unencrypted standard .zip archive with readable JSON and original image files."
                )
            }

            if form.format == .encrypted {
                encryptedPasswordSection
            } else {
                plainWarningSection
            }

            Section {
                Button {
                    Task { await prepareExport() }
                } label: {
                    HStack {
                        Spacer()
                        if isGenerating {
                            ProgressView()
                                .padding(.trailing, 8)
                            Text("Preparing Backup…")
                        } else {
                            Text("Choose Save Location…")
                                .fontWeight(.semibold)
                        }
                        Spacer()
                    }
                }
                .disabled(!form.canExport || isGenerating || records.isEmpty)
            } footer: {
                Text("\(records.count) health records will be included.")
            }
        }
    }

    private var encryptedPasswordSection: some View {
        Section {
            SecureField("Password (at least 8 characters)", text: $form.password)
                .textContentType(.newPassword)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)

            SecureField("Confirm Password", text: $form.confirmPassword)
                .textContentType(.newPassword)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)

            if !form.password.isEmpty, form.validationIssue == .passwordTooShort {
                Text("Password must be at least 8 characters.")
                    .font(.footnote)
                    .foregroundStyle(.red)
            } else if !form.confirmPassword.isEmpty, form.validationIssue == .passwordsDoNotMatch {
                Text("Passwords do not match.")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        } header: {
            Text("Backup Password")
        } footer: {
            Text("If you forget this password, this backup cannot be recovered.")
        }
    }

    private var plainWarningSection: some View {
        Section {
            Label {
                Text("Anyone who obtains a plain backup file can read all of your health records and images.")
                    .font(.subheadline)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
            }

            Toggle("I understand this backup is not encrypted", isOn: $form.acknowledgedPlainRisk)
        } header: {
            Text("Unencrypted Backup Warning")
        }
    }

    private func prepareExport() async {
        guard !isGenerating else { return }
        isGenerating = true
        defer { isGenerating = false }

        let packages = records.map(BackupMapper.makePackage(from:))
        let mode = form.exportMode
        let contentType = form.contentType
        let fileName = form.defaultFileName()

        do {
            let archiveData = try await BackupExporter.exportAsync(packages: packages, mode: mode)
            exportDocument = BackupFileDocument(data: archiveData)
            exportFileName = fileName
            exportContentType = contentType
            pendingRecordCount = packages.count
            pendingByteCount = archiveData.count
            isPresentingExporter = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func handleExportResult(_ result: Result<URL, Error>) {
        exportDocument = nil
        switch result {
        case .success:
            completedSummary = ExportSummary(
                recordCount: pendingRecordCount,
                byteCount: pendingByteCount
            )
        case .failure(let error):
            if (error as? CocoaError)?.code == .userCancelled {
                return
            }
            errorMessage = error.localizedDescription
        }
    }
}

private struct ExportSummary {
    let recordCount: Int
    let byteCount: Int
}

private struct BackupExportCompletedView: View {
    let summary: ExportSummary
    let onDone: () -> Void

    private var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(summary.byteCount), countStyle: .file)
    }

    var body: some View {
        ContentUnavailableView {
            Label {
                Text("Backup Saved")
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
        } description: {
            Text("\(summary.recordCount) records saved (\(formattedSize)).")
        } actions: {
            Button("Done", action: onDone)
                .buttonStyle(.borderedProminent)
        }
    }
}
