//
//  LargeTextLayout.swift
//  MusicalCaneGame
//
//  Layout helpers so the game screens stay usable with large text sizes.
//

import UIKit

extension UIViewController {
    /// Moves a storyboard screen's main stack view into a vertical scroll view.
    ///
    /// The Music Mode and Sound Mode stacks are pinned only to the top of the
    /// screen, so with large text the bottom of the screen (including the sweep
    /// progress bars) ran off the screen with no way to reach it.
    func embedMainStackInScrollView(_ stack: UIStackView, topSpacing: CGFloat) {
        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        // Removing the stack also removes its storyboard constraints to `view`.
        stack.removeFromSuperview()
        view.addSubview(scrollView)
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.contentLayoutGuide.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: topSpacing),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
        ])
    }

    /// Lets the embedded sweep progress screen (`SensorManager`) grow its
    /// container taller than the storyboard's fixed height when its content
    /// needs more room (e.g. with large text), instead of squeezing it.
    func letEmbeddedSensorManagerGrow() {
        guard let child = childViewControllers.first(where: { $0 is SensorManager }),
              let childView = child.view,
              let container = childView.superview else { return }
        for constraint in container.constraints
        where constraint.firstItem === container && constraint.firstAttribute == .height
            && constraint.relation == .equal && constraint.secondItem == nil {
            // Keep the storyboard height as a minimum.
            constraint.isActive = false
            container.heightAnchor.constraint(greaterThanOrEqualToConstant: constraint.constant).isActive = true
        }
        childView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            childView.topAnchor.constraint(equalTo: container.topAnchor),
            childView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            childView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            childView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        ])
    }
}
