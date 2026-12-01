import SwiftUI

struct RestorePasswordView: View {
    @Binding var password: String
    let inlineError: String?
    let onUnlock: () -> Void

    var body: some View {
        Form {
            Section {
                SecureField("Backup Password", text: $password)
                    .textContentType(.password)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .onSubmit {
                        if !password.isEmpty { onUnlock() }
                    }

                if let inlineError {
                    Text(inlineError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            } header: {
                Text("Encrypted Backup")
            } footer: {
                Text("Enter the password you used when exporting this backup.")
            }

            Section {
                Button {
                    onUnlock()
                } label: {
                    HStack {
                        Spacer()
                        Text("Unlock Backup")
                            .fontWeight(.semibold)
                        Spacer()
                    }
                }
                .disabled(password.isEmpty)
            }
        }
    }
}

struct RestoreDamagedView: View {
    let inspection: BackupInspection
    @Binding var isConfirmingRescue: Bool
    let onCancel: () -> Void
    let onRescueConfirmed: () -> Void

    var body: some View {
        List {
            Section {
                Label {
                    Text("Some attachments in this backup are missing or damaged. No data has been changed.")
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .accessibilityHidden(true)
                }
            } footer: {
                Text("Cancel and try another backup file if available.")
            }

            Section("Affected Records") {
                ForEach(inspection.damagedRecords) { record in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(
                            record.hospitalName.isEmpty
                                ? String(localized: "Hospital or Clinic Not Set")
                                : record.hospitalName
                        )
                        .font(.headline)

                        Text(record.occurredAt, format: .dateTime.year().month().day())
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        ForEach(record.missingOrCorruptAssets, id: \.self) { asset in
                            Text(asset)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            Section {
                Button("Cancel Restore", action: onCancel)
                    .frame(maxWidth: .infinity)
                    .fontWeight(.semibold)

                if inspection.canRescueIntactRecords {
                    Button("Skip Damaged & Restore Intact Records", role: .destructive) {
                        isConfirmingRescue = true
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .confirmationDialog(
            "Skip Damaged Records?",
            isPresented: $isConfirmingRescue,
            titleVisibility: .visible
        ) {
            Button("Restore \(inspection.intactRecords.count) Intact Records", role: .destructive) {
                onRescueConfirmed()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                """
                Only the \(inspection.intactRecords.count) intact records will be restored. \
                Damaged records will be skipped completely and will not be partially imported.
                """
            )
        }
    }
}

struct RestorePreviewView: View {
    let inspection: BackupInspection
    let allowPartialRescue: Bool
    @Binding var conflictStrategy: RestoreConflictStrategy
    let onConfirm: () -> Void

    var body: some View {
        Form {
            Section("Backup Summary") {
                RestoreCountRow(label: "Records in Backup", count: inspection.totalBackupRecords)
                RestoreCountRow(label: "New Records to Add", count: inspection.newCount)
                RestoreCountRow(label: "Already on This Device", count: inspection.identicalCount)
                if inspection.hasConflicts {
                    RestoreCountRow(label: "Records with Differences", count: inspection.conflictCount)
                }
                if allowPartialRescue, inspection.hasDamagedRecords {
                    RestoreCountRow(label: "Damaged Records Skipped", count: inspection.damagedRecords.count)
                }
            }

            if inspection.hasConflicts {
                Section {
                    Picker("Conflict Resolution", selection: $conflictStrategy) {
                        ForEach(RestoreConflictStrategy.allCases) { strategy in
                            Text(strategy.title).tag(strategy)
                        }
                    }
                    .pickerStyle(.inline)
                } header: {
                    Text("When Records Differ")
                } footer: {
                    Text("Records that exist only on this device are never deleted.")
                }
            }

            Section {
                Button {
                    onConfirm()
                } label: {
                    HStack {
                        Spacer()
                        Text("Restore Records")
                            .fontWeight(.semibold)
                        Spacer()
                    }
                }
            } footer: {
                if !inspection.hasConflicts {
                    Text("Records that exist only on this device are never deleted.")
                }
            }
        }
    }
}

struct RestoreCompletedView: View {
    let result: RestoreResult
    let onDone: () -> Void

    var body: some View {
        Form {
            Section {
                VStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.largeTitle)
                        .foregroundStyle(.green)
                        .accessibilityHidden(true)
                    Text("Restore Complete")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }

            Section("Summary") {
                RestoreCountRow(label: "Records Added", count: result.insertedCount)
                RestoreCountRow(label: "Records Updated", count: result.updatedCount)
                RestoreCountRow(label: "Records Skipped", count: result.skippedCount)
                if result.skippedDamagedCount > 0 {
                    RestoreCountRow(label: "Damaged Records Skipped", count: result.skippedDamagedCount)
                }
            }

            Section {
                Button("Done", action: onDone)
                    .frame(maxWidth: .infinity)
                    .fontWeight(.semibold)
            }
        }
    }
}

struct RestoreCountRow: View {
    let label: LocalizedStringResource
    let count: Int

    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Text(count, format: .number)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}
