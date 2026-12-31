import UIKit

/// מסך "נחיתת חירום": מופיע כשהאתר לא נטען. לא מציגים מידע ישן על טיסה.
final class OfflineView: UIView {
    var onRetry: (() -> Void)?

    init(english: Bool) {
        super.init(frame: .zero)
        backgroundColor = UIColor(red: 0x1F/255, green: 0x4A/255, blue: 0x38/255, alpha: 1)
        let cream = UIColor(red: 0xF8/255, green: 0xF3/255, blue: 0xE8/255, alpha: 1)

        let title = UILabel()
        title.text = english ? "Emergency landing" : "נחיתת חירום"
        title.font = .systemFont(ofSize: 30, weight: .heavy)
        let text = UILabel()
        text.text = english ? "SKYZO can't load without internet. Check the connection and try again."
                            : "SKYZO לא נטען בלי אינטרנט. בדקו את החיבור ונסו שוב."
        text.font = .preferredFont(forTextStyle: .body)
        for l in [title, text] { l.textColor = cream; l.textAlignment = .center; l.numberOfLines = 0 }

        var cfg = UIButton.Configuration.filled()
        cfg.title = english ? "Try again" : "לנסות שוב"
        cfg.baseBackgroundColor = cream
        cfg.baseForegroundColor = backgroundColor
        cfg.cornerStyle = .large
        cfg.contentInsets = .init(top: 14, leading: 28, bottom: 14, trailing: 28)
        let button = UIButton(configuration: cfg, primaryAction: UIAction { [weak self] _ in self?.onRetry?() })

        let stack = UIStackView(arrangedSubviews: [title, text, button])
        stack.axis = .vertical
        stack.spacing = 18
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -32)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}
