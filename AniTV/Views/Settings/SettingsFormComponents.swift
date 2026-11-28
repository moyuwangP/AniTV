//
//  SettingsFormComponents.swift
//  AniTV
//
//  Created by Codex on 2026/11/28.
//

import SwiftUI
import UIKit
import Combine

/// Pure normalization and validation helpers for Settings controls.
enum SettingsValueNormalizer {
    static let completionThresholdOptions: [Double] = [0.8, 0.85, 0.9, 0.95]
    static let searchConcurrencyOptions: [Int] = [1, 3, 5, 8, 10]
    static let danmakuAreaOptions: [(title: String, value: Double)] = [
        ("全屏", 1.0),
        ("3/4", 0.75),
        ("1/2", 0.5),
        ("1/4", 0.25),
        ("1/8", 0.125)
    ]

    static func normalizedCompletionThreshold(_ value: Double) -> Double {
        completionThresholdOptions.first(where: { abs($0 - value) < 0.01 }) ?? 0.9
    }

    static func normalizedDanmakuDisplayArea(_ value: Double) -> Double {
        danmakuAreaOptions.first(where: { abs($0.value - value) < 0.01 })?.value ?? 1.0
    }

    static func normalizedSearchConcurrency(_ value: Int) -> Int {
        searchConcurrencyOptions.contains(value) ? value : 5
    }

    static func canSaveLocalMediaSource(name: String, baseURL: String) -> Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

struct SettingsDropdownOption<Value: Hashable>: Hashable {
    let title: String
    let value: Value
}

struct SettingsDropdownPresentation: Identifiable {
    let id = UUID()
    let title: String
    let optionTitles: [String]
    let selectedIndex: Int
    let onSelectIndex: (Int) -> Void
}

private struct PresentSettingsDropdownKey: EnvironmentKey {
    static let defaultValue: ((SettingsDropdownPresentation) -> Void)? = nil
}

extension EnvironmentValues {
    var presentSettingsDropdown: ((SettingsDropdownPresentation) -> Void)? {
        get { self[PresentSettingsDropdownKey.self] }
        set { self[PresentSettingsDropdownKey.self] = newValue }
    }
}

/// Unified dropdown row for settings with 3+ options.
/// Opens a pure SwiftUI tvOS frosted picker overlay so initial focus lands on the currently
/// selected option and closing via Menu never swallows the next OK press.
struct SettingsDropdownRow<Value: Hashable>: View {
    let title: String
    let selection: Binding<Value>
    let options: [SettingsDropdownOption<Value>]
    var accessibilityIdentifier: String? = nil

    @Environment(\.presentSettingsDropdown) private var presentSettingsDropdown

    private var selectedIndex: Int {
        options.firstIndex(where: { $0.value == selection.wrappedValue }) ?? 0
    }

    private var selectedTitle: String {
        options.first(where: { $0.value == selection.wrappedValue })?.title
            ?? options.first?.title
            ?? ""
    }

    var body: some View {
        let button = SettingsRowButton(enablePressScale: true) {
            presentSettingsDropdown?(
                SettingsDropdownPresentation(
                    title: title,
                    optionTitles: options.map(\.title),
                    selectedIndex: selectedIndex,
                    onSelectIndex: { index in
                        guard options.indices.contains(index) else { return }
                        selection.wrappedValue = options[index].value
                    }
                )
            )
        } label: {
            HStack {
                Text(title)
                    .font(.headline.weight(.medium))

                Spacer()

                HStack(spacing: 10) {
                    Text(selectedTitle)
                        .font(.headline.weight(.semibold))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 16, weight: .semibold))
                }
            }
            .padding(.horizontal, 28)
            .frame(height: 76)
        }
        .accessibilityLabel(title)
        .accessibilityValue(selectedTitle)

        if let accessibilityIdentifier, !accessibilityIdentifier.isEmpty {
            button.accessibilityIdentifier(accessibilityIdentifier)
        } else {
            button
        }
    }
}

