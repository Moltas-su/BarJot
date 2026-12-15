import SwiftUI
import AppKit
import ServiceManagement
import Carbon.HIToolbox
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Color Mode

enum ColorMode: String, CaseIterable, Identifiable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"
    case liquidGlass = "Liquid Glass"
    case sepia = "Sepia"
    case sunset = "Sunset"
    case forest = "Forest"
    
    nonisolated var id: String { self.rawValue }
    
    var backgroundColor: Color {
        switch self {
        case .system:
            return Color(NSColor.textBackgroundColor)
        case .light:
            return Color(red: 0.98, green: 0.98, blue: 0.98)
        case .dark:
            return Color(red: 0.11, green: 0.11, blue: 0.12)
        case .liquidGlass:
            return Color.clear
        case .sepia:
            return Color(red: 0.96, green: 0.93, blue: 0.88)
        case .sunset:
            return Color(red: 0.98, green: 0.90, blue: 0.85)
        case .forest:
            return Color(red: 0.10, green: 0.15, blue: 0.12)
        }
    }
    
    var textColor: Color {
        switch self {
        case .system:
            return Color(NSColor.labelColor)
        case .light:
            return Color(red: 0.1, green: 0.1, blue: 0.1)
        case .dark:
            return Color(red: 0.9, green: 0.9, blue: 0.9)
        case .liquidGlass:
            return Color.primary
        case .sepia:
            return Color(red: 0.26, green: 0.19, blue: 0.11)
        case .sunset:
            return Color(red: 0.35, green: 0.15, blue: 0.20)
        case .forest:
            return Color(red: 0.85, green: 0.90, blue: 0.87)
        }
    }
    
    var colorScheme: ColorScheme? {
        switch self {
        case .system, .liquidGlass:
            return nil
        case .light, .sepia, .sunset:
            return .light
        case .dark, .forest:
            return .dark
        }
    }
}

// MARK: - Font Size

enum FontSize: Int, CaseIterable, Identifiable {
    case small = 13
    case medium = 16
    case large = 20
    case extraLarge = 24
    
    nonisolated var id: Int { self.rawValue }
    
    var label: String {
        switch self {
        case .small: return "Small"
        case .medium: return "Medium"
        case .large: return "Large"
        case .extraLarge: return "Extra Large"
        }
    }
}

// MARK: - Popover Size

enum PopoverSize: String, CaseIterable, Identifiable {
    case compact = "Compact"
    case standard = "Standard"
    case large = "Large"
    case extraLarge = "Extra Large"
    
    nonisolated var id: String { self.rawValue }
    
    var dimensions: NSSize {
        switch self {
        case .compact: return NSSize(width: 280, height: 200)
        case .standard: return NSSize(width: 320, height: 240)
        case .large: return NSSize(width: 400, height: 320)
        case .extraLarge: return NSSize(width: 480, height: 400)
        }
    }
}

// MARK: - Purge Delay

enum PurgeDelay: Int, CaseIterable, Identifiable {
    case immediate = 0
    case fiveSeconds = 5
    case tenSeconds = 10
    case thirtySeconds = 30
    case never = -1
    
    nonisolated var id: Int { self.rawValue }
    
    var label: String {
        switch self {
        case .immediate: return "Immediately"
        case .fiveSeconds: return "After 5 seconds"
        case .tenSeconds: return "After 10 seconds"
        case .thirtySeconds: return "After 30 seconds"
        case .never: return "Never"
        }
    }
    
    var shortLabel: String {
        switch self {
        case .immediate: return "Purges immediately"
        case .fiveSeconds: return "Purges in 5s"
        case .tenSeconds: return "Purges in 10s"
        case .thirtySeconds: return "Purges in 30s"
        case .never: return "Never purges"
        }
    }
}

// MARK: - Settings Tab

enum SettingsTab: String, CaseIterable {
    case general = "General"
    case siriAI = "Siri AI"
    case appearance = "Appearance"
    case about = "About"
    
    var icon: String {
        switch self {
        case .general: return "gearshape"
        case .siriAI: return "recordingtape"
        case .appearance: return "paintpalette"
        case .about: return "info.circle"
        }
    }
}

