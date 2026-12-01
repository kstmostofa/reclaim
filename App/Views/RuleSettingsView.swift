import AppKit
import ReclaimCore
import SwiftUI
import UniformTypeIdentifiers

/// Settings › Rules: the user's own path patterns, checked before the built-in rules.
struct RuleSettings: View {
    @Environment(AppSettings.self) private var settings
    @State private var selection: CustomRule.ID?
    /// The rule in the editor sheet; a new rule has an id that is not in the list yet.
    @State private var editing: CustomRule?
    @State private var importError: String?

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section {
                List(selection: $selection) {
                    ForEach($settings.customRules) { $rule in
                        row($rule)
                            .tag(rule.id)
                            .contextMenu {
                                Button("Edit…") { editing = rule }
                                Button("Duplicate") { duplicate(rule) }
                                Divider()
                                Button("Delete", role: .destructive) { remove(rule.id) }
                            }
                    }
                    .onMove { settings.customRules.move(fromOffsets: $0, toOffset: $1) }
                }
                .frame(minHeight: 160)
                .overlay {
                    if settings.customRules.isEmpty {
                        Text("No rules yet").foregroundStyle(.secondary)
                    }
                }
                .onDeleteCommand { if let selection { remove(selection) } }
                HStack {
                    Button("Add Rule…") { editing = CustomRule(name: "", pattern: "", level: .rebuild) }
                    Button("Edit…") { editing = selected }
                        .disabled(selected == nil)
                    Button("Remove") { if let selection { remove(selection) } }
                        .disabled(selected == nil)
                    Spacer()
                    Menu("More") {
                        Button("Import Rules…") { importRules() }
                        Button("Export Rules…") { exportRules() }
                            .disabled(settings.customRules.isEmpty)
                    }
                    .fixedSize()
                }
                if let importError {
                    Text(importError).font(.caption).foregroundStyle(.red)
                }
            } header: {
                Text("Your rules")
            } footer: {
                Text("Anything matching a rule is listed under Your Rules at the next scan, at the level you choose. Your rules are checked before the built-in ones, top to bottom; drag to reorder. Protected folders are never deleted, whatever a rule says.")
                    .settingsFootnote()
            }
            HiddenSection()
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
        .sheet(item: $editing) { rule in
            RuleEditor(rule: rule, isNew: !settings.customRules.contains { $0.id == rule.id }) { saved in
                if let index = settings.customRules.firstIndex(where: { $0.id == saved.id }) {
                    settings.customRules[index] = saved
                } else {
                    settings.customRules.append(saved)
                }
                selection = saved.id
            }
        }
    }

    private var selected: CustomRule? {
        settings.customRules.first { $0.id == selection }
    }

    private func row(_ rule: Binding<CustomRule>) -> some View {
        HStack(spacing: 10) {
            Toggle("Enabled", isOn: rule.isEnabled)
                .labelsHidden()
                .toggleStyle(.checkbox)
            VStack(alignment: .leading, spacing: 1) {
                Text(rule.wrappedValue.name)
                Text(rule.wrappedValue.pattern)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            if !rule.wrappedValue.isValid {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .help("This pattern cannot be read, so the rule matches nothing.")
            }
            SafetyBadge(level: rule.wrappedValue.level)
        }
        .opacity(rule.wrappedValue.isEnabled ? 1 : 0.55)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { editing = rule.wrappedValue }
    }

    private func remove(_ id: CustomRule.ID) {
        settings.customRules.removeAll { $0.id == id }
        if selection == id { selection = nil }
    }

    private func duplicate(_ rule: CustomRule) {
        let copy = CustomRule(name: rule.name + " copy", pattern: rule.pattern, level: rule.level, isEnabled: rule.isEnabled)
        let index = settings.customRules.firstIndex { $0.id == rule.id }.map { $0 + 1 } ?? settings.customRules.endIndex
        settings.customRules.insert(copy, at: index)
        selection = copy.id
    }

    // MARK: Import and export

    private func exportRules() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Reclaim Rules.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try encoder.encode(settings.customRules).write(to: url, options: .atomic)
            importError = nil
        } catch {
            importError = "Couldn't export the rules: \(error.localizedDescription)"
        }
    }

    /// Adds the file's rules; a rule with the same id as one already here replaces it.
    private func importRules() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let rules = try JSONDecoder().decode([CustomRule].self, from: Data(contentsOf: url))
            for rule in rules {
                if let index = settings.customRules.firstIndex(where: { $0.id == rule.id }) {
                    settings.customRules[index] = rule
                } else {
                    settings.customRules.append(rule)
                }
            }
            importError = nil
        } catch {
            importError = "That file doesn't contain Reclaim rules."
        }
    }
}

/// What the user chose never to see suggested: single items, and everything a built-in rule finds.
private struct HiddenSection: View {
    @Environment(AppSettings.self) private var settings
    @State private var selection: String?

    /// Rules first, then paths; a rule's tag is prefixed so it can't clash with a path.
    private var entries: [(tag: String, title: String, detail: String?, icon: String)] {
        settings.hiddenRules.sorted { $0.value < $1.value }.map { ("rule:" + $0.key, "Any \u{201C}\($0.value)\u{201D}", nil, "slider.horizontal.3") }
            + settings.hiddenPaths.map { ("path:" + $0, ($0 as NSString).lastPathComponent, abbreviated($0), "folder") }
    }

