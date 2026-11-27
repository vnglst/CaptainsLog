import CaptainsLogCore
import SwiftUI

struct FieldNotesProcessingOutputControls: View {
    let appState: AppState
    @CLState private var confirming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Delete processing results to process recordings again with your current settings. Choose where to start; earlier results and original audio are kept. Then return to Logs and choose Process pending.")
                .font(FieldNotes.Typography.body(13))
                .foregroundStyle(FieldNotes.ColorToken.secondaryText)
            FieldNotesButton(title: "Delete processing outputs…", kind: .secondary, isDisabled: !appState.canDeleteProcessingOutputs) {
                confirming = true
            }
            if let error = appState.processing.errorMessage {
                Text(error).font(FieldNotes.Typography.body(13)).foregroundStyle(.red)
            }
        }
        .sheet(isPresented: $confirming) {
            DeleteProcessingOutputsDialog(recordingCount: appState.entries.count) { stage in
                appState.deleteProcessingOutputs(from: stage)
                    ? nil : (appState.processing.errorMessage ?? "Some outputs could not be deleted.")
            }
        }
    }
}

/// Asks where to start deleting; the least destructive choice is preselected.
private struct DeleteProcessingOutputsDialog: View {
    let recordingCount: Int
    /// Returns an error message on failure; the sheet then stays open and shows it.
    let onConfirm: (Pipeline.Stage) -> String?
    @Environment(\.dismiss) private var dismiss
    @CLState private var stage: Pipeline.Stage = Pipeline.reprocessStarts[0]
    @CLState private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: FieldNotes.Spacing.l) {
            Text("Delete processing outputs?")
                .font(FieldNotes.Typography.title(22))
                .foregroundStyle(FieldNotes.ColorToken.primaryText)
            Picker("Delete from", selection: $stage) {
                ForEach(Pipeline.reprocessStarts, id: \.self) { stage in
                    Text(reprocessTitle(stage)).tag(stage)
                }
            }
            .pickerStyle(.radioGroup)
            .font(FieldNotes.Typography.body(13))
            VStack(alignment: .leading, spacing: FieldNotes.Spacing.xs) {
                summary("Keeps", reprocessSummary(stage).kept)
                summary("Deletes", "\(reprocessSummary(stage).deleted) for all \(recordingCount) recordings")
            }
            Text("Logs then wait in Logs until you choose Process pending.")
                .font(FieldNotes.Typography.body(12))
                .foregroundStyle(FieldNotes.ColorToken.secondaryText)
            if let error {
                Text(error).font(FieldNotes.Typography.body(13)).foregroundStyle(FieldNotes.ColorToken.danger)
            }
            HStack {
                Spacer()
                FieldNotesButton(title: "Cancel", kind: .secondary) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                FieldNotesButton(title: "Delete outputs", kind: .destructive) {
                    error = onConfirm(stage)
                    if error == nil { dismiss() }
                }
            }
        }
        .padding(FieldNotes.Spacing.xxl)
        .frame(width: 460)
        .background(FieldNotes.ColorToken.surface)
        .preferredColorScheme(.dark)
    }

    private func summary(_ label: String, _ text: String) -> some View {
        Text("\(Text("\(label):").fontWeight(.medium)) \(text)")
            .font(FieldNotes.Typography.body(13))
            .foregroundStyle(FieldNotes.ColorToken.primaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}
