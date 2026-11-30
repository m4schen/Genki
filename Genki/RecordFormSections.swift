import SwiftUI

// The add-record form's text sections. Each one is a small view that edits
// the shared `RecordDraft` through `field(_:)`, so every edit is recorded as
// the patient's own (non-negotiable 6).

extension Binding where Value == RecordDraft {
    /// A binding to one field's value. Writes go through `setByUser`, so OCR
    /// knows the field is the patient's and leaves it alone.
    func field<FieldValue>(
        _ keyPath: WritableKeyPath<RecordDraft, DraftField<FieldValue>>
    ) -> Binding<FieldValue> {
        Binding<FieldValue>(
            get: { wrappedValue[keyPath: keyPath].value },
            set: { wrappedValue[keyPath: keyPath].setByUser($0) }
        )
    }
}

// MARK: - Basics

struct RecordBasicsSection: View {
    @Binding var draft: RecordDraft
    var focusedField: FocusState<RecordFormField?>.Binding

    var body: some View {
        Section {
            Picker("Record Type", selection: $draft.field(\.category)) {
                ForEach(HealthRecordCategory.allCases) { value in
                    Text(value.title).tag(value)
                }
            }
            .pickerStyle(.segmented)

            DatePicker("Date", selection: $draft.field(\.occurredAt), displayedComponents: .date)

            TextField("Hospital or Clinic", text: $draft.field(\.hospitalName))
                .textContentType(.organizationName)
                .submitLabel(.next)
                .focused(focusedField, equals: .hospital)
                .onSubmit { focusedField.wrappedValue = .department }

            TextField("Department (Optional)", text: $draft.field(\.department))
                .submitLabel(.next)
                .focused(focusedField, equals: .department)
                .onSubmit { focusedField.wrappedValue = .conclusion }
        } header: {
            Text("Basic Information")
        }
    }
}

// MARK: - Conclusion

struct RecordConclusionSection: View {
    @Binding var draft: RecordDraft
    var focusedField: FocusState<RecordFormField?>.Binding

    var body: some View {
        Section {
            TextField(
                "e.g., No remarkable findings, mild myopia, follow-up advised",
                text: $draft.field(\.diagnosisOrConclusion),
                axis: .vertical
            )
            .lineLimit(3...6)
            .focused(focusedField, equals: .conclusion)
        } header: {
            Text("Diagnosis or Conclusion")
        } footer: {
            Text("For checkups or tests without a diagnosis, record the report's conclusion.")
        }
    }
}

// MARK: - More information

struct RecordMoreSection: View {
    @Binding var draft: RecordDraft
    @Binding var isExpanded: Bool
    var focusedField: FocusState<RecordFormField?>.Binding

    var body: some View {
        Section {
            DisclosureGroup("More Information", isExpanded: $isExpanded) {
                TextField("Reason or Main Symptoms", text: $draft.field(\.visitReason), axis: .vertical)
                    .lineLimit(2...5)
                    .focused(focusedField, equals: .reason)

                TextField("Examination or Lab Results", text: $draft.field(\.examinationResults), axis: .vertical)
                    .lineLimit(2...6)
                    .focused(focusedField, equals: .results)

                TextField("Doctor's Advice or Next Steps", text: $draft.field(\.doctorAdvice), axis: .vertical)
                    .lineLimit(2...5)
                    .focused(focusedField, equals: .advice)

                TextField("Prescriptions or Medications", text: $draft.field(\.medications), axis: .vertical)
                    .lineLimit(2...5)
                    .focused(focusedField, equals: .medications)

                TextField("Doctor's Name", text: $draft.field(\.doctorName))
                    .textContentType(.name)
                    .focused(focusedField, equals: .doctor)

                TextField("Visit, Inpatient, or Report Number", text: $draft.field(\.medicalRecordNumber))
                    .focused(focusedField, equals: .recordNumber)

                Toggle("Record Follow-Up Date", isOn: hasFollowUpDate)
                if let followUpDate = draft.followUpDate {
                    DatePicker(
                        "Follow-Up Date",
                        selection: Binding(
                            get: { followUpDate },
                            set: { draft.followUpDate = $0 }
                        ),
                        displayedComponents: .date
                    )
                }

                TextField("Personal Notes", text: $draft.notes, axis: .vertical)
                    .lineLimit(2...5)
                    .focused(focusedField, equals: .notes)
            }
        }
    }

    /// "Has a follow-up date" is derived from the optional date, so the
    /// toggle and the date can't disagree.
    private var hasFollowUpDate: Binding<Bool> {
        Binding(
            get: { draft.followUpDate != nil },
            set: { draft.followUpDate = $0 ? (draft.followUpDate ?? .now) : nil }
        )
    }
}

// MARK: - OCR original

struct RecordOCRSection: View {
    @Binding var draft: RecordDraft
    @Binding var isExpanded: Bool
    var focusedField: FocusState<RecordFormField?>.Binding

    var body: some View {
        Section {
            DisclosureGroup("Raw OCR Text", isExpanded: $isExpanded) {
                TextEditor(text: $draft.rawOCRText)
                    .frame(minHeight: 150)
                    .focused(focusedField, equals: .ocr)
            }
        } footer: {
            Text("OCR results may contain errors. Please verify against the original document.")
        }
    }
}
