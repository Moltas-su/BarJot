import SwiftUI
import Carbon.HIToolbox

#if canImport(Sparkle)
import Sparkle
#endif

// MARK: - Helper Views

struct SettingLabel: View {
    let title: String
    let helpText: String?
    @State private var isShowingHelp = false
    @State private var isHovering = false
    
    init(_ title: String, help: String? = nil) {
        self.title = title
        self.helpText = help
    }
    
    var body: some View {
        HStack(spacing: 5) {
            Text(title)
            if let helpText {
                Image(systemName: isShowingHelp ? "questionmark.circle.fill" : "questionmark.circle")
                    .font(.system(size: 13))
                    .foregroundStyle(isShowingHelp ? Color.blue : (isHovering ? Color.primary : Color.secondary))
                    .padding(2)
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        isHovering = hovering
                    }
                    .onTapGesture {
                        isShowingHelp.toggle()
                    }
                    .popover(isPresented: $isShowingHelp, arrowEdge: .bottom) {
                        Text(helpText)
                            .font(.system(size: 12))
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(width: 220, alignment: .leading)
                            .padding(12)
                    }
            }
        }
    }
}

// MARK: - Settings Window

struct SettingsView: View {
    @Bindable var state: AppState
    @State private var showBlankPromptAlert = false
    @State private var pendingTab: SettingsTab?
    
    var body: some View {
        TabView(selection: $state.selectedSettingsTab) {
            GeneralSettingsTab(state: state)
                .tabItem {
                    Label(SettingsTab.general.rawValue, systemImage: SettingsTab.general.icon)
                }
                .tag(SettingsTab.general)
            
            SiriAISettingsTab(state: state)
                .tabItem {
                    Label(SettingsTab.siriAI.rawValue, systemImage: SettingsTab.siriAI.icon)
                }
                .tag(SettingsTab.siriAI)
            
            AppearanceSettingsTab(state: state)
                .tabItem {
                    Label(SettingsTab.appearance.rawValue, systemImage: SettingsTab.appearance.icon)
                }
                .tag(SettingsTab.appearance)
            
            AboutSettingsTab(state: state)
                .tabItem {
                    Label(SettingsTab.about.rawValue, systemImage: SettingsTab.about.icon)
                }
                .tag(SettingsTab.about)
        }
        .frame(width: 460, height: 350)
        .onChange(of: state.selectedSettingsTab) { oldTab, newTab in
            if oldTab == .siriAI, newTab != .siriAI, state.hasInvalidCustomPrompt {
                pendingTab = newTab
                state.selectedSettingsTab = .siriAI
                showBlankPromptAlert = true
            }
        }
        .alert("Custom Prompt Cannot Be Blank", isPresented: $showBlankPromptAlert) {
            Button("Type Prompt", role: .cancel) {
                pendingTab = nil
                state.focusCustomPromptTrigger += 1
            }
            Button("Switch to Fix & Proofread") {
                state.aiActionPreset = .fix
                if let tab = pendingTab {
                    state.selectedSettingsTab = tab
                }
                pendingTab = nil
            }
        } message: {
            Text("You selected Custom Prompt, which requires instructions. Type a prompt or switch back to Fix & Proofread.")
        }
    }
}

// MARK: - General Tab

struct GeneralSettingsTab: View {
    @Bindable var state: AppState
    
