import Luminare
import SwiftUI

struct ScriptNotch: View {
    let workspace: ScriptWorkspace
    let onFrameChange: (CGRect) -> Void
    @State private var hovering = false

    var body: some View {
        Button {
            workspace.beginNaming(.rename)
        } label: {
            HStack(spacing: 6) {
                Text(workspace.name + ScriptName.suffix)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(hovering || workspace.naming != nil ? .primary : .secondary)
                    .rotationEffect(.degrees(workspace.naming == nil ? 0 : 180))
            }
            .padding(.horizontal, 24)
            .frame(maxHeight: .infinity)
            .contentShape(NotchShape())
        }
        .buttonStyle(ScriptTitleButtonStyle())
        .onHover { hovering = $0 }
        .disabled(workspace.isBusy)
        .help("Rename or save script")
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .named("scriptHeader"))
        } action: {
            onFrameChange($0)
        }
        .popover(
            isPresented: Binding(
                get: { workspace.naming != nil },
                set: { if !$0 { workspace.cancelNaming() } }
            ), arrowEdge: .bottom
        ) {
            ScriptNamePopover(workspace: workspace, preferences: workspace.preferences)
        }
        .padding(.horizontal, 96)
    }
}

// Brief saves and sends disable renaming. Keep the title at full opacity during both.
private struct ScriptTitleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct NotchShape: Shape {
    var frame: CGRect?

    func path(in bounds: CGRect) -> Path {
        let rect = frame ?? bounds
        guard !rect.isEmpty else { return Path() }
        let shoulder: CGFloat = 9
        let radius: CGFloat = 14
        let left = rect.minX + shoulder
        let right = rect.maxX - shoulder
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: left, y: rect.minY + shoulder), control: CGPoint(x: left, y: rect.minY))
        path.addLine(to: CGPoint(x: left, y: rect.maxY - radius))
        path.addQuadCurve(to: CGPoint(x: left + radius, y: rect.maxY), control: CGPoint(x: left, y: rect.maxY))
        path.addLine(to: CGPoint(x: right - radius, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: right, y: rect.maxY - radius), control: CGPoint(x: right, y: rect.maxY))
        path.addLine(to: CGPoint(x: right, y: rect.minY + shoulder))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: right, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

private struct ScriptNamePopover: View {
    @Bindable var workspace: ScriptWorkspace
    @Bindable var preferences: EditorPreferences
    @FocusState private var focused: Bool

    private var actionWidth: CGFloat { workspace.naming == .copy ? 106 : 82 }

    private var emptyName: Bool {
        workspace.proposedName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var renameOnly: Bool {
        workspace.naming == .rename && !workspace.canSave
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Script name").font(.headline)
            HStack(spacing: 6) {
                TextField("Name", text: $workspace.proposedName)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .onSubmit { Task { await workspace.commitName(save: !renameOnly) } }
                    .onChange(of: workspace.proposedName) { workspace.nameError = nil }
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .luminareSurface(style: .flat)
                Text(ScriptName.suffix).foregroundStyle(.secondary)
            }
            if let error = workspace.nameError {
                Text(error).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                Spacer()
                Button {
                    workspace.cancelNaming()
                } label: {
                    Text("Cancel").frame(maxWidth: .infinity)
                }
                .keyboardShortcut(.cancelAction)
                .frame(width: actionWidth)
                if workspace.naming == .rename && workspace.canSave {
                    Button {
                        Task { await workspace.commitName(save: false) }
                    } label: {
                        Text("Rename").frame(maxWidth: .infinity)
                    }
                    .frame(width: actionWidth)
                    .disabled(emptyName || workspace.proposedName == workspace.name)
                }
                Button {
                    Task { await workspace.commitName(save: !renameOnly) }
                } label: {
                    Text(renameOnly ? "Rename" : workspace.naming == .copy ? "Save a Copy" : "Save")
                        .frame(maxWidth: .infinity)
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .frame(width: actionWidth)
                .disabled(emptyName)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .frame(height: 28)
            if !renameOnly {
                Toggle("Close editor after saving", isOn: $preferences.options.closeAfterSaving)
                    .toggleStyle(.checkbox)
                    .help("This also changes the setting in Settings → Editor.")
            }
        }
        .disabled(workspace.isBusy)
        .interactiveDismissDisabled(workspace.isBusy)
        .luminareCornerRadius(10)
        .luminareMinHeight(28)
        .frame(width: 280)
        .padding(16)
        .onAppear { focused = true }
    }
}
