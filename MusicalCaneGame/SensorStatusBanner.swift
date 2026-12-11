//
//  SensorStatusBanner.swift
//  MusicalCaneGame
//
//  The sensor connection banner, and a container view controller that pins it
//  above the app's navigation controller so it is visible on every screen.
//

import UIKit
import Combine

/// Shows the app's content (the main navigation controller) with the sensor
/// status banner pinned above it.
final class SensorStatusContainerViewController: UIViewController {
    let content: UIViewController
    private let banner = SensorStatusBannerView()

    init(content: UIViewController) {
        self.content = content
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        // Fills the status bar area above the banner in the banner's color.
        view.backgroundColor = banner.backgroundColor

        addChildViewController(content)
        content.view.translatesAutoresizingMaskIntoConstraints = false
        banner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(content.view)
        view.addSubview(banner)

        NSLayoutConstraint.activate([
            banner.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            banner.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            banner.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            content.view.topAnchor.constraint(equalTo: banner.bottomAnchor),
            content.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            content.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            content.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        content.didMove(toParentViewController: self)
    }

    override var childViewControllerForStatusBarStyle: UIViewController? { return content }
    override var childViewControllerForStatusBarHidden: UIViewController? { return content }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return content.supportedInterfaceOrientations
    }
}

/// Banner showing whether a sensor is connected and its battery level. It keeps
/// itself up to date from `SensorStatus.shared`, so it can be placed anywhere.
final class SensorStatusBannerView: UIView {
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private var cancellable: AnyCancellable?

    override init(frame: CGRect) {
        super.init(frame: frame)
        // The banner is on every screen. At the largest accessibility text
        // sizes it took up a third of the screen and pushed game controls off
        // it, so cap its text a little below the maximum.
        maximumContentSizeCategory = .accessibilityMedium
        backgroundColor = .secondarySystemBackground

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        iconView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .title3)
        iconView.setContentHuggingPriority(.required, for: .horizontal)

        titleLabel.font = UIFont.preferredFont(forTextStyle: .subheadline).withBoldTraits()
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.numberOfLines = 0

        detailLabel.font = UIFont.preferredFont(forTextStyle: .footnote)
        detailLabel.adjustsFontForContentSizeCategory = true
        detailLabel.textColor = .secondaryLabel
        detailLabel.numberOfLines = 0

        let textStack = UIStackView(arrangedSubviews: [titleLabel, detailLabel])
        textStack.axis = .vertical
        textStack.spacing = 1

        let row = UIStackView(arrangedSubviews: [iconView, textStack])
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        addSubview(row)

        let separator = UIView()
        separator.translatesAutoresizingMaskIntoConstraints = false
        separator.backgroundColor = .separator
        addSubview(separator)

        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: layoutMarginsGuide.trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            iconView.widthAnchor.constraint(greaterThanOrEqualToConstant: 28),
            separator.leadingAnchor.constraint(equalTo: leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: trailingAnchor),
            separator.bottomAnchor.constraint(equalTo: bottomAnchor),
            separator.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale),
        ])

        // Read the banner as one element rather than icon + two labels.
        isAccessibilityElement = true
        accessibilityTraits = UIAccessibilityTraitStaticText

        let status = SensorStatus.shared
        cancellable = status.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.update(with: status) }
        update(with: status)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func update(with status: SensorStatus) {
        titleLabel.text = status.title
        detailLabel.text = status.detail
        accessibilityLabel = status.accessibilityDescription

        let symbol: String
        let tint: UIColor
        switch status.connection {
        case .connected:
            if let level = status.batteryLevel {
                symbol = SensorStatusBannerView.batterySymbol(for: level)
                tint = status.isBatteryLow ? .systemRed : .systemGreen
            } else {
                symbol = "checkmark.circle.fill"
                tint = .systemGreen
            }
        case .connecting:
            symbol = "antenna.radiowaves.left.and.right"
            tint = .systemOrange
        case .disconnected:
            symbol = "xmark.circle.fill"
            tint = .systemGray
        case .bluetoothOff, .bluetoothNotAllowed:
            symbol = "exclamationmark.triangle.fill"
            tint = .systemRed
        }
        iconView.image = UIImage(systemName: symbol)
        iconView.tintColor = tint
    }

    private static func batterySymbol(for level: Int) -> String {
        switch level {
        case 88...: return "battery.100"
        case 63..<88: return "battery.75"
        case 38..<63: return "battery.50"
        case 13..<38: return "battery.25"
        default: return "battery.0"
        }
    }
}

private extension UIFont {
    /// The same font (and Dynamic Type scaling) with bold added.
    func withBoldTraits() -> UIFont {
        guard let descriptor = fontDescriptor.withSymbolicTraits(.traitBold) else { return self }
        return UIFont(descriptor: descriptor, size: 0)
    }
}
