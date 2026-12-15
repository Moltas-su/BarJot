import SwiftUI
import AppKit
import CoreText

struct ContentView: View {
    @Bindable var state: AppState
    @FocusState private var isFocused: Bool
    @State private var isPurgeHovered: Bool = false
    /// Debounced display value to avoid re-computing stats on every keystroke.
    @State private var displayedCharCount: Int = 0
    @State private var statsDebounceTask: Task<Void, Never>? = nil
    
    var body: some View {
        HStack(spacing: 0) {
            if state.showClipboardDrawer {
                ClipboardDrawerView(state: state)
                    .frame(width: 250)
                    .transition(.move(edge: .leading).combined(with: .opacity))
                
                Divider()
                    .transition(.opacity)
            }
            
            VStack(spacing: 0) {
                TextEditor(text: $state.text)
                    .scrollContentBackground(.hidden)
                    .font(state.fontForCurrentSize())
                    .focused($isFocused)
                    .background(TextViewIntrospector(state: state))
                    .foregroundColor(state.colorMode.textColor)
                
                if let aiError = state.aiErrorMessage {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                        Text(aiError)
                            .font(.system(size: 11))
                            .lineLimit(2)
                        Spacer()
                        Button {
                            state.dismissAIError()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .buttonStyle(.plain)
                    }
                    .foregroundColor(.orange)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                }
                
                HStack(alignment: .center) {
                    HStack(alignment: .center, spacing: 20) {
                        Button(action: {
                            state.showClipboardDrawer.toggle()
                        }) {
                            Image(systemName: state.showClipboardDrawer ? "sidebar.left" : "list.clipboard")
                                .font(.system(size: 14.5))
                                .frame(width: 18, height: 18)
                                .foregroundColor(state.showClipboardDrawer ? .accentColor : state.colorMode.textColor.opacity(0.75))
                        }
                        .buttonStyle(.plain)
                        .help("Toggle Clipboard History Drawer")
                        
                        Button(action: {
                            state.isHeld.toggle()
                        }) {
                            Image(systemName: state.isHeld ? "pin.fill" : "pin")
                                .font(.system(size: 14.5))
                                .frame(width: 18, height: 18)
                                .foregroundColor(state.isHeld ? .accentColor : state.colorMode.textColor.opacity(0.75))
                        }
                        .buttonStyle(.plain)
                        .help(state.isHeld ? "Unpin window (currently held open)" : "Pin window open while you copy things")
                        
                        Text("\(displayedCharCount)")
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundColor(state.colorMode.textColor.opacity(0.65))
                            .lineLimit(1)
                            .fixedSize()
                            .help("Character count")
                        
                        Button(action: {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(state.text, forType: .string)
                        }) {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 14.5))
                                .frame(width: 18, height: 18)
                                .foregroundColor(state.colorMode.textColor.opacity(0.75))
                        }
                        .buttonStyle(.plain)
                        .help("Copy all")
                        
                        Button(action: {
                            if let clipboardString = NSPasteboard.general.string(forType: .string) {
                                state.text = clipboardString
                            }
                        }) {
                            Image(systemName: "doc.on.clipboard")
                                .font(.system(size: 14.5))
                                .frame(width: 18, height: 18)
                                .foregroundColor(state.colorMode.textColor.opacity(0.75))
                        }
                        .buttonStyle(.plain)
                        .help("Paste (replaces all)")
                        
                        Button(action: {
                            Task {
                                await state.performAIAction()
                            }
                        }) {
                            if state.isProcessingAI {
                                TimelineView(.periodic(from: .now, by: 0.08)) { context in
                                    let step = Int(context.date.timeIntervalSinceReferenceDate / 0.08)
                                    let discreteAngle = Double((step * 15) % 360)
                                    TapeReelShape()
                                        .fill(Color.accentColor)
                                        .frame(width: 16.5, height: 16.5)
                                        .rotationEffect(.degrees(discreteAngle))
                                }
                                .frame(width: 18, height: 18)
                                .fixedSize()
                            } else {
                                TapeReelShape()
                                    .fill(state.hasInvalidCustomPrompt ? Color.orange : state.colorMode.textColor.opacity(0.8))
                                    .frame(width: 16.5, height: 16.5)
                                    .frame(width: 18, height: 18)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(state.isProcessingAI)
                        .help(state.aiButtonHelpText)
                    }
                    
                    Spacer()
                    
                    Button(action: {
                        state.clear()
                    }) {
                        Text(state.purgeDelay.shortLabel)
                            .font(.system(size: 10, weight: .semibold))
                            .underline()
                            .lineLimit(1)
                            .foregroundColor(state.colorMode.textColor.opacity(isPurgeHovered ? 1.0 : 0.6))
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        isPurgeHovered = hovering
                    }
                    .help("Clear text immediately and start fresh")
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
            }
            .frame(
                width: state.popoverSize.dimensions.width,
                height: state.popoverSize.dimensions.height
            )
            .background(state.colorMode.backgroundColor)
            .preferredColorScheme(state.colorMode.colorScheme)
            // Opt the main panel out of the drawer animation so the toolbar
            // and button icon swap stay completely static during the transition.
            .animation(nil, value: state.showClipboardDrawer)
            .onAppear {
                isFocused = true
                state.pasteClipboardIfNeeded()
                updateStats()
            }
            .onChange(of: state.text) { _, _ in
                // Debounce stats update — avoids iterating the full string on every keystroke.
                statsDebounceTask?.cancel()
                statsDebounceTask = Task {
                    try? await Task.sleep(for: .milliseconds(300))
                    guard !Task.isCancelled else { return }
                    updateStats()
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: state.showClipboardDrawer)
    }
    
    private func updateStats() {
        displayedCharCount = state.text.count
    }
}

struct ClipboardDrawerView: View {
    var state: AppState
    
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Clipboard History")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(state.colorMode.textColor.opacity(0.8))
                
                Spacer()
                
                if state.enableClipboardHistory && !ClipboardManager.shared.history.isEmpty {
                    Button(action: {
                        ClipboardManager.shared.clearHistory()
                    }) {
                        Image(systemName: "trash")
                            .foregroundColor(state.colorMode.textColor.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                    .help("Clear clipboard history")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(state.colorMode.backgroundColor.opacity(0.2))
            
            Divider()
            
            if !state.enableClipboardHistory {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "clock.badge.exclamationmark")
                        .font(.system(size: 24))
                        .foregroundColor(.secondary)
                    Text("History is disabled in Settings.")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                    Spacer()
                }
                .padding()
            } else if ClipboardManager.shared.history.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "clipboard")
                        .font(.system(size: 24))
                        .foregroundColor(.secondary)
                    Text("No history yet.")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(ClipboardManager.shared.history, id: \.self) { item in
                            Button(action: {
                                if state.text.isEmpty || state.text.hasSuffix(" ") || state.text.hasSuffix("\n") {
                                    state.text += item
                                } else {
                                    state.text += " " + item
                                }
                            }) {
                                Text(item)
                                    .lineLimit(3)
                                    .font(.system(size: 11))
                                    .foregroundColor(state.colorMode.textColor)
                                    .padding(8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            
                            Divider()
                        }
                    }
                }
            }
        }
        .background(state.colorMode.backgroundColor.opacity(0.7))
    }
}