    var body: some View {
        Form {
            Section {
                Toggle(isOn: $state.launchAtLogin) {
                    SettingLabel("Launch at Login", help: "Automatically start BarJot when you turn on your Mac.")
                }
                
                Toggle(isOn: $state.alwaysOnTop) {
                    SettingLabel("Always on Top", help: "Keep the notepad floating above all other apps, so it stays open even when you click away.")
                }
                
                Toggle(isOn: $state.autoPasteClipboard) {
                    SettingLabel("Auto-paste Clipboard", help: "If your notepad is empty, automatically paste whatever you most recently copied when opening BarJot.")
                }
                
                Toggle(isOn: $state.playSoundEffects) {
                    SettingLabel("Sound Effects", help: "Play a satisfying crunch when purging text, and a pop when opening the window.")
                }
                
                Picker(selection: $state.purgeDelay) {
                    ForEach(PurgeDelay.allCases) { delay in
                        Text(delay.label)
                            .tag(delay)
                    }
                } label: {
                    SettingLabel("Clear Note on Close", help: "Choose how long to wait before permanently deleting your note after closing the window.")
                }
            } header: {
                Text("Behavior")
            }
            
            Section {
                HStack {
                    Text("Global Shortcut")
                    Spacer()
                    ShortcutRecorderView(state: state)
                        .frame(width: 160)
                }
            } header: {
                Text("Keyboard")
            } footer: {
                Text("Click the field and press your desired key combination to set a global shortcut.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            
            Section {
                Toggle(isOn: $state.enableClipboardHistory) {
                    SettingLabel("Enable Clipboard History", help: "Continuously saves copied text in the background so you can access it later from the drawer.")
                }
                
                if state.enableClipboardHistory {
                    Button("Clear History") {
                        ClipboardManager.shared.clearHistory()
                    }
                }
            } header: {
                Text("Clipboard")
            } footer: {
                Text("History is saved locally and only keeps the last 50 items to save memory.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Siri AI Tab

struct SiriAISettingsTab: View {
    @Bindable var state: AppState
    @FocusState private var isCustomPromptFocused: Bool
    
    private func focusCustomPromptEditor() {
        DispatchQueue.main.async {
            isCustomPromptFocused = true
        }
    }
    
    var body: some View {
        Form {
            Section {
                Picker(selection: $state.aiActionPreset) {
                    ForEach(AIActionPreset.allCases) { preset in
                        Text(preset.label)
                            .tag(preset)
                    }
                } label: {
                    SettingLabel(
                        "Toolbar Button (✇) Action",
                        help: "Choose what the ✇ button in the notepad toolbar does to your text."
                    )
                }
            } header: {
                Text("Siri AI Action")
            } footer: {
                Text("Highlight specific text before clicking ✇ to only transform that selection, or click with nothing selected to transform the entire note. Press ⌘Z at any time to undo.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            
            Section {
                if state.aiActionPreset == .custom {
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $state.customAIPrompt)
                            .font(.system(size: 13))
                            .scrollContentBackground(.hidden)
                            .focused($isCustomPromptFocused)
                            .padding(6)
                            .frame(minHeight: 100, maxHeight: 130)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color(NSColor.textBackgroundColor))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(
                                        state.hasInvalidCustomPrompt
                                            ? Color.red.opacity(0.8)
                                            : Color.primary.opacity(0.15),
                                        lineWidth: state.hasInvalidCustomPrompt ? 1.5 : 1
                                    )
                            )
                        
                        if state.customAIPrompt.isEmpty {
                            Text("Write your instructions for Siri AI here…\nFor example: \"Make this text funny\", \"Rewrite in Old English\", or \"Fix grammar and keep a casual tone.\"")
                                .font(.system(size: 13))
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 10)
                                .allowsHitTesting(false)
                        }
                    }
                } else {
                    Text(state.aiActionPreset.defaultInstruction)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 4)
                }
            } header: {
                Text(state.aiActionPreset == .custom ? "Custom Prompt" : "Preset Instruction")
            } footer: {
                if state.hasInvalidCustomPrompt {
                    HStack(spacing: 6) {
                        Label("Custom prompt cannot be blank — type instructions above.", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                        Spacer()
                        Button("Use Fix & Proofread") {
                            state.aiActionPreset = .fix
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            if state.hasInvalidCustomPrompt {
                focusCustomPromptEditor()
            }
        }
        .onChange(of: state.aiActionPreset) { _, newPreset in
            if newPreset == .custom {
                focusCustomPromptEditor()
            }
        }
        .onChange(of: state.focusCustomPromptTrigger) { _, _ in
            if state.aiActionPreset == .custom {
                focusCustomPromptEditor()
            }
        }
    }
}

// MARK: - Appearance Tab

struct AppearanceSettingsTab: View {
    @Bindable var state: AppState
    
    var body: some View {
        Form {
            Section {
                Picker(selection: $state.colorMode) {
                    ForEach(ColorMode.allCases) { mode in
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(mode.backgroundColor)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 3)
                                        .strokeBorder(Color.primary.opacity(0.2), lineWidth: 0.5)
                                )
                                .frame(width: 16, height: 16)
                            Text(mode.rawValue)
                        }
                        .tag(mode)
                    }
                } label: {
                    SettingLabel("Color Mode", help: "Choose a beautiful theme for BarJot.")
                }
                
                Picker(selection: $state.popoverSize) {
                    ForEach(PopoverSize.allCases) { size in
                        Text("\(size.rawValue) (\(Int(size.dimensions.width))×\(Int(size.dimensions.height)))")
                            .tag(size)
                    }
                } label: {
                    SettingLabel("Popover Size", help: "Change the physical dimensions of the notepad window.")
                }
            } header: {
                Text("Theme")
            }
            
            Section {
                Picker(selection: $state.fontSize) {
                    ForEach(FontSize.allCases) { size in
                        Text("\(size.label) (\(size.rawValue)pt)")
                            .tag(size)
                    }
                } label: {
                    SettingLabel("Font Size", help: "Adjust the size of the text in the editor.")
                }
            } header: {
                Text("Typography")
            } footer: {
                Text("Uses Tiempos if installed, otherwise falls back to the system serif font.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            
            Section {
                ThemePreviewView(state: state)
                    .frame(height: 80)
            } header: {
                Text("Preview")
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Theme Preview

struct ThemePreviewView: View {
    var state: AppState
    
    var body: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(state.colorMode.backgroundColor)
            .overlay(
                VStack(alignment: .leading, spacing: 6) {
                    Text("The quick brown fox jumps over the lazy dog.")
                        .font(state.fontForCurrentSize())
                        .foregroundColor(state.colorMode.textColor)
                    HStack {
                        Text("47")
                            .font(.system(size: 9, weight: .light))
                        Spacer()
                        Text(state.purgeDelay.shortLabel)
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundColor(state.colorMode.textColor.opacity(0.4))
                }
                .padding(12)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
            )
    }
}



// MARK: - About Tab

struct AboutSettingsTab: View {
    @Bindable var state: AppState
    private let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    private let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    
    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            
            Text("✍︎")
                .font(.system(size: 64, weight: .light))
                .padding(.bottom, 8)
            
            VStack(spacing: 4) {
                Text("BarJot")
                    .font(.title2.bold())
                Text("Version \(appVersion)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            
            #if canImport(Sparkle)
            VStack(spacing: 6) {
                Button("Check for Updates…") {
                    AppDelegate.shared.updaterController?.checkForUpdates(nil)
                }
                .buttonStyle(.link)
                
                Toggle(isOn: $state.autoCheckForUpdates) {
                    Text("Automatically check for updates")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .toggleStyle(.checkbox)
                .controlSize(.small)
            }
            .padding(.top, -8)
            #endif
            
            Text("A lightweight menu bar notepad for quick notes that purge automatically.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
            
            Spacer()
            
            Text("Made by Moltas-Su")
                .font(.caption)
                .foregroundStyle(.quaternary)
                .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Shortcut Recorder

struct ShortcutRecorderView: View {
    @Bindable var state: AppState
    @State private var isRecording = false
    
    var body: some View {
        HStack(spacing: 6) {
            if isRecording {
                Text("Press keys…")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 12))
            } else if state.globalShortcutEnabled {
                Text(state.globalShortcutDescription)
                    .font(.system(size: 12, design: .rounded).bold())
            } else {
                Text("Click to record")
                    .foregroundStyle(.tertiary)
                    .font(.system(size: 12))
            }
            
            Spacer()
            
            if state.globalShortcutEnabled && !isRecording {
                Button {
                    state.globalShortcutEnabled = false
                    state.globalShortcutKeyCode = 0
                    state.globalShortcutModifiers = 0
                    GlobalShortcutManager.shared.unregisterShortcut()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isRecording ? Color.accentColor.opacity(0.1) : Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(isRecording ? Color.accentColor : Color.primary.opacity(0.15), lineWidth: 1)
        )
        .onTapGesture {
            isRecording = true
        }
        .background {
            if isRecording {
                ShortcutKeyListener { keyCode, modifierFlags in
                    // Escape cancels recording
                    if keyCode == 0x35 {
                        isRecording = false
                        return
                    }
                    
                    // Require at least one modifier
                    let carbonMods = nsEventToCarbonModifiers(modifierFlags)
                    guard carbonMods != 0 else { return }
                    
                    state.globalShortcutKeyCode = UInt32(keyCode)
                    state.globalShortcutModifiers = carbonMods
                    state.globalShortcutEnabled = true
                    isRecording = false
                    
                    GlobalShortcutManager.shared.registerShortcut(
                        keyCode: UInt32(keyCode),
                        modifiers: carbonMods
                    )
                }
            }
        }
    }
}

// MARK: - Key Listener (NSEvent based)

struct ShortcutKeyListener: NSViewRepresentable {
    let onKey: @MainActor (_ keyCode: UInt16, _ modifierFlags: NSEvent.ModifierFlags) -> Void
    
    func makeNSView(context: Context) -> KeyListenerView {
        let view = KeyListenerView()
        view.onKey = onKey
        // Schedule first responder assignment for after the view is in the window
        Task { @MainActor in
            view.window?.makeFirstResponder(view)
        }
        return view
    }
    
    func updateNSView(_ nsView: KeyListenerView, context: Context) {
        nsView.onKey = onKey
    }
}

class KeyListenerView: NSView {
    var onKey: ((_ keyCode: UInt16, _ modifierFlags: NSEvent.ModifierFlags) -> Void)?
    
    override nonisolated var acceptsFirstResponder: Bool { true }
    
    override func keyDown(with event: NSEvent) {
        onKey?(event.keyCode, event.modifierFlags)
    }
}

// MARK: - Modifier Conversion

func nsEventToCarbonModifiers(_ flags: NSEvent.ModifierFlags) -> UInt32 {
    var carbonMods: UInt32 = 0
    if flags.contains(.command) { carbonMods |= UInt32(cmdKey) }
    if flags.contains(.shift) { carbonMods |= UInt32(shiftKey) }
    if flags.contains(.option) { carbonMods |= UInt32(optionKey) }
    if flags.contains(.control) { carbonMods |= UInt32(controlKey) }
    return carbonMods
}