/// Emby-style two-column input row for tvOS settings forms.
/// Uses a pure SwiftUI focusable button + hidden UITextField bridge so pressing OK
/// directly launches the native tvOS full-screen keyboard without an intermediate alert.
struct SettingsFormInputRow: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    let focusID: String
    var focusedItem: FocusState<String?>.Binding
    var isSecure: Bool = false
    var keyboardType: UIKeyboardType = .default
    var labelWidth: CGFloat = 216
    var accessibilityIdentifier: String? = nil

    @State private var keyboardTriggerToken: Int = 0

    private var accessibilityValueText: String {
        if isSecure {
            return text.isEmpty ? "" : String(repeating: "•", count: min(text.count, 24))
        }
        return text
    }

    var body: some View {
        HStack(alignment: .center, spacing: 24) {
            Text(title)
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(.white.opacity(0.72))
                .lineLimit(1)
                .frame(width: labelWidth, alignment: .leading)

            inputButton
        }
        .background(
            TVDirectKeyboardBridge(
                text: text,
                placeholder: placeholder.isEmpty ? title : placeholder,
                isSecure: isSecure,
                keyboardType: keyboardType,
                triggerToken: keyboardTriggerToken,
                onCommit: { committedText in
                    text = committedText
                },
                onDismiss: {
                    focusedItem.wrappedValue = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        focusedItem.wrappedValue = focusID
                    }
                }
            )
            .frame(width: 1, height: 1)
        )
    }

    @ViewBuilder
    private var inputButton: some View {
        let button = Button {
            keyboardTriggerToken += 1
        } label: {
            SettingsFormInputBox(
                text: text,
                placeholder: placeholder,
                isSecure: isSecure
            )
        }
        .buttonStyle(CleanButtonStyle())
        .focused(focusedItem, equals: focusID)
        .accessibilityLabel(title)
        .accessibilityValue(accessibilityValueText)

        if let accessibilityIdentifier, !accessibilityIdentifier.isEmpty {
            button.accessibilityIdentifier(accessibilityIdentifier)
        } else {
            button
        }
    }
}

private struct SettingsFormInputBox: View {
    let text: String
    let placeholder: String
    let isSecure: Bool

    @Environment(\.isFocused) private var isFocused

    private var displayText: String {
        if text.isEmpty {
            return placeholder
        }
        if isSecure {
            return String(repeating: "•", count: min(text.count, 24))
        }
        return text
    }

    private var textColor: Color {
        if text.isEmpty {
            return isFocused ? Color.black.opacity(0.42) : Color.white.opacity(0.42)
        }
        return isFocused ? Color.black : Color.white
    }

    var body: some View {
        Text(displayText)
            .font(.system(size: 30, weight: .regular))
            .foregroundStyle(textColor)
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 60)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isFocused ? Color.white : Color.white.opacity(0.14))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(isFocused ? Color.clear : Color.white.opacity(0.08), lineWidth: 1)
            )
            .scaleEffect(isFocused ? 1.02 : 1.0)
            .shadow(
                color: isFocused ? Color.black.opacity(0.32) : .clear,
                radius: isFocused ? 12 : 0,
                y: isFocused ? 4 : 0
            )
            .animation(.easeOut(duration: 0.16), value: isFocused)
    }
}

private final class TVDirectKeyboardTextField: UITextField {
    var isActivatingKeyboard: Bool = false
    private var savedWindowTintColor: UIColor?
    private var hasSavedWindowTintColor: Bool = false

    override var canBecomeFocused: Bool {
        isActivatingKeyboard || isFirstResponder
    }

    func applyIdleHiddenAppearance() {
        isActivatingKeyboard = false
        alpha = 0.01
        textColor = .clear
        tintColor = .clear
        isAccessibilityElement = false
    }

    func applyActiveKeyboardAppearance() {
        isActivatingKeyboard = true
        alpha = 1.0
        textColor = .white
        tintColor = .white
        isAccessibilityElement = true
    }

    func applyKeyboardPresentationTint() {
        guard let window else { return }
        if !hasSavedWindowTintColor {
            savedWindowTintColor = window.tintColor
            hasSavedWindowTintColor = true
        }
        window.tintColor = .white
        var controller = window.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        controller?.view?.tintColor = .white
    }

    func restoreWindowTintIfNeeded() {
        guard hasSavedWindowTintColor else { return }
        window?.tintColor = savedWindowTintColor
        savedWindowTintColor = nil
        hasSavedWindowTintColor = false
    }
}

