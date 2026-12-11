//
//  SteppedAccessibleSlider.swift
//  MusicalCaneGame
//
//  Created by Paul Ruvolo on 2/6/26.
//  Copyright © 2026 occamlab. All rights reserved.
//

import UIKit

class SteppedAccessibleSlider: UISlider {

    var step: Float = 1.0

    /// Builds what VoiceOver reads for a value. Defaults to inches.
    var accessibilityValueFormatter: (Float) -> String = { "\(SteppedAccessibleSlider.format($0)) inches" } {
        didSet { updateAccessibilityValue() }
    }


    private func commonInit() {
        // run once on creation
        updateAccessibilityValue()

        // if you want to ensure updates when the user drags:
        addTarget(self, action: #selector(onValueChanged), for: .valueChanged)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    override var value: Float {
        didSet { updateAccessibilityValue() }
    }

    // `setValue(_:animated:)` does not go through the `value` setter above, so
    // without this VoiceOver kept announcing the storyboard's initial value
    // (40 inches) after a profile's saved value was loaded (SS-010).
    override func setValue(_ value: Float, animated: Bool) {
        super.setValue(value, animated: animated)
        updateAccessibilityValue()
    }

    @objc private func onValueChanged() {
        updateAccessibilityValue()
    }

    // Step to the next whole multiple of `step`, so a saved value like 30.4
    // goes to 31, 32, ... rather than 31.4, 32.4, ...
    override func accessibilityIncrement() {
        let next = (value / step).rounded(.down) * step + step
        setValue(min(next, maximumValue), animated: true)
        sendActions(for: .valueChanged)
    }

    override func accessibilityDecrement() {
        let previous = (value / step).rounded(.up) * step - step
        setValue(max(previous, minimumValue), animated: true)
        sendActions(for: .valueChanged)
    }

    private func updateAccessibilityValue() {
        accessibilityValue = accessibilityValueFormatter(value)
    }

    private static let formatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 1
        return formatter
    }()

    /// Formats a length for display, e.g. 40 -> "40", 40.25 -> "40.3".
    static func format(_ value: Float) -> String {
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// Parses a length typed by the user, accepting the user's decimal separator.
    static func parse(_ text: String) -> Float? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        return formatter.number(from: trimmed)?.floatValue ?? Float(trimmed)
    }
}
