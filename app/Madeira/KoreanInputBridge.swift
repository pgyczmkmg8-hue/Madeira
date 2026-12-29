import UIKit

final class KoreanCompositionField: UITextField {}

/// Compose locally so unfinished Hangul never reaches the game's raw key stream.
@MainActor
final class KoreanInputBridge: UIView, UITextFieldDelegate {
    private weak var owner: UIView?
    private let field = KoreanCompositionField()
    private var closing = false

    static func button(for owner: UIView) -> UIButton {
        let button = UIButton(type: .system)
        button.configuration = .tinted()
        button.setTitle("한글 입력", for: .normal)
        button.addAction(UIAction { [weak owner] _ in
            guard let owner, owner.isFirstResponder, let window = owner.window,
                  !window.subviews.contains(where: { $0 is KoreanInputBridge }) else { return }
            let editor = KoreanInputBridge(frame: .zero)
            editor.open(in: window, owner: owner)
        }, for: .touchUpInside)
        return button
    }

    private func open(in window: UIWindow, owner: UIView) {
        self.owner = owner
        HardwareInput.shared.cancelPaste()
        (owner as? LibraryKeyInput)?.releaseModifiers()
        backgroundColor = .secondarySystemBackground
        layer.cornerRadius = 12
        field.delegate = self
        field.placeholder = "한국어 키보드로 입력"
        field.borderStyle = .roundedRect
        field.keyboardType = .default
        field.returnKeyType = .done
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.smartInsertDeleteType = .no
        field.autocapitalizationType = .none
        field.smartQuotesType = .no
        field.smartDashesType = .no
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let send = UIButton(type: .system)
        send.setTitle("전송", for: .normal)
        send.addAction(UIAction { [weak self] _ in self?.finish(send: true) }, for: .touchUpInside)
        let cancel = UIButton(type: .system)
        cancel.setTitle("취소", for: .normal)
        cancel.addAction(UIAction { [weak self] _ in self?.finish(send: false) }, for: .touchUpInside)
        let row = UIStackView(arrangedSubviews: [field, send, cancel])
        row.spacing = 8
        addSubview(row)
        window.addSubview(self)
        translatesAutoresizingMaskIntoConstraints = false
        row.translatesAutoresizingMaskIntoConstraints = false
        let safe = window.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            topAnchor.constraint(equalTo: safe.topAnchor, constant: 8),
            leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 12),
            trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -12),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
            row.heightAnchor.constraint(equalToConstant: 44),
            send.widthAnchor.constraint(equalToConstant: 48),
            cancel.widthAnchor.constraint(equalToConstant: 48)
        ])
        if !field.becomeFirstResponder() { removeFromSuperview() }
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        // Keep UIKit in charge of this Return event until its callbacks finish.
        // In particular, never synthesize a second Enter in the Windows app.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.field.isFirstResponder else { return }
            self.finish(send: true)
        }
        return false
    }

    func textFieldDidEndEditing(_ textField: UITextField) {
        if !closing { removeFromSuperview() }
    }

    private func finish(send: Bool) {
        guard !closing, let host = window else { return }
        closing = true
        if send { field.unmarkText() }
        let value = field.text ?? ""
        guard let owner, owner.window === host, !host.isHidden else {
            removeFromSuperview()
            return
        }
        // Transfer focus before removing the editor. If UIKit refuses, keep the draft.
        guard owner.becomeFirstResponder() else {
            closing = false
            if !field.isFirstResponder { _ = field.becomeFirstResponder() }
            return
        }
        removeFromSuperview()
        guard send, !value.isEmpty else { return }
        DispatchQueue.main.async { [weak owner, weak host] in
            guard let owner, let host, owner.window === host, owner.isFirstResponder,
                  !host.isHidden, host.windowScene?.activationState == .foregroundActive else { return }
            HardwareInput.shared.sendComposedText(value)
        }
    }
}