// MARK: - AI Action Preset

enum AIActionPreset: String, CaseIterable, Identifiable {
    case fix = "Fix & Proofread"
    case professional = "Make Professional"
    case concise = "Make Concise"
    case custom = "Custom"
    
    nonisolated var id: String { self.rawValue }
    
    var label: String {
        switch self {
        case .fix: return "Fix & Proofread"
        case .professional: return "Make Professional"
        case .concise: return "Make Concise"
        case .custom: return "Custom Prompt…"
        }
    }
    
    var defaultInstruction: String {
        switch self {
        case .fix:
            return "Proofread and fix any spelling, grammar, and punctuation mistakes in the following text while keeping its original meaning and tone"
        case .professional:
            return "Rewrite the following text so it sounds clear, polished, and professional"
        case .concise:
            return "Rewrite the following text to be more concise and direct while keeping all key points"
        case .custom:
            return "Proofread and fix the following text"
        }
    }
}

// MARK: - App State

@Observable
class AppState {
    var text: String = ""
    
    /// Cached font name — resolved once at init since font availability
    /// never changes at runtime. Avoids repeated NSFont lookups on every render.
    @ObservationIgnored
    private let resolvedFontName: String?
    
    /// Cached purge sound — loaded once to avoid disk I/O on every clear().
    @ObservationIgnored
    private let purgeSound: NSSound?
    
    var colorMode: ColorMode = .liquidGlass {
        didSet {
            UserDefaults.standard.set(colorMode.rawValue, forKey: "colorMode")
        }
    }
    
    private var isUpdatingLaunchAtLogin = false
    var launchAtLogin: Bool = false {
        didSet {
            guard !isUpdatingLaunchAtLogin else { return }
            UserDefaults.standard.set(launchAtLogin, forKey: "launchAtLogin")
            updateLaunchAtLogin(launchAtLogin)
        }
    }
    
    var fontSize: FontSize = .medium {
        didSet {
            UserDefaults.standard.set(fontSize.rawValue, forKey: "fontSize")
        }
    }
    
    var popoverSize: PopoverSize = .standard {
        didSet {
            UserDefaults.standard.set(popoverSize.rawValue, forKey: "popoverSize")
            onPopoverSizeChanged?(popoverSize)
        }
    }
    
    var autoPasteClipboard: Bool = false {
        didSet {
            UserDefaults.standard.set(autoPasteClipboard, forKey: "autoPasteClipboard")
        }
    }
    
    var alwaysOnTop: Bool = false {
        didSet {
            UserDefaults.standard.set(alwaysOnTop, forKey: "alwaysOnTop")
            onAlwaysOnTopChanged?(alwaysOnTop)
        }
    }
    
    var playSoundEffects: Bool = true {
        didSet {
            UserDefaults.standard.set(playSoundEffects, forKey: "playSoundEffects")
        }
    }
    
    var enableClipboardHistory: Bool = true {
        didSet {
            UserDefaults.standard.set(enableClipboardHistory, forKey: "enableClipboardHistory")
            if enableClipboardHistory {
                ClipboardManager.shared.startWatching()
            } else {
                ClipboardManager.shared.stopWatching()
            }
        }
    }
    
    var showClipboardDrawer: Bool = false {
        didSet {
            onDrawerStateChanged?(showClipboardDrawer)
        }
    }
    
    /// Temporary session pin — keeps the popover open while copying things.
    /// Not persisted; resets automatically when the popover closes.
    var isHeld: Bool = false {
        didSet {
            onHoldStateChanged?(isHeld)
        }
    }
    
    var purgeDelay: PurgeDelay = .fiveSeconds {
        didSet {
            UserDefaults.standard.set(purgeDelay.rawValue, forKey: "purgeDelay")
        }
    }
    
    @ObservationIgnored private var purgeWorkItem: DispatchWorkItem?
    
