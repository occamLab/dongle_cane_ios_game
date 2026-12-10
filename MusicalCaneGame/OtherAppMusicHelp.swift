//
//  OtherAppMusicHelp.swift
//  MusicalCaneGame
//
//  Help sheet explaining how to play music from another app (Tidal, Spotify,
//  YouTube Music…) in Music Mode. See `OtherAppMusicPlayer`.
//

import UIKit

final class OtherAppMusicHelpViewController: UIViewController {
    private static let seenKey = "hasSeenOtherAppMusicHelp"

    /// True until the help has been shown once on this device.
    static var shouldShowAutomatically: Bool {
        return !UserDefaults.standard.bool(forKey: seenKey)
    }

    /// Presents the help as a sheet from `presenter`.
    static func present(from presenter: UIViewController) {
        UserDefaults.standard.set(true, forKey: seenKey)
        let nav = UINavigationController(rootViewController: OtherAppMusicHelpViewController())
        nav.modalPresentationStyle = .pageSheet
        if let sheet = nav.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        presenter.present(nav, animated: true, completion: nil)
    }

    private static let steps = [
        "Open Tidal, Spotify, or another music app and start playing a song or playlist.",
        "Come back to Swift Song and press Start. Your music pauses until the student starts sweeping.",
        "Sweep the cane. The music plays while the sweeps are wide enough and pauses when they stop.",
        "Press Stop when you're done. Your music stays paused.",
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Music from Another App"
        view.backgroundColor = .systemBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(done))

        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        stack.addArrangedSubview(makeLabel("Swift Song can play and pause music from almost any music app.", style: .body))

        for (index, step) in OtherAppMusicHelpViewController.steps.enumerated() {
            let number = makeLabel("\(index + 1).", style: .headline)
            number.setContentHuggingPriority(.required, for: .horizontal)
            number.isAccessibilityElement = false
            let text = makeLabel(step, style: .body)
            let row = UIStackView(arrangedSubviews: [number, text])
            row.axis = .horizontal
            row.alignment = .firstBaseline
            row.spacing = 8
            row.isAccessibilityElement = true
            row.accessibilityLabel = "Step \(index + 1). \(step)"
            stack.addArrangedSubview(row)
        }

        let tipsHeading = makeLabel("Tips", style: .headline)
        tipsHeading.accessibilityTraits = UIAccessibilityTraitHeader
        stack.addArrangedSubview(tipsHeading)
        stack.addArrangedSubview(makeLabel("Keep Swift Song open on the screen during the session. If the phone locks or you switch to another app, Swift Song can't pause your music.", style: .body))
        stack.addArrangedSubview(makeLabel("Choose \"\(MusicSelection.otherAppTitle)\" for the profile on the Manage Profiles screen to use this feature.", style: .body))

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -20),
        ])
    }

    private func makeLabel(_ text: String, style: UIFontTextStyle) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = UIFont.preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        return label
    }

    @objc private func done() {
        dismiss(animated: true, completion: nil)
    }
}