struct TextViewIntrospector: NSViewRepresentable {
    var state: AppState
    
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            findAndConfigureTextView(in: window.contentView)
        }
        return view
    }
    
    func updateNSView(_ nsView: NSView, context: Context) {
        if let window = nsView.window, state.textView == nil || state.textView?.window !== window {
            DispatchQueue.main.async {
                guard let currentWindow = nsView.window else { return }
                if state.textView == nil || state.textView?.window !== currentWindow {
                    findAndConfigureTextView(in: currentWindow.contentView)
                }
            }
        }
    }
    
    private func findAndConfigureTextView(in view: NSView?) {
        guard let view = view else { return }
        if let scrollView = view as? NSScrollView, let textView = scrollView.documentView as? NSTextView {
            state.textView = textView
            textView.textContainerInset = NSSize(width: 12, height: 12)
            scrollView.drawsBackground = false
            scrollView.scrollerStyle = .overlay
            scrollView.autohidesScrollers = true
            
            // Lazy layout: only lay out the visible portion of a large document,
            // dramatically reducing RAM usage with large notes.
            textView.layoutManager?.allowsNonContiguousLayout = true
            
            // Enable the native red-underline spell checker.
            textView.isContinuousSpellCheckingEnabled = true
            
            // Force layout update so the cursor moves to the new inset position
            if let container = textView.textContainer {
                textView.layoutManager?.textContainerChangedGeometry(container)
            }
            textView.needsDisplay = true
        } else {
            for subview in view.subviews {
                findAndConfigureTextView(in: subview)
            }
        }
    }
}

/// Renders the ✇ (U+2707 Tape Drive) glyph as a vector Shape centered on its exact
/// circular bounds so step-rotations pivot cleanly around the center hub without wobbling.
struct TapeReelShape: Shape {
    private static let rawGlyphPath: CGPath? = {
        let attr = NSAttributedString(
            string: "✇",
            attributes: [.font: NSFont.systemFont(ofSize: 64)]
        )
        let line = CTLineCreateWithAttributedString(attr)
        guard let runs = CTLineGetGlyphRuns(line) as? [CTRun],
              let run = runs.first else { return nil }
        let attributes = CTRunGetAttributes(run) as NSDictionary
        guard let fontRef = attributes[kCTFontAttributeName] else { return nil }
        let ctFont = fontRef as! CTFont
        var glyph = CGGlyph()
        CTRunGetGlyphs(run, CFRangeMake(0, 1), &glyph)
        return CTFontCreatePathForGlyph(ctFont, glyph, nil)
    }()
    
    func path(in rect: CGRect) -> Path {
        guard rect.width > 0, rect.height > 0,
              let cgPath = Self.rawGlyphPath else { return Path() }
        let bounds = cgPath.boundingBoxOfPath
        guard bounds.width > 0, bounds.height > 0 else { return Path() }
        
        let scale = min(rect.width / bounds.width, rect.height / bounds.height)
        var transform = CGAffineTransform.identity
        // Center in target rect
        transform = transform.translatedBy(x: rect.midX, y: rect.midY)
        // Flip Y for SwiftUI coordinate space and scale to fit
        transform = transform.scaledBy(x: scale, y: -scale)
        // Translate glyph's exact visual center to origin (0, 0)
        transform = transform.translatedBy(x: -bounds.midX, y: -bounds.midY)
        
        if let transformed = cgPath.copy(using: &transform) {
            return Path(transformed)
        }
        return Path()
    }
}