    // Keyboard shortcut components
    var globalShortcutKeyCode: UInt32 = 0 {
        didSet {
            UserDefaults.standard.set(globalShortcutKeyCode, forKey: "globalShortcutKeyCode")
        }
    }
    var globalShortcutModifiers: UInt32 = 0 {
        didSet {
            UserDefaults.standard.set(globalShortcutModifiers, forKey: "globalShortcutModifiers")
        }
    }
    var globalShortcutEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(globalShortcutEnabled, forKey: "globalShortcutEnabled")
        }
    }
    
    var autoCheckForUpdates: Bool = true {
        didSet {
            UserDefaults.standard.set(autoCheckForUpdates, forKey: "autoCheckForUpdates")
            onAutoCheckForUpdatesChanged?(autoCheckForUpdates)
        }
    }
    
    var aiActionPreset: AIActionPreset = .fix {
        didSet {
            UserDefaults.standard.set(aiActionPreset.rawValue, forKey: "aiActionPreset")
        }
    }
    
    var customAIPrompt: String = "" {
        didSet {
            UserDefaults.standard.set(customAIPrompt, forKey: "customAIPrompt")
        }
    }
    
    /// Indicates whether the on-device Siri AI model is currently transforming text.
    var isProcessingAI: Bool = false
    
    /// Brief error message shown in the notepad if Siri AI fails.
    var aiErrorMessage: String? = nil
    @ObservationIgnored private var aiErrorWorkItem: DispatchWorkItem?
    
    /// Selected tab in the Settings window (session-only).
    var selectedSettingsTab: SettingsTab = .general
    
    /// Incrementing counter to request focus on the custom prompt editor in Settings.
    var focusCustomPromptTrigger: Int = 0
    
    /// True when Custom Prompt mode is selected without any non-whitespace instructions.
    var isCustomPromptBlank: Bool {
        customAIPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    /// True when Siri AI is set to Custom Prompt but has no prompt text yet.
    var hasInvalidCustomPrompt: Bool {
        aiActionPreset == .custom && isCustomPromptBlank
    }
    
    /// Weak reference to the underlying NSTextView, used to inspect selections,
    /// check Writing Tools status, and apply undoable edits.
    @ObservationIgnored
    weak var textView: NSTextView?
    
    /// Callback to open Settings directly to the Siri AI tab - set by AppDelegate.
    @ObservationIgnored
    var onOpenSiriAISettingsRequested: (() -> Void)?
    
    /// Callback for when the popover size changes - set by AppDelegate.
    @ObservationIgnored
    var onPopoverSizeChanged: ((PopoverSize) -> Void)?
    
    /// Callback for when always on top changes - set by AppDelegate.
    @ObservationIgnored
    var onAlwaysOnTopChanged: ((Bool) -> Void)?
    
    /// Callback for when clipboard drawer state changes.
    @ObservationIgnored
    var onDrawerStateChanged: ((Bool) -> Void)?
    
    /// Callback for when the hold/pin state changes - set by AppDelegate.
    @ObservationIgnored
    var onHoldStateChanged: ((Bool) -> Void)?
    
    /// Callback for when auto-check for updates changes - set by AppDelegate.
    @ObservationIgnored
    var onAutoCheckForUpdatesChanged: ((Bool) -> Void)?
    
    init() {
        // Resolve font availability once at startup.
        if NSFont(name: "Tiempos", size: 13) != nil {
            self.resolvedFontName = "Tiempos"
        } else if NSFont(name: "Tiempos Text", size: 13) != nil {
            self.resolvedFontName = "Tiempos Text"
        } else {
            self.resolvedFontName = nil
        }
        
        // Pre-load the purge sound once.
        if let customSoundURL = Bundle.main.url(forResource: "Trash_crumble", withExtension: "mp3"),
           let sound = NSSound(contentsOf: customSoundURL, byReference: true) {
            self.purgeSound = sound
        } else {
            let trashSoundPath = "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/finder/empty trash.aif"
            if let trashSound = NSSound(contentsOfFile: trashSoundPath, byReference: true) {
                self.purgeSound = trashSound
            } else {
                self.purgeSound = NSSound(named: "Tink")
            }
        }
        
        if UserDefaults.standard.object(forKey: "hasSeenTutorial") == nil {
            self.text = """
            Welcome to BarJot! 👋
            
            This is your lightning fast scratchpad. It lives in your menu bar so it's always ready when you need to jot something down.
            
            Here are a few pro-tips to get you started:
            
             📋 Clipboard History: Click the sidebar icon below to open your clipboard drawer. It silently saves everything you copy so you can pull it in later!
             📌 Sticky Note: Go to Settings (gear icon) and turn on "Always on Top" to keep this window open while you work in other apps.
             🎨 Themes: Check out Settings (gear icon) to switch between gorgeous themes like Sunset, Forest, and Sepia!
             💥 Auto-Purge: Heads up! When you click away to close this window, your text will automatically be deleted. You can also click the "Purges..." text in the bottom right to clear it manually.
            
            Go ahead and delete this text to get started. Happy scribbling!
            """
            UserDefaults.standard.set(true, forKey: "hasSeenTutorial")
        }
        
        // Load font size
        if let savedFontSize = FontSize(rawValue: UserDefaults.standard.integer(forKey: "fontSize")),
           savedFontSize != .medium || UserDefaults.standard.object(forKey: "fontSize") != nil {
            self.fontSize = savedFontSize
        }
        
        // Load other persisted settings
        if let savedColorMode = UserDefaults.standard.string(forKey: "colorMode"),
           let mode = ColorMode(rawValue: savedColorMode) {
            self.colorMode = mode
        }
        
        self.launchAtLogin = SMAppService.mainApp.status == .enabled
        
        if let savedPopoverSize = UserDefaults.standard.string(forKey: "popoverSize"),
           let pSize = PopoverSize(rawValue: savedPopoverSize) {
            self.popoverSize = pSize
        }
        
        if UserDefaults.standard.object(forKey: "autoPasteClipboard") != nil {
            self.autoPasteClipboard = UserDefaults.standard.bool(forKey: "autoPasteClipboard")
        }
        
        if UserDefaults.standard.object(forKey: "alwaysOnTop") != nil {
            self.alwaysOnTop = UserDefaults.standard.bool(forKey: "alwaysOnTop")
        }
        
        if UserDefaults.standard.object(forKey: "playSoundEffects") != nil {
            self.playSoundEffects = UserDefaults.standard.bool(forKey: "playSoundEffects")
        } else {
            self.playSoundEffects = true
        }
        
        self.globalShortcutKeyCode = UInt32(UserDefaults.standard.integer(forKey: "globalShortcutKeyCode"))
        self.globalShortcutModifiers = UInt32(UserDefaults.standard.integer(forKey: "globalShortcutModifiers"))
        if UserDefaults.standard.object(forKey: "globalShortcutEnabled") != nil {
            self.globalShortcutEnabled = UserDefaults.standard.bool(forKey: "globalShortcutEnabled")
        }
        
        if let savedPurgeDelay = PurgeDelay(rawValue: UserDefaults.standard.integer(forKey: "purgeDelay")),
           UserDefaults.standard.object(forKey: "purgeDelay") != nil {
            self.purgeDelay = savedPurgeDelay
        }
        
        if UserDefaults.standard.object(forKey: "enableClipboardHistory") != nil {
            self.enableClipboardHistory = UserDefaults.standard.bool(forKey: "enableClipboardHistory")
        }
        
        if self.enableClipboardHistory {
            ClipboardManager.shared.startWatching()
        }
        
        if UserDefaults.standard.object(forKey: "autoCheckForUpdates") != nil {
            self.autoCheckForUpdates = UserDefaults.standard.bool(forKey: "autoCheckForUpdates")
        }
        
        if let savedPreset = UserDefaults.standard.string(forKey: "aiActionPreset"),
           let preset = AIActionPreset(rawValue: savedPreset) {
            self.aiActionPreset = preset
        }
        
        if let savedCustomPrompt = UserDefaults.standard.string(forKey: "customAIPrompt") {
            self.customAIPrompt = savedCustomPrompt
        }
        
        // Never allow Custom mode to stay active with a blank custom prompt.
        if self.hasInvalidCustomPrompt {
            self.aiActionPreset = .fix
        }
    }
    
    /// Effective instruction sent to the on-device Siri AI model.
    var effectiveAIPrompt: String {
        if aiActionPreset == .custom {
            let trimmed = customAIPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? AIActionPreset.fix.defaultInstruction : trimmed
        }
        return aiActionPreset.defaultInstruction
    }
    
    /// Tooltip description for the toolbar Siri AI button.
    var aiButtonHelpText: String {
        if hasInvalidCustomPrompt {
            return "Siri AI: Custom prompt cannot be blank — click to enter instructions in Settings"
        }
        if aiActionPreset == .custom {
            let trimmed = customAIPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
            return "Siri AI: \(trimmed)"
        }
        return "Siri AI: \(aiActionPreset.rawValue)"
    }
    
    func showAIError(_ message: String) {
        aiErrorWorkItem?.cancel()
        aiErrorMessage = message
        let workItem = DispatchWorkItem { [weak self] in
            self?.aiErrorMessage = nil
        }
        aiErrorWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5, execute: workItem)
    }
    
    func dismissAIError() {
        aiErrorWorkItem?.cancel()
        aiErrorWorkItem = nil
        aiErrorMessage = nil
    }
    
    /// Transforms either the currently highlighted text or the entire note using
    /// Apple's on-device FoundationModels engine, preserving native Undo (⌘Z).
    @MainActor
    func performAIAction() async {
        guard !isProcessingAI else { return }
        dismissAIError()
        
        if hasInvalidCustomPrompt {
            onOpenSiriAISettingsRequested?()
            return
        }
        
        let originalText = textView?.string ?? text
        let nsText = originalText as NSString
        guard nsText.length > 0 else { return }
        
        let selectedRange = textView?.selectedRange() ?? NSRange(location: 0, length: 0)
        let hasSelection = selectedRange.length > 0 && selectedRange.location + selectedRange.length <= nsText.length
        let targetRange = hasSelection ? selectedRange : NSRange(location: 0, length: nsText.length)
        
        let targetText = nsText.substring(with: targetRange)
        guard !targetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        
        isProcessingAI = true
        defer { isProcessingAI = false }
        
        #if canImport(FoundationModels)
        if SystemLanguageModel.default.isAvailable {
            do {
                let session = LanguageModelSession(
                    instructions: """
                    You are a built-in writing assistant inside a macOS scratchpad app.
                    Follow this instruction on the user's text: \(effectiveAIPrompt)
                    Return ONLY the final transformed text, with no introduction, no explanation, no markdown code blocks, and no surrounding quotation marks.
                    """
                )
                let response = try await session.respond(to: targetText)
                let result = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !result.isEmpty else {
                    showAIError("Siri AI returned an empty response.")
                    return
                }
                
                if let tv = textView {
                    let currentString = tv.string
                    let currentNS = currentString as NSString
                    let replaceRange: NSRange?
                    if currentString == originalText,
                       targetRange.location + targetRange.length <= currentNS.length {
                        replaceRange = targetRange
                    } else if !hasSelection {
                        replaceRange = NSRange(location: 0, length: currentNS.length)
                    } else {
                        replaceRange = nil
                    }
                    
                    if let range = replaceRange,
                       tv.shouldChangeText(in: range, replacementString: result) {
                        tv.replaceCharacters(in: range, with: result)
                        tv.didChangeText()
                        if tv.string != text {
                            text = tv.string
                        }
                        if hasSelection {
                            tv.setSelectedRange(NSRange(location: range.location, length: (result as NSString).length))
                        }
                    } else if replaceRange == nil {
                        showAIError("Note changed while Siri AI was running.")
                    } else {
                        text = result
                    }
                } else {
                    text = result
                }
                return
            } catch {
                print("[SiriAI] FoundationModels error: \(error)")
                showAIError("Siri AI couldn't transform this text.")
                return
            }
        }
        #endif
        
        // Fallback: open macOS native Writing Tools panel if on-device model is unavailable.
        if let tv = textView {
            tv.window?.makeFirstResponder(tv)
            tv.showWritingTools(nil)
        } else {
            showAIError("Apple Intelligence is not available on this Mac.")
        }
    }
    
    func clear() {
        if !text.isEmpty {
            text = ""
            if playSoundEffects {
                purgeSound?.stop()
                purgeSound?.play()
            }
        }
    }
    
    func scheduleClear() {
        purgeWorkItem?.cancel()
        
        if purgeDelay == .immediate {
            clear()
        } else if purgeDelay.rawValue > 0 {
            let workItem = DispatchWorkItem { [weak self] in
                self?.clear()
            }
            purgeWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(purgeDelay.rawValue), execute: workItem)
        }
    }
    
    func cancelClear() {
        purgeWorkItem?.cancel()
        purgeWorkItem = nil
    }
    
    /// Returns a font for the current fontSize setting.
    func fontForCurrentSize() -> Font {
        let size = CGFloat(fontSize.rawValue)
        if let name = resolvedFontName {
            return .custom(name, size: size)
        } else {
            return .system(size: size, weight: .regular, design: .serif)
        }
    }
    
    /// Pastes clipboard text content if auto-paste is enabled.
    func pasteClipboardIfNeeded() {
        guard autoPasteClipboard, text.isEmpty else { return }
        if let clipboardString = NSPasteboard.general.string(forType: .string),
           !clipboardString.isEmpty {
            text = clipboardString
        }
    }
    
    private func updateLaunchAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if enabled {
                if service.status != .enabled {
                    try service.register()
                }
            } else {
                if service.status == .enabled {
                    try service.unregister()
                }
            }
        } catch {
            print("Failed to update launch at login: \(error)")
            isUpdatingLaunchAtLogin = true
            launchAtLogin = service.status == .enabled
            isUpdatingLaunchAtLogin = false
        }
    }
    
    /// Human-readable description of the current global shortcut.
    var globalShortcutDescription: String {
        guard globalShortcutEnabled, globalShortcutKeyCode != 0 else {
            return "Not Set"
        }
        
        var parts: [String] = []
        let mods = globalShortcutModifiers
        if mods & UInt32(cmdKey) != 0 { parts.append("⌘") }
        if mods & UInt32(shiftKey) != 0 { parts.append("⇧") }
        if mods & UInt32(optionKey) != 0 { parts.append("⌥") }
        if mods & UInt32(controlKey) != 0 { parts.append("⌃") }
        
        let keyString = keyCodeToString(globalShortcutKeyCode)
        parts.append(keyString)
        
        return parts.joined()
    }
}

