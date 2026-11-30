import PhotosUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers
import VisionKit

/// The add-record form (UC1, UC2). It owns only UI state. Every rule about
/// the record lives in `RecordDraft`, where it's unit-tested.
struct NewHealthRecordView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var draft = RecordDraft()

    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var isShowingScanner = false
    @State private var isRecognizing = false
    @State private var isMoreExpanded = false
    @State private var isOCRExpanded = false
    @State private var errorMessage: String?
    @State private var saveErrorMessage: String?
    @FocusState private var focusedField: RecordFormField?

    var body: some View {
        NavigationStack {
            Form {
                RecordBasicsSection(draft: $draft, focusedField: $focusedField)
                RecordConclusionSection(draft: $draft, focusedField: $focusedField)
                attachmentsSection
                RecordMoreSection(
                    draft: $draft,
                    isExpanded: $isMoreExpanded,
                    focusedField: $focusedField
                )
                RecordOCRSection(
                    draft: $draft,
                    isExpanded: $isOCRExpanded,
                    focusedField: $focusedField
                )
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Add Record")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .disabled(isRecognizing)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                    }
                    .fontWeight(.semibold)
                    .disabled(isRecognizing)
                }

                ToolbarItemGroup(placement: .keyboard) {
                    Button {
                        moveFocus(by: -1)
                    } label: {
                        Image(systemName: "chevron.up")
                    }
                    .accessibilityLabel("Previous Field")
                    .disabled(previousField == nil)

                    Button {
                        moveFocus(by: 1)
                    } label: {
                        Image(systemName: "chevron.down")
                    }
                    .accessibilityLabel("Next Field")
                    .disabled(nextField == nil)

                    Spacer()

                    Button("Done") {
                        focusedField = nil
                    }
                }
            }
            .interactiveDismissDisabled(isRecognizing)
            .sheet(isPresented: $isShowingScanner) {
                DocumentScannerView(
                    onComplete: { pages in
                        isShowingScanner = false
                        addScannedPages(pages)
                    },
                    onCancel: {
                        isShowingScanner = false
                    },
                    onFailure: { error in
                        isShowingScanner = false
                        errorMessage = error.localizedDescription
                    }
                )
                .ignoresSafeArea()
            }
            .onChange(of: selectedPhotos) { _, items in
                guard !items.isEmpty else { return }
                importPhotos(items)
            }
            .alert(
                "Unable to Process File",
                isPresented: Binding(isPresenting: $errorMessage)
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? String(localized: "Please try again."))
            }
            .alert(
                "Unable to Save Record",
                isPresented: Binding(isPresenting: $saveErrorMessage)
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(saveErrorMessage ?? String(localized: "Please try again."))
            }
        }
    }

    // MARK: Sections

    private var attachmentsSection: some View {
        Section {
            if !draft.attachments.isEmpty {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 12) {
                        ForEach(draft.attachments) { attachment in
                            AttachmentDraftThumbnail(
                                attachment: attachment,
                                displayName: draft.displayName(for: attachment),
                                onDelete: {
                                    draft.removeAttachment(id: attachment.id)
                                }
                            )
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }

            if VNDocumentCameraViewController.isSupported {
                Button {
                    focusedField = nil
                    isShowingScanner = true
                } label: {
                    Label("Scan Paper Document", systemImage: "doc.viewfinder")
                }
            }

            PhotosPicker(
                selection: $selectedPhotos,
                maxSelectionCount: 20,
                matching: .images
            ) {
                Label("Add Photos or Medical Images", systemImage: "photo.on.rectangle.angled")
            }

            if isRecognizing {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Recognizing on device…")
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            HStack {
                Text("Documents & Images")
                Spacer()
                if !draft.attachments.isEmpty {
                    Text("\(draft.attachments.count) items")
                }
            }
        } footer: {
            Text(
                """
                Original images of reports, X-rays, and fundus photos are always kept. \
                OCR only helps fill empty fields.
                """
            )
        }
    }

    // MARK: Keyboard focus

    private var focusOrder: [RecordFormField] {
        RecordFormField.focusOrder(isMoreExpanded: isMoreExpanded, isOCRExpanded: isOCRExpanded)
    }

    private var previousField: RecordFormField? {
        focusedField?.adjacent(by: -1, in: focusOrder)
    }

    private var nextField: RecordFormField? {
        focusedField?.adjacent(by: 1, in: focusOrder)
    }

    private func moveFocus(by offset: Int) {
        focusedField = focusedField?.adjacent(by: offset, in: focusOrder)
    }

    // MARK: Actions

    private func addScannedPages(_ pages: [Data]) {
        pages.forEach { draft.addScannedPage($0) }
        recognizeText(in: pages)
    }

    private func importPhotos(_ items: [PhotosPickerItem]) {
        isRecognizing = true
        errorMessage = nil

        Task {
            do {
                var images: [Data] = []
                for item in items {
                    guard let data = try await item.loadTransferable(type: Data.self) else {
                        continue
                    }
                    let contentType = item.supportedContentTypes.first?.identifier
                        ?? UTType.image.identifier
                    draft.addImportedImage(data, contentType: contentType)
                    images.append(data)
                }

                selectedPhotos = []
                recognizeText(in: images)
            } catch {
                isRecognizing = false
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Runs on-device OCR on newly added images and hands the text to the
    /// draft, which decides which fields it may fill.
    private func recognizeText(in images: [Data]) {
        guard !images.isEmpty else {
            isRecognizing = false
            return
        }

        isRecognizing = true
        Task {
            defer { isRecognizing = false }
            do {
                let text = try await OCRService.recognize(imageData: images)
                draft.applyRecognizedText(text)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func save() {
        do {
            try draft.save(in: modelContext)
            dismiss()
        } catch {
            saveErrorMessage = error.localizedDescription
        }
    }
}
