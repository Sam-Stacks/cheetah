import AppKit
import SwiftUI

struct NSTextFieldWrapper: NSViewRepresentable {
    @Binding var text: String
    @Binding var selectedRange: NSRange
    var onScrollReset: ((DiagnosticRenderObservation) -> Void)?

    init(text: Binding<String>,
         selectedRange: Binding<NSRange>,
         onScrollReset: ((DiagnosticRenderObservation) -> Void)? = nil) {
        _text = text
        _selectedRange = selectedRange
        self.onScrollReset = onScrollReset
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        let textView = NSTextView()
        textView.delegate = context.coordinator
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = false
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 14, height: 14)
        textView.font = .systemFont(ofSize: 17)
        textView.textColor = .labelColor
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = 4
        textView.defaultParagraphStyle = paragraphStyle
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude,
                                  height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.containerSize = NSSize(width: scrollView.contentSize.width,
                                                       height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.string = text
        context.coordinator.lastRenderedText = text

        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView,
              context.coordinator.lastRenderedText != text else { return }

        textView.string = text
        context.coordinator.lastRenderedText = text

        DispatchQueue.main.async {
            textView.setSelectedRange(NSRange(location: 0, length: 0))
            textView.scrollRangeToVisible(NSRange(location: 0, length: 0))
            scrollView.contentView.scroll(to: .zero)
            scrollView.reflectScrolledClipView(scrollView.contentView)
            selectedRange = NSRange(location: 0, length: 0)
            onScrollReset?(.init(displayedText: textView.string,
                                 firstVisibleCharacter: textView.string.first,
                                 selectionLocation: textView.selectedRange().location,
                                 verticalOffset: scrollView.contentView.bounds.origin.y))
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NSTextFieldWrapper
        var lastRenderedText = ""

        init(_ textField: NSTextFieldWrapper) {
            self.parent = textField
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.selectedRange = textView.selectedRange()
        }
    }
}