private struct TVDirectKeyboardBridge: UIViewRepresentable {
    let text: String
    let placeholder: String
    let isSecure: Bool
    let keyboardType: UIKeyboardType
    let triggerToken: Int
    let onCommit: (String) -> Void
    let onDismiss: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(boundText: text, onCommit: onCommit, onDismiss: onDismiss)
    }

    func makeUIView(context: Context) -> TVDirectKeyboardTextField {
        let field = TVDirectKeyboardTextField(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        field.backgroundColor = .clear
        field.borderStyle = .none
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.spellCheckingType = .no
        field.returnKeyType = .done
        field.delegate = context.coordinator
        field.applyIdleHiddenAppearance()

        field.text = text
        field.placeholder = placeholder
        field.isSecureTextEntry = isSecure
        field.keyboardType = keyboardType
        return field
    }

    func updateUIView(_ uiView: TVDirectKeyboardTextField, context: Context) {
        context.coordinator.boundText = text
        context.coordinator.onCommit = onCommit
        context.coordinator.onDismiss = onDismiss

        if !uiView.isFirstResponder {
            uiView.text = text
            uiView.placeholder = placeholder
            uiView.isSecureTextEntry = isSecure
            uiView.keyboardType = keyboardType
        }

        if triggerToken != context.coordinator.lastTriggerToken {
            context.coordinator.lastTriggerToken = triggerToken
            context.coordinator.didCommit = false

            uiView.text = text
            uiView.placeholder = placeholder
            uiView.isSecureTextEntry = isSecure
            uiView.keyboardType = keyboardType
            uiView.applyActiveKeyboardAppearance()

            DispatchQueue.main.async {
                guard uiView.window != nil else {
                    uiView.restoreWindowTintIfNeeded()
                    uiView.applyIdleHiddenAppearance()
                    return
                }
                uiView.applyKeyboardPresentationTint()
                if uiView.becomeFirstResponder() {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        guard uiView.isFirstResponder else { return }
                        uiView.applyKeyboardPresentationTint()
                    }
                } else {
                    uiView.restoreWindowTintIfNeeded()
                    uiView.applyIdleHiddenAppearance()
                }
            }
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var lastTriggerToken: Int = 0
        var didCommit: Bool = false
        var boundText: String
        var onCommit: (String) -> Void
        var onDismiss: () -> Void

        init(
            boundText: String,
            onCommit: @escaping (String) -> Void,
            onDismiss: @escaping () -> Void
        ) {
            self.boundText = boundText
            self.onCommit = onCommit
            self.onDismiss = onDismiss
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            (textField as? TVDirectKeyboardTextField)?.applyKeyboardPresentationTint()
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            didCommit = true
            textField.resignFirstResponder()
            return true
        }

        func textFieldDidEndEditing(_ textField: UITextField, reason: UITextField.DidEndEditingReason) {
            if let keyboardField = textField as? TVDirectKeyboardTextField {
                keyboardField.restoreWindowTintIfNeeded()
                keyboardField.applyIdleHiddenAppearance()
            }
            let shouldCommit = (reason == .committed || didCommit)
            let finalText = textField.text ?? ""
            didCommit = false

            if shouldCommit {
                onCommit(finalText)
            } else {
                textField.text = boundText
            }
            onDismiss()
        }
    }
}

// MARK: - Video Source Order Row (tvOS Press Bounce + Context Menu + Directional Trapping)

final class SourceOrderRowModel: ObservableObject {
    @Published var index: Int
    @Published var sourceName: String
    @Published var isEditing: Bool
    @Published var isDimmed: Bool
    @Published var isFocused: Bool = false
    @Published var isPressed: Bool = false

    init(
        index: Int,
        sourceName: String,
        isEditing: Bool,
        isDimmed: Bool
    ) {
        self.index = index
        self.sourceName = sourceName
        self.isEditing = isEditing
        self.isDimmed = isDimmed
    }
}

private struct SourceOrderRowContentView: View {
    @ObservedObject var model: SourceOrderRowModel

    private var isHighlighted: Bool {
        model.isFocused || model.isEditing
    }

    private var pressScaleMultiplier: CGFloat {
        model.isPressed ? 0.98 : 1.0
    }

    var body: some View {
        HStack(spacing: 14) {
            Text("\(model.index + 1)")
                .font(.callout.weight(.bold).monospacedDigit())
                .opacity(0.65)
                .frame(width: 28, alignment: .leading)

            Text(model.sourceName)
                .font(.headline.weight(.medium))
                .lineLimit(1)

            Spacer()

            if model.isEditing {
                HStack(spacing: 8) {
                    Text("排序中")
                        .font(.callout.weight(.semibold))
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 15, weight: .bold))
                }
            } else if model.index == 0 {
                Text("优先")
                    .font(.callout.weight(.semibold))
                    .opacity(0.75)
            }
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity)
        .frame(height: 72)
        .foregroundStyle(isHighlighted ? Color.black : Color.white)
        .background(
            Capsule()
                .fill(isHighlighted ? Color.white : Color.white.opacity(0.18))
        )
        .overlay(
            Capsule()
                .stroke(
                    model.isEditing ? Color.cyan : Color.clear,
                    lineWidth: 3
                )
        )
        .scaleEffect((isHighlighted ? 1.03 : 1.0) * pressScaleMultiplier)
        .shadow(
            color: model.isEditing ? Color.black.opacity(0.45) : .clear,
            radius: model.isEditing ? 18 : 0,
            y: model.isEditing ? 6 : 0
        )
        .opacity(model.isDimmed ? 0.42 : 1.0)
        .animation(.easeInOut(duration: 0.15), value: isHighlighted)
        .animation(.easeOut(duration: 0.1), value: model.isPressed)
        .animation(.easeOut(duration: 0.16), value: model.isEditing)
    }
}

