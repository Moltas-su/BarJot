import SwiftUI
import AppKit

#if canImport(Sparkle)
import Sparkle

/// Suppresses Sparkle's first-run permission modal and implements gentle
/// scheduled update reminders so background update checks badge the menu bar item
/// without popping unexpected alerts behind other apps.
class SparkleDelegate: NSObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    var onPendingUpdateChanged: ((_ version: String?) -> Void)?
    
    func updaterShouldPromptForPermissionToCheck(forUpdates updater: SPUUpdater) -> Bool {
        return false
    }
    
    var supportsGentleScheduledUpdateReminders: Bool {
        return true
    }
    
    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem,
        andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        // Show the Sparkle update alert immediately only when the app is already
        // in focus; otherwise surface a gentle menu bar indicator first.
        return immediateFocus
    }
    
    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool,
        forUpdate update: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        if !state.userInitiated {
            onPendingUpdateChanged?(update.displayVersionString)
        }
    }
    
    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        onPendingUpdateChanged?(nil)
    }
    
    func standardUserDriverWillFinishUpdateSession() {
        onPendingUpdateChanged?(nil)
    }
}
#endif

@main
struct MenuBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    static private(set) var shared: AppDelegate!
    
    var statusItem: NSStatusItem?
    let popover = NSPopover()
    let appState = AppState()
    private var isShowingContextMenu = false
    private var settingsWindow: NSWindow?
    
    // Monitors and state for reliable click-away / focus-loss dismissal
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var popoverWindowResignKeyObserver: NSObjectProtocol?
    private var focusLossWorkItem: DispatchWorkItem?
    private var pendingOutsideClick = false
    private var shouldRestorePreviousAppOnClose = false
    
    #if canImport(Sparkle)
    var updaterController: SPUStandardUpdaterController?
    private let sparkleDelegate = SparkleDelegate()
    private var pendingUpdateVersion: String?
    #endif
    
    override init() {
        super.init()
        AppDelegate.shared = self
    }
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        #if canImport(Sparkle)
        sparkleDelegate.onPendingUpdateChanged = { [weak self] version in
            self?.updatePendingUpdateBadge(version: version)
        }
        updaterController = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: sparkleDelegate,
            userDriverDelegate: sparkleDelegate
        )
        #endif
        
        // 1. Configure the popover
        popover.behavior = appState.alwaysOnTop ? .applicationDefined : .transient
        popover.delegate = self
        popover.contentViewController = NSHostingController(
            rootView: ContentView(state: appState)
        )
        let baseSize = appState.popoverSize.dimensions
        let initialWidth = appState.showClipboardDrawer ? baseSize.width + 250 : baseSize.width
        popover.contentSize = NSSize(width: initialWidth, height: baseSize.height)
        
        // 2. Listen for state changes
        appState.onPopoverSizeChanged = { [weak self] newSize in
            guard let self else { return }
            let baseSize = newSize.dimensions
            let newWidth = self.appState.showClipboardDrawer ? baseSize.width + 250 : baseSize.width
            self.popover.contentSize = NSSize(width: newWidth, height: baseSize.height)
        }
        
        appState.onAlwaysOnTopChanged = { [weak self] isAlwaysOnTop in
            guard let self else { return }
            self.updatePopoverPinBehavior()
        }
        
        appState.onDrawerStateChanged = { [weak self] isOpen in
            guard let self else { return }
            let baseSize = self.appState.popoverSize.dimensions
            let newWidth = isOpen ? baseSize.width + 250 : baseSize.width
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.25
                context.allowsImplicitAnimation = true
                self.popover.contentSize = NSSize(width: newWidth, height: baseSize.height)
            }
        }
        
        appState.onHoldStateChanged = { [weak self] _ in
            guard let self else { return }
            self.updatePopoverPinBehavior()
        }
        
        #if canImport(Sparkle)
        // Apply the saved auto-check preference, and keep it in sync with Settings.
        // We do this after the updater has started so it doesn't conflict with
        // Sparkle's internal startup state.
        DispatchQueue.main.async {
            self.updaterController?.updater.automaticallyChecksForUpdates = self.appState.autoCheckForUpdates
        }
        appState.onAutoCheckForUpdatesChanged = { [weak self] enabled in
            self?.updaterController?.updater.automaticallyChecksForUpdates = enabled
        }
        #endif
        
        appState.onOpenSiriAISettingsRequested = { [weak self] in
            self?.showSettingsWindow(tab: .siriAI)
        }
        
        // 3. Setup the Menu Bar Icon
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem?.button {
            button.title = "✍︎"
            button.image = nil
            button.action = #selector(handleStatusItemAction)
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        
        // 4. Setup global shortcut
        setupGlobalShortcut()
        
        // 5. Fallback: close popover when app loses focus, unless Siri AI / Writing Tools is active.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidResignActive),
            name: NSApplication.didResignActiveNotification,
            object: nil
        )
        
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(workspaceDidActivateApp(_:)),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
    }
    
    // MARK: - Popover Focus & Dismissal
    
    private var isPinned: Bool {
        appState.alwaysOnTop || appState.isHeld
    }
    
    private var shouldSuppressAutoDismiss: Bool {
        isPinned || isShowingContextMenu || appState.isProcessingAI || isSystemSiriOrWritingToolsActive()
    }
    
    private func updatePopoverPinBehavior() {
        let shouldPin = isPinned
        popover.behavior = shouldPin ? .applicationDefined : .transient
        ensurePopoverWindowOnTop()
    }
    
    /// Keeps the menu bar popover at `.statusBar` level so obstructing app
    /// windows or floating panels never cover it.
    private func ensurePopoverWindowOnTop(_ popoverWindow: NSWindow? = nil) {
        let window = popoverWindow ?? popover.contentViewController?.view.window
        window?.level = .statusBar
    }
    
    private func hasSelectedText() -> Bool {
        guard let selectedRange = appState.textView?.selectedRange() else { return false }
        return selectedRange.length > 0
    }
    
    /// Returns true if macOS Writing Tools or Siri AI (com.apple.campo / com.apple.Siri) is currently active.
    private func isSystemSiriOrWritingToolsActive() -> Bool {
        let siriBundleIDs: Set<String> = [
            "com.apple.campo",
            "com.apple.CampoRemoteService",
            "com.apple.Siri",
            "com.apple.SiriNCService",
            "com.apple.TextInputUI.xpc.CursorUIViewService"
        ]
        
        let frontBundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let isSiriProcessActive = NSWorkspace.shared.runningApplications.contains { app in
            guard app.isActive, let bundleID = app.bundleIdentifier else { return false }
            return siriBundleIDs.contains(bundleID) || bundleID.localizedCaseInsensitiveContains("writingtools")
        } || (frontBundle.map { siriBundleIDs.contains($0) || $0.localizedCaseInsensitiveContains("writingtools") } ?? false)
        
        if isSiriProcessActive {
            return true
        }
        
        // Only honor in-process Writing Tools when BarJot is still the active app;
        // if the user already switched to another app, allow dismissal.
        if NSApp.isActive, appState.textView?.isWritingToolsActive == true {
            return true
        }
        
        return false
    }
    
    private func isClickInsideStatusItemButton(_ event: NSEvent) -> Bool {
        guard let button = statusItem?.button,
              let buttonWindow = button.window,
              event.window === buttonWindow else {
            return false
        }
        let pointInButton = button.convert(event.locationInWindow, from: nil)
        return button.bounds.contains(pointInButton)
    }
    
    private func installDismissMonitors(for popoverWindow: NSWindow?) {
        teardownDismissMonitors()
        
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleGlobalMouseDown()
            }
        }
        
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleLocalMouseDown(event)
            }
            return event
        }
        
        if let popoverWindow {
            popoverWindowResignKeyObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didResignKeyNotification,
                object: popoverWindow,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.scheduleFocusLossCheck(fromOutsideClick: false)
                }
            }
        }
    }
    
    private func teardownDismissMonitors() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }
        if let popoverWindowResignKeyObserver {
            NotificationCenter.default.removeObserver(popoverWindowResignKeyObserver)
            self.popoverWindowResignKeyObserver = nil
        }
        cancelScheduledFocusLossCheck()
    }
    
    private func cancelScheduledFocusLossCheck() {
        focusLossWorkItem?.cancel()
        focusLossWorkItem = nil
        pendingOutsideClick = false
    }
    
    private func handleGlobalMouseDown() {
        guard popover.isShown, !shouldSuppressAutoDismiss else { return }
        if hasSelectedText() {
            // Allow macOS a brief window to activate the floating Siri AI / Writing Tools
            // selection pill before closing.
            scheduleFocusLossCheck(fromOutsideClick: true)
        } else {
            closePopover()
        }
    }
    
    private func handleLocalMouseDown(_ event: NSEvent) {
        guard popover.isShown else { return }
        let popoverWindow = popover.contentViewController?.view.window
        
        // Clicking inside the popover or its child/attached windows keeps it open
        // and cancels any pending outside-click dismissal.
        if let eventWindow = event.window, let popoverWindow {
            let isPopoverOrChild = eventWindow === popoverWindow
                || eventWindow === popoverWindow.attachedSheet
                || (popoverWindow.childWindows?.contains(where: { $0 === eventWindow }) == true)
            if isPopoverOrChild {
                cancelScheduledFocusLossCheck()
                return
            }
        }
        
        // Clicking BarJot's Settings window should dismiss an unpinned popover, while
        // ignoring status-item clicks (handled by handleStatusItemAction) and transient
        // system/menu windows (e.g., NSTextView context menus or emoji/input panels).
        if let eventWindow = event.window, eventWindow === settingsWindow, !shouldSuppressAutoDismiss {
            closePopover()
        }
    }
    
    @objc private func appDidResignActive() {
        scheduleFocusLossCheck(fromOutsideClick: false)
    }
    
    @objc private func workspaceDidActivateApp(_ notification: Notification) {
        guard popover.isShown else { return }
        scheduleFocusLossCheck(fromOutsideClick: false)
    }
    
    private func scheduleFocusLossCheck(fromOutsideClick: Bool) {
        guard popover.isShown else { return }
        if fromOutsideClick {
            pendingOutsideClick = true
        }
        
        focusLossWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self, self.popover.isShown else { return }
            self.focusLossWorkItem = nil
            
            let wasOutsideClick = self.pendingOutsideClick
            self.pendingOutsideClick = false
            
            guard !self.shouldSuppressAutoDismiss else { return }
            
            let popoverWindow = self.popover.contentViewController?.view.window
            let lostAppOrWindowFocus = !NSApp.isActive || (popoverWindow?.isKeyWindow == false)
            if wasOutsideClick || lostAppOrWindowFocus {
                self.closePopover()
            }
        }
        focusLossWorkItem = workItem
        // Short delay allows macOS WindowServer to settle the newly active process
        // (e.g., Siri AI / com.apple.campo or Writing Tools) before deciding to close.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: workItem)
    }
    
    private func closePopover(restorePreviousApp: Bool = false) {
        guard popover.isShown else { return }
        shouldRestorePreviousAppOnClose = restorePreviousApp
        teardownDismissMonitors()
        popover.close()
    }
    
    // MARK: - Global Shortcut
    
    private func setupGlobalShortcut() {
        GlobalShortcutManager.shared.onHotKey = { [weak self] in
            self?.togglePopover()
        }
        
        // Re-register saved shortcut
        if appState.globalShortcutEnabled, appState.globalShortcutKeyCode != 0 {
            GlobalShortcutManager.shared.registerShortcut(
                keyCode: appState.globalShortcutKeyCode,
                modifiers: appState.globalShortcutModifiers
            )
        }
    }
    
    // MARK: - Status Item Actions
    
    @objc func handleStatusItemAction() {
        guard let button = statusItem?.button else { return }
        
        let event = NSApp.currentEvent
        let isRightClick = event?.type == .rightMouseUp ||
                           (event?.type == .leftMouseUp && event?.modifierFlags.contains(.control) == true)
        
        if isRightClick {
            showContextMenu(from: button)
        } else {
            togglePopover()
        }
    }
    
    @objc func togglePopover() {
        guard let button = statusItem?.button else { return }
        
        if popover.isShown {
            closePopover(restorePreviousApp: true)
        } else {
            appState.cancelClear()
            cancelScheduledFocusLossCheck()
            shouldRestorePreviousAppOnClose = false
            
            let shouldPin = isPinned
            popover.behavior = shouldPin ? .applicationDefined : .transient
            
            NSApp.unhide(nil)
            NSApp.activate()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            
            let popoverWindow = popover.contentViewController?.view.window
            ensurePopoverWindowOnTop(popoverWindow)
            popoverWindow?.orderFrontRegardless()
            if popoverWindow?.canBecomeKey == true {
                popoverWindow?.makeKey()
            }
            if let textView = appState.textView {
                popoverWindow?.makeFirstResponder(textView)
            }
            
            installDismissMonitors(for: popoverWindow)
            
            // Play open sound
            if appState.playSoundEffects {
                NSSound(named: "Pop")?.play()
            }
        }
    }
    
    // MARK: - Context Menu
    
    func showContextMenu(from button: NSButton) {
        if popover.isShown {
            isShowingContextMenu = true
            closePopover()
        }
        
        let menu = NSMenu()
        
        let headerItem = NSMenuItem(title: "BarJot", action: nil, keyEquivalent: "")
        headerItem.isEnabled = false
        menu.addItem(headerItem)
        menu.addItem(NSMenuItem.separator())
        
        #if canImport(Sparkle)
        if let pendingVersion = pendingUpdateVersion {
            let updateItem = NSMenuItem(
                title: "Update Available (v\(pendingVersion))\u{2026}",
                action: #selector(checkForPendingUpdate),
                keyEquivalent: ""
            )
            updateItem.target = self
            menu.addItem(updateItem)
            menu.addItem(NSMenuItem.separator())
        }
        #endif
        
        // Quick color mode submenu
        let colorMenu = NSMenu()
        for mode in ColorMode.allCases {
            let item = NSMenuItem(title: mode.rawValue, action: #selector(selectColorMode(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode
            item.state = appState.colorMode == mode ? .on : .off
            colorMenu.addItem(item)
        }
        
        let colorSubmenuItem = NSMenuItem(title: "Color Mode", action: nil, keyEquivalent: "")
        colorSubmenuItem.submenu = colorMenu
        menu.addItem(colorSubmenuItem)
        
        menu.addItem(NSMenuItem.separator())
        
        let settingsItem = NSMenuItem(
            title: "Settings\u{2026}",
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)
        
        menu.addItem(NSMenuItem.separator())
        
        let quitItem = NSMenuItem(
            title: "Quit BarJot",
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)
        
        let positioningPoint = NSPoint(x: 0, y: button.bounds.height + 4)
        menu.popUp(positioning: nil, at: positioningPoint, in: button)
        isShowingContextMenu = false
    }
    
    // MARK: - Actions
    
    #if canImport(Sparkle)
    private func updatePendingUpdateBadge(version: String?) {
        pendingUpdateVersion = version
        if let button = statusItem?.button {
            button.title = version == nil ? "✍︎" : "✍︎•"
            button.toolTip = version.map { "BarJot — Update v\($0) available" }
        }
    }
    
    @objc func checkForPendingUpdate() {
        updaterController?.checkForUpdates(nil)
    }
    #endif
    
    @objc func selectColorMode(_ sender: NSMenuItem) {
        if let mode = sender.representedObject as? ColorMode {
            appState.colorMode = mode
        }
    }
    
    @objc func openSettings() {
        showSettingsWindow(tab: nil)
    }
    
    func showSettingsWindow(tab: SettingsTab?) {
        if let tab {
            appState.selectedSettingsTab = tab
            if tab == .siriAI, appState.aiActionPreset == .custom {
                appState.focusCustomPromptTrigger += 1
            }
        }
        
        if popover.isShown && !isPinned {
            closePopover()
        }
        
        let targetLevel: NSWindow.Level = (popover.isShown && isPinned) ? .statusBar : .normal
        
        if let existingWindow = settingsWindow {
            existingWindow.level = targetLevel
            existingWindow.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }
        
        let settingsView = SettingsView(state: appState)
        let hostingController = NSHostingController(rootView: settingsView)
        
        let window = NSWindow(contentViewController: hostingController)
        window.title = "BarJot Settings"
        window.styleMask = [.titled, .closable]
        window.level = targetLevel
        window.delegate = self
        window.center()
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        
        NSApp.activate()
        
        settingsWindow = window
    }
    
    @objc func quitApp() {
        if appState.hasInvalidCustomPrompt {
            appState.aiActionPreset = .fix
        }
        GlobalShortcutManager.shared.unregisterShortcut()
        NSApp.terminate(nil)
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        if appState.hasInvalidCustomPrompt {
            appState.aiActionPreset = .fix
        }
    }
    
    // MARK: - Window Delegate (Settings)
    
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard sender === settingsWindow, appState.hasInvalidCustomPrompt else {
            return true
        }
        
        appState.selectedSettingsTab = .siriAI
        
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Custom Prompt Cannot Be Blank"
        alert.informativeText = "You selected Custom Prompt, which requires instructions. Type a prompt or switch back to Fix & Proofread."
        alert.addButton(withTitle: "Type Prompt")
        alert.addButton(withTitle: "Switch to Fix & Proofread")
        
        alert.beginSheetModal(for: sender) { [weak self] response in
            guard let self else { return }
            if response == .alertFirstButtonReturn {
                self.appState.focusCustomPromptTrigger += 1
            } else {
                self.appState.aiActionPreset = .fix
                sender.close()
            }
        }
        
        return false
    }
    
    // MARK: - Popover Delegate
    
    func popoverWillShow(_ notification: Notification) {
        ensurePopoverWindowOnTop()
    }
    
    func popoverDidShow(_ notification: Notification) {
        ensurePopoverWindowOnTop()
    }
    
    func popoverShouldClose(_ popover: NSPopover) -> Bool {
        if shouldSuppressAutoDismiss {
            return false
        }
        // Let handleStatusItemAction() toggle the popover on status button clicks
        // instead of closing on mouseDown and reopening on mouseUp.
        if let event = NSApp.currentEvent, isClickInsideStatusItemButton(event) {
            return false
        }
        // If text is highlighted, veto immediate .transient mouse-down dismissal so clicking
        // the floating Siri AI / Writing Tools selection pill doesn't close the popover.
        // Schedule a focus-loss check so clicking anywhere else still closes it reliably.
        if hasSelectedText() {
            scheduleFocusLossCheck(fromOutsideClick: true)
            return false
        }
        return true
    }
    
    func popoverWillClose(_ notification: Notification) {
        teardownDismissMonitors()
    }
    
    func popoverDidClose(_ notification: Notification) {
        teardownDismissMonitors()
        let restorePreviousApp = shouldRestorePreviousAppOnClose
        shouldRestorePreviousAppOnClose = false
        
        // Reset the hold state whenever the popover closes so it never
        // carries over to the next session.
        appState.isHeld = false
        if !isShowingContextMenu {
            appState.scheduleClear()
        }
        
        if restorePreviousApp, !isShowingContextMenu, settingsWindow?.isVisible != true, NSApp.isActive {
            NSApp.hide(nil)
        }
    }
}