    var body: some View {
        Section {
            List(selection: $selection) {
                ForEach(entries, id: \.tag) { entry in
                    HStack(spacing: 8) {
                        Image(systemName: entry.icon).foregroundStyle(.secondary).frame(width: 18)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.title)
                            if let detail = entry.detail {
                                Text(detail)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }
                    }
                    .tag(entry.tag)
                }
            }
            .frame(minHeight: 90)
            .overlay {
                if entries.isEmpty {
                    Text("Nothing hidden").foregroundStyle(.secondary)
                }
            }
            .onDeleteCommand { if let selection { show(selection) } }
            HStack {
                Button("Suggest Again") { if let selection { show(selection) } }
                    .disabled(selection == nil)
                Spacer()
                Button("Suggest Everything Again") {
                    settings.hiddenPaths = []
                    settings.hiddenRules = [:]
                    selection = nil
                }
                .disabled(entries.isEmpty)
            }
        } header: {
            Text("Never suggested")
        } footer: {
            Text("Right-click a suggestion and choose Never Suggest This, or Never Suggest Any of its kind. Hidden items are still scanned and shown in the Disk Map, and are never ticked or cleaned automatically. Suggesting one again takes effect at the next scan.")
                .settingsFootnote()
        }
    }

    private func show(_ tag: String) {
        if tag.hasPrefix("rule:") {
            settings.hiddenRules[String(tag.dropFirst(5))] = nil
        } else {
            settings.hiddenPaths.removeAll { $0 == String(tag.dropFirst(5)) }
        }
        selection = nil
    }
}

/// Adds or edits one rule, with a field to try the pattern against a path.
private struct RuleEditor: View {
    let isNew: Bool
    let onSave: (CustomRule) -> Void
    private let id: UUID
    private let isEnabled: Bool
    @State private var name: String
    @State private var pattern: String
    @State private var level: SafetyLevel
    @State private var samplePath = ""
    @State private var pickingFolder = false
    @Environment(\.dismiss) private var dismiss

    init(rule: CustomRule, isNew: Bool, onSave: @escaping (CustomRule) -> Void) {
        self.isNew = isNew
        self.onSave = onSave
        id = rule.id
        isEnabled = rule.isEnabled
        _name = State(initialValue: rule.name)
        _pattern = State(initialValue: rule.pattern)
        _level = State(initialValue: rule.level)
    }

    /// Built afresh on every change, because a rule compiles its pattern when it is made.
    private var rule: CustomRule {
        CustomRule(id: id, name: name.trimmingCharacters(in: .whitespaces),
                   pattern: pattern.trimmingCharacters(in: .whitespaces), level: level, isEnabled: isEnabled)
    }

    private var canSave: Bool { !rule.name.isEmpty && rule.isValid }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Name", text: $name, prompt: Text("Old Laravel tenant storage"))
                    LabeledContent("Pattern") {
                        HStack {
                            TextField("Pattern", text: $pattern, prompt: Text("**/storage/tenant*"))
                                .labelsHidden()
                                .font(.body.monospaced())
                            Button("Choose…") { pickingFolder = true }
                        }
                    }
                    if !pattern.trimmingCharacters(in: .whitespaces).isEmpty && !rule.isValid {
                        Text("This pattern can't be read.").font(.caption).foregroundStyle(.red)
                    }
                    Picker("Level", selection: $level) {
                        ForEach(SafetyLevel.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text(levelNote).settingsFootnote()
                }
                Section {
                    TextField("Try a path", text: $samplePath, prompt: Text("~/Sites/shop/storage/tenant42"))
                        .font(.body.monospaced())
                    if !samplePath.isEmpty {
                        let matches = rule.matches(path: expanded(samplePath))
                        Label(matches ? "Matches" : "Doesn't match",
                              systemImage: matches ? "checkmark.circle.fill" : "xmark.circle")
                            .foregroundStyle(matches ? Color.green : Color.secondary)
                            .font(.callout)
                    }
                } header: {
                    Text("Test")
                } footer: {
                    Text("`*` matches within one folder name, `**` across folders and `?` one character. `~` is your home folder. A pattern that doesn't start with `/` or `~` matches at any depth.")
                        .settingsFootnote()
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Add Rule" : "Save") {
                    onSave(rule)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .fileImporter(isPresented: $pickingFolder, allowedContentTypes: [.folder, .item]) { result in
            guard case .success(let url) = result else { return }
            pattern = abbreviatedHome(url.path)
            if name.isEmpty { name = url.lastPathComponent }
        }
    }

    private var levelNote: String {
        switch level {
        case .safe:
            "Safe items are ticked after each scan, and deleted without asking if scheduled auto-clean is on. Use it only for things that rebuild themselves."
        case .rebuild:
            "Listed but never ticked for you. For things you can download or rebuild again."
        case .personal:
            "Listed but never ticked for you. For your own data that you want to review."
        }
    }

    private func expanded(_ path: String) -> String {
        (path.trimmingCharacters(in: .whitespaces) as NSString).expandingTildeInPath
    }

    private func abbreviatedHome(_ path: String) -> String {
        let home = NSHomeDirectory()
        return path == home ? "~" : path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }
}