struct TVSourceOrderRow: UIViewRepresentable {
    let index: Int
    let sourceName: String
    let isEditing: Bool
    let isDimmed: Bool
    let isDisabled: Bool
    let onSelect: () -> Void
    let onLongPressBegan: () -> Void
    let onLongPressEnded: () -> Void
    let onMoveDirection: (MoveCommandDirection) -> Void
    let onFocusChange: (Bool) -> Void

    func makeCoordinator() -> SourceOrderRowModel {
        SourceOrderRowModel(
            index: index,
            sourceName: sourceName,
            isEditing: isEditing,
            isDimmed: isDimmed
        )
    }

    func makeUIView(context: Context) -> TVSourceOrderRowContainerView {
        let container = TVSourceOrderRowContainerView(model: context.coordinator)
        container.apply(
            index: index,
            sourceName: sourceName,
            isEditing: isEditing,
            isDimmed: isDimmed,
            isDisabled: isDisabled,
            onSelect: onSelect,
            onLongPressBegan: onLongPressBegan,
            onLongPressEnded: onLongPressEnded,
            onMoveDirection: onMoveDirection,
            onFocusChange: onFocusChange
        )
        return container
    }

    func updateUIView(_ uiView: TVSourceOrderRowContainerView, context: Context) {
        uiView.apply(
            index: index,
            sourceName: sourceName,
            isEditing: isEditing,
            isDimmed: isDimmed,
            isDisabled: isDisabled,
            onSelect: onSelect,
            onLongPressBegan: onLongPressBegan,
            onLongPressEnded: onLongPressEnded,
            onMoveDirection: onMoveDirection,
            onFocusChange: onFocusChange
        )
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: TVSourceOrderRowContainerView,
        context: Context
    ) -> CGSize? {
        CGSize(width: proposal.width ?? 822, height: 72)
    }
}

final class TVSourceOrderRowContainerView: UIView {
    private let model: SourceOrderRowModel
    private let hostingController: UIHostingController<SourceOrderRowContentView>

    private var isDisabled: Bool = false
    private var isEditing: Bool = false
    private var isSelectPressActive: Bool = false
    private var longPressWorkItem: DispatchWorkItem?
    private var longPressTriggeredForCurrentPress: Bool = false
    private let longPressDuration: TimeInterval = 0.45

    private var onSelect: (() -> Void)?
    private var onLongPressBegan: (() -> Void)?
    private var onLongPressEnded: (() -> Void)?
    private var onMoveDirection: ((MoveCommandDirection) -> Void)?
    private var onFocusChange: ((Bool) -> Void)?

