import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \HealthRecord.occurredAt, order: .reverse)
    private var records: [HealthRecord]

    @State private var searchText = ""
    @State private var isShowingNewRecord = false
    @State private var isShowingExportBackup = false
    @State private var restoreRequest: RestoreSheetRequest?
    @State private var pendingOpenURL: URL?
    @State private var demoSeedError: String?
    @State private var pendingDeletion: HealthRecord?
    @State private var deletionError: String?

    private var filteredRecords: [HealthRecord] {
        RecordTimeline.filter(records, matching: searchText)
    }

    private var monthSections: [RecordMonthSection] {
        RecordTimeline.monthSections(of: filteredRecords)
    }

    private var isSearching: Bool {
        !searchText.trimmed.isEmpty
    }

    var body: some View {
        NavigationStack {
            Group {
                if filteredRecords.isEmpty {
                    ContentUnavailableView {
                        Label(
                            isSearching ? "No Search Results" : "No Health Records Yet",
                            systemImage: isSearching ? "magnifyingglass" : "heart.text.clipboard"
                        )
                    } description: {
                        Text(
                            isSearching
                                ? "Search by hospital, diagnosis, results, medications, or raw OCR text."
                                : "Keep visits, checkups, and test results from different hospitals in one place."
                        )
                    } actions: {
                        if !isSearching {
                            Button("Add Record") {
                                isShowingNewRecord = true
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                } else {
                    List {
                        ForEach(monthSections) { section in
                            Section {
                                ForEach(section.records) { record in
                                    NavigationLink {
                                        HealthRecordDetailView(record: record)
                                    } label: {
                                        HealthRecordRow(record: record)
                                    }
                                    // A swipe action, not `.onDelete`. `.onDelete` animates
                                    // the row away before the patient confirms.
                                    .swipeActions(edge: .trailing) {
                                        Button("Delete", systemImage: "trash") {
                                            pendingDeletion = record
                                        }
                                        .tint(.red)
                                    }
                                }
                            } header: {
                                Text(
                                    section.month,
                                    format: .dateTime.year().month(.wide)
                                )
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Health Records")
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search hospitals, diagnoses, or results"
            )
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        isShowingNewRecord = true
                    } label: {
                        Label("Add Record", systemImage: "plus")
                    }

                    Menu {
                        Button {
                            isShowingExportBackup = true
                        } label: {
                            Label("Export Backup…", systemImage: "square.and.arrow.up")
                        }
                        .disabled(records.isEmpty)

                        Button {
                            restoreRequest = RestoreSheetRequest(url: nil)
                        } label: {
                            Label("Restore from Backup…", systemImage: "square.and.arrow.down")
                        }
                    } label: {
                        Label("More", systemImage: "ellipsis.circle")
                    }
                }
            }
            .sheet(isPresented: $isShowingNewRecord, onDismiss: presentPendingOpenURL) {
                NewHealthRecordView()
            }
            .sheet(isPresented: $isShowingExportBackup, onDismiss: presentPendingOpenURL) {
                BackupExportSheet(records: records)
            }
            .sheet(item: $restoreRequest, onDismiss: presentPendingOpenURL) { request in
                BackupRestoreSheet(initialURL: request.url)
            }
            .onOpenURL { url in
                guard url.isFileURL else { return }
                if isShowingNewRecord || isShowingExportBackup || restoreRequest != nil {
                    pendingOpenURL = url
                    isShowingNewRecord = false
                    isShowingExportBackup = false
                    restoreRequest = nil
                } else {
                    restoreRequest = RestoreSheetRequest(url: url)
                }
            }
            .task {
                do {
                    try DemoDataSeeder.seedIfNeeded(in: modelContext)
                } catch {
                    demoSeedError = error.localizedDescription
                }
            }
            .alert(
                "Failed to Load Demo Data",
                isPresented: Binding(isPresenting: $demoSeedError)
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(demoSeedError ?? "")
            }
            .confirmationDialog(
                "Delete this record?",
                isPresented: Binding(isPresenting: $pendingDeletion),
                titleVisibility: .visible,
                presenting: pendingDeletion
            ) { record in
                Button("Delete", role: .destructive) {
                    delete(record)
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("This record and its attachments will be removed from this device and cannot be recovered.")
            }
            .alert(
                "Unable to Delete Record",
                isPresented: Binding(isPresenting: $deletionError)
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(deletionError ?? "")
            }
        }
    }

    private func presentPendingOpenURL() {
        guard let url = pendingOpenURL else { return }
        pendingOpenURL = nil
        restoreRequest = RestoreSheetRequest(url: url)
    }

    /// Runs only after the patient confirms (non-negotiable 3). It saves
    /// explicitly. If the save fails, the deletion is rolled back so the
    /// record reappears instead of being half-deleted.
    private func delete(_ record: HealthRecord) {
        withAnimation {
            modelContext.delete(record)
        }

        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            deletionError = error.localizedDescription
        }
    }
}

private struct RestoreSheetRequest: Identifiable {
    let id = UUID()
    let url: URL?
}

private struct HealthRecordRow: View {
    let record: HealthRecord

    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: record.categoryValue.symbolName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(record.categoryValue.tint)
                .frame(width: 38, height: 38)
                .background(record.categoryValue.tint.opacity(0.12))
                .clipShape(Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    Text(
                        record.hospitalName.isEmpty
                            ? String(localized: "Hospital or Clinic Not Set")
                            : record.hospitalName
                    )
                    .font(.headline)
                    .lineLimit(1)

                    if record.isDemo {
                        Text("Demo")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                }

                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(summaryIsEmpty ? .tertiary : .secondary)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    Text(record.categoryTitle)

                    if !record.department.isEmpty {
                        Text(record.department)
                    }

                    if !record.attachments.isEmpty {
                        Label {
                            Text(record.attachments.count, format: .number)
                        } icon: {
                            Image(systemName: "paperclip")
                        }
                    }
                }
                .font(.caption)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
            }

            Spacer(minLength: 4)

            Text(record.occurredAt, format: .dateTime.day())
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
    }

    private var summary: String {
        if !record.diagnosisOrConclusion.isEmpty {
            return record.diagnosisOrConclusion
        }
        if !record.visitReason.isEmpty {
            return record.visitReason
        }
        return String(localized: "No diagnosis or conclusion yet")
    }

    private var summaryIsEmpty: Bool {
        record.diagnosisOrConclusion.isEmpty && record.visitReason.isEmpty
    }
}

#Preview {
    ContentView()
        .modelContainer(
            for: [HealthRecord.self, RecordAttachment.self],
            inMemory: true
        )
}
