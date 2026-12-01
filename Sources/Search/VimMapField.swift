import AppKit
import SwiftUI

// Settings › Vim keys › Custom key mappings (docs/VIM.md 6 and 13): the
// lines, monospaced, what was not understood under them by line, and while
// the caret is in them the rows the line it is in can go on with
// (VimMapLine.complete), as :map in the command line offers them. A text
// view of AppKit's rather than SwiftUI's TextEditor, which says nothing of
// where the caret is and takes Tab and the arrows for itself.
//
//     map <leader>, sett|        settings   Open Settings…
//                                set        Change a setting
//
// Tab takes the row lit, or the first; ↓ and ↑ (⌃N and ⌃P) light one, and
// Return takes it once one is lit, else it begins a line as ever. Escape
// puts the rows away, and a second Escape lets the lines go, the keys
// Vim's again.

/// The rows the line the caret is in can go on with, for the field to
/// draw under it and its keys to pick from.
@MainActor
final class VimMapCompleter: ObservableObject {
    @Published private(set) var completion: VimMapLine.FieldCompletion?
    /// The row Return takes, once ↓ or ↑ lit one.
    @Published private(set) var picked: Int?
    /// Escape put the rows away: back once something is typed.
    private var dismissed = false
    /// The rows into the text view, which the view's coordinator says how.
    var take: (VimMapLine.FieldRow, NSRange) -> Void = { _, _ in }

    var rows: [VimMapLine.FieldRow] { completion?.rows ?? [] }

    func update(_ text: String, caret: Int?, typed: Bool, in browser: Browser) {
        if typed { dismissed = false }
        let now = dismissed ? nil : caret.flatMap { VimMapLine.complete(text, caret: $0, in: browser) }
        if now != completion {
            completion = now
            picked = nil
        }
    }

    func clear() {
        completion = nil
        picked = nil
    }

    func dismiss() {
        dismissed = true
        clear()
    }

    func move(_ step: Int) {
        guard !rows.isEmpty else { return }
        guard let picked else {
            self.picked = step > 0 ? 0 : rows.count - 1
            return
        }
        self.picked = (picked + step + rows.count) % rows.count
    }

    /// The row lit, or with `first` the first one.
    func accept(first: Bool) -> Bool {
        guard let completion else { return false }
        guard let index = picked ?? (first ? 0 : nil), completion.rows.indices.contains(index) else { return false }
        take(completion.rows[index], completion.range)
        return true
    }

    func accept(_ row: VimMapLine.FieldRow) {
        guard let completion else { return }
        take(row, completion.range)
    }
}

/// Settings › Vim keys › Custom key mappings: the lines, monospaced, and
/// under them what was not understood, by line, and the rows the line the
/// caret is in can go on with. Read as typed: a line counts as soon as it
/// makes sense.
struct VimMappingsField: View {
    @Binding var text: String
    @Binding var focused: Bool
    let browser: Browser
    @StateObject private var completer = VimMapCompleter()

    var body: some View {
        let problems = VimMappings(text).problems
        VStack(alignment: .leading, spacing: 6) {
            VimMappingsEditor(text: $text, focused: $focused, browser: browser, completer: completer)
                .padding(6)
                .frame(height: 112)
                .background(Palette.wash, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("\" as Vimium's\nmap <c-d> scrollPageDown\nmap <leader>, settings\nmap <leader>g :open github.com<cr>\nimap jj <esc>")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(Palette.muted)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .allowsHitTesting(false)
                    }
                }
            if focused, !completer.rows.isEmpty {
                rows
            }
            ForEach(problems, id: \.line) { problem in
                Text("Line \(problem.line): \(problem.message)")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Palette.unsafe)
            }
        }
        .padding(.trailing, 16)
        .padding(.bottom, 12)
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(Array(completer.rows.enumerated()), id: \.offset) { index, row in
                HStack(spacing: 8) {
                    Image(systemName: row.symbol)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .frame(width: 14)
                    Text(row.shown)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                    Text(row.title)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    if let keys = row.keys {
                        Text(keys)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background {
                    if index == completer.picked {
                        RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Palette.wash)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { completer.accept(row) }
            }
            Text("Tab completes · ↓ ↑ pick · Esc hides")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.top, 2)
        }
    }
}