// MARK: - Key Code Mapping

private let keyCodeMapping: [UInt32: String] = [
    0x00: "A", 0x01: "S", 0x02: "D", 0x03: "F", 0x04: "H",
    0x05: "G", 0x06: "Z", 0x07: "X", 0x08: "C", 0x09: "V",
    0x0B: "B", 0x0C: "Q", 0x0D: "W", 0x0E: "E", 0x0F: "R",
    0x10: "Y", 0x11: "T", 0x12: "1", 0x13: "2", 0x14: "3",
    0x15: "4", 0x16: "6", 0x17: "5", 0x18: "=", 0x19: "9",
    0x1A: "7", 0x1B: "-", 0x1C: "8", 0x1D: "0", 0x1E: "]",
    0x1F: "O", 0x20: "U", 0x21: "[", 0x22: "I", 0x23: "P",
    0x25: "L", 0x26: "J", 0x28: "K", 0x2C: "/", 0x2D: "N",
    0x2E: "M", 0x31: "Space", 0x24: "Return", 0x30: "Tab",
    0x33: "Delete", 0x35: "Esc",
    0x7A: "F1", 0x78: "F2", 0x63: "F3", 0x76: "F4",
    0x60: "F5", 0x61: "F6", 0x62: "F7", 0x64: "F8",
    0x65: "F9", 0x6D: "F10", 0x67: "F11", 0x6F: "F12",
]

func keyCodeToString(_ keyCode: UInt32) -> String {
    keyCodeMapping[keyCode] ?? "Key\(keyCode)"
}