    init(model: SourceOrderRowModel) {
        self.model = model
        self.hostingController = UIHostingController(rootView: SourceOrderRowContentView(model: model))
        super.init(frame: .zero)

        backgroundColor = .clear
        clipsToBounds = false
        isAccessibilityElement = true
        accessibilityTraits = .button

        let hostedView = hostingController.view!
        hostedView.backgroundColor = .clear
        hostedView.clipsToBounds = false
        hostedView.isUserInteractionEnabled = false
        hostedView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hostedView)
        NSLayoutConstraint.activate([
            hostedView.leadingAnchor.constraint(equalTo: leadingAnchor),
            hostedView.trailingAnchor.constraint(equalTo: trailingAnchor),
            hostedView.topAnchor.constraint(equalTo: topAnchor),
            hostedView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var canBecomeFocused: Bool {
        !isDisabled
    }

    func apply(
        index: Int,
        sourceName: String,
        isEditing: Bool,
        isDimmed: Bool,
        isDisabled: Bool,
        onSelect: @escaping () -> Void,
        onLongPressBegan: @escaping () -> Void,
        onLongPressEnded: @escaping () -> Void,
        onMoveDirection: @escaping (MoveCommandDirection) -> Void,
        onFocusChange: @escaping (Bool) -> Void
    ) {
        let wasEditing = self.isEditing
        self.isEditing = isEditing
        self.isDisabled = isDisabled
        self.onSelect = onSelect
        self.onLongPressBegan = onLongPressBegan
        self.onLongPressEnded = onLongPressEnded
        self.onMoveDirection = onMoveDirection
        self.onFocusChange = onFocusChange

        if wasEditing != isEditing {
            cancelPendingLongPress()
            isSelectPressActive = false
        }

        accessibilityIdentifier = "datasource_source_row_\(index)"
        let suffix = isEditing ? " 排序中" : (index == 0 ? " 优先" : "")
        accessibilityLabel = "\(index + 1) \(sourceName)\(suffix)"

        let focusedNow = self.isFocused
        let needsModelUpdate =
            model.index != index ||
            model.sourceName != sourceName ||
            model.isEditing != isEditing ||
            model.isDimmed != isDimmed ||
            model.isFocused != focusedNow ||
            (wasEditing != isEditing && model.isPressed)

        if needsModelUpdate {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if wasEditing != isEditing, self.model.isPressed {
                    self.model.isPressed = false
                }
                if self.model.index != index { self.model.index = index }
                if self.model.sourceName != sourceName { self.model.sourceName = sourceName }
                if self.model.isEditing != isEditing { self.model.isEditing = isEditing }
                if self.model.isDimmed != isDimmed { self.model.isDimmed = isDimmed }
                let latestFocus = self.isFocused
                if self.model.isFocused != latestFocus {
                    self.model.isFocused = latestFocus
                }
            }
        }
    }

    override func didUpdateFocus(
        in context: UIFocusUpdateContext,
        with coordinator: UIFocusAnimationCoordinator
    ) {
        super.didUpdateFocus(in: context, with: coordinator)
        let nowFocused = (context.nextFocusedView === self)
        model.isFocused = nowFocused
        if !nowFocused {
            let wasLongPressTriggered = longPressTriggeredForCurrentPress
            cancelPendingLongPress()
            isSelectPressActive = false
            model.isPressed = false
            if wasLongPressTriggered {
                DispatchQueue.main.async { [weak self] in
                    self?.onLongPressEnded?()
                }
            }
        }
        onFocusChange?(nowFocused)
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if isEditing, let directionalPress = presses.first(where: {
            $0.type == .upArrow || $0.type == .downArrow || $0.type == .leftArrow || $0.type == .rightArrow
        }) {
            let direction: MoveCommandDirection
            switch directionalPress.type {
            case .upArrow: direction = .up
            case .downArrow: direction = .down
            case .leftArrow: direction = .left
            case .rightArrow: direction = .right
            default: return
            }
            onMoveDirection?(direction)
            return
        }

        if presses.contains(where: { $0.type == .select }) {
            guard !isDisabled else { return }
            guard !isSelectPressActive else { return }
            isSelectPressActive = true
            longPressTriggeredForCurrentPress = false
            model.isPressed = true
            if !isEditing {
                let workItem = DispatchWorkItem { [weak self] in
                    guard let self, self.isFocused, !self.isDisabled, !self.isEditing, self.isSelectPressActive else { return }
                    self.longPressTriggeredForCurrentPress = true
                    self.model.isPressed = false
                    self.longPressWorkItem = nil
                    self.onLongPressBegan?()
                }
                longPressWorkItem = workItem
                DispatchQueue.main.asyncAfter(deadline: .now() + longPressDuration, execute: workItem)
            }
            return
        }
        super.pressesBegan(presses, with: event)
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if presses.contains(where: { $0.type == .select }) {
            let triggeredLongPress = longPressTriggeredForCurrentPress
            let wasPressed = model.isPressed
            cancelPendingLongPress()
            isSelectPressActive = false
            model.isPressed = false
            if triggeredLongPress {
                DispatchQueue.main.async { [weak self] in
                    self?.onLongPressEnded?()
                }
            } else if wasPressed && !isDisabled {
                onSelect?()
            }
            return
        }
        super.pressesEnded(presses, with: event)
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if presses.contains(where: { $0.type == .select }) {
            let triggeredLongPress = longPressTriggeredForCurrentPress
            cancelPendingLongPress()
            isSelectPressActive = false
            model.isPressed = false
            if triggeredLongPress {
                DispatchQueue.main.async { [weak self] in
                    self?.onLongPressEnded?()
                }
            }
            return
        }
        super.pressesCancelled(presses, with: event)
    }

    private func cancelPendingLongPress() {
        longPressWorkItem?.cancel()
        longPressWorkItem = nil
        longPressTriggeredForCurrentPress = false
    }
}