/// The mappings' lines in a text view of AppKit's: plain, monospaced, none
/// of the Mac's substitutions (a "smart" quote is no longer Vim's).
struct VimMappingsEditor: NSViewRepresentable {
    /// Its text view's, for Vim keys to know the caret is in it: imap's
    /// keys aren't pressed in the field they are written in.
    static let identifier = NSUserInterfaceItemIdentifier("vim.maps")

    @Binding var text: String
    @Binding var focused: Bool
    let browser: Browser
    let completer: VimMapCompleter

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        guard let view = scroll.documentView as? NSTextView else { return scroll }
        view.delegate = context.coordinator
        view.identifier = VimMappingsEditor.identifier
        view.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        view.textColor = Palette.NS.ink
        view.insertionPointColor = Palette.NS.ink
        view.drawsBackground = false
        view.isRichText = false
        view.importsGraphics = false
        view.allowsUndo = true
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.isAutomaticTextCompletionEnabled = false
        view.textContainerInset = NSSize(width: 0, height: 0)
        view.string = text
        context.coordinator.view = view
        completer.take = { [weak coordinator = context.coordinator] row, range in coordinator?.take(row, range) }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let view = scroll.documentView as? NSTextView else { return }
        if view.string != text {
            let selection = view.selectedRange()
            view.string = text
            let length = (text as NSString).length
            view.setSelectedRange(NSRange(location: min(selection.location, length), length: 0))
        }
        // Settings' Edit, or Return on the row with Vim keys: the caret in.
        if focused, view.window != nil, view.window?.firstResponder !== view {
            DispatchQueue.main.async {
                guard focused, let window = view.window, window.firstResponder !== view else { return }
                window.makeFirstResponder(view)
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: VimMappingsEditor
        weak var view: NSTextView?

        init(_ parent: VimMappingsEditor) { self.parent = parent }

        private var caret: Int? {
            guard let view, view.window?.firstResponder === view else { return nil }
            let selection = view.selectedRange()
            return selection.length == 0 ? selection.location : nil
        }

        private func refresh(typed: Bool) {
            guard let view else { return }
            parent.completer.update(view.string, caret: caret, typed: typed, in: parent.browser)
        }

        func textDidBeginEditing(_ notification: Notification) {
            if !parent.focused { parent.focused = true }
            refresh(typed: false)
        }

        func textDidEndEditing(_ notification: Notification) {
            if parent.focused { parent.focused = false }
            parent.completer.clear()
        }

        func textDidChange(_ notification: Notification) {
            guard let view else { return }
            if parent.text != view.string { parent.text = view.string }
            refresh(typed: true)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            refresh(typed: false)
        }

        func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            let completer = parent.completer
            switch selector {
            case #selector(NSResponder.insertTab(_:)):
                return completer.accept(first: true)
            // ↓ and ↑, and ⌃N and ⌃P, which a text view reads as the same.
            case #selector(NSResponder.moveDown(_:)):
                guard !completer.rows.isEmpty else { return false }
                completer.move(1)
                return true
            case #selector(NSResponder.moveUp(_:)):
                guard !completer.rows.isEmpty else { return false }
                completer.move(-1)
                return true
            case #selector(NSResponder.insertBacktab(_:)):
                guard !completer.rows.isEmpty else { return false }
                completer.move(-1)
                return true
            case #selector(NSResponder.insertNewline(_:)):
                return completer.accept(first: false)
            case #selector(NSResponder.cancelOperation(_:)):
                // The rows away first; then the lines let go, as Escape
                // lets a field go, and the keys are Vim's again.
                if !completer.rows.isEmpty {
                    completer.dismiss()
                } else {
                    textView.window?.makeFirstResponder(nil)
                }
                return true
            default:
                return false
            }
        }

        func take(_ row: VimMapLine.FieldRow, _ range: NSRange) {
            guard let view else { return }
            view.insertText(row.insert, replacementRange: range)
        }
    }
}
