//
//  AppleMusicAvailability.swift
//  MusicalCaneGame
//
//  Helpers for checking whether Apple Music is usable before interacting with
//  the user's music library (e.g. picking playlist songs or starting music mode).
//
//  NOTE: iOS provides no supported API to detect whether the Apple Music (Music)
//  app is installed — `canOpenURL("music://")` always reports Apple's own system
//  apps as present, even after they've been offloaded or deleted. As the closest
//  available signal we ask `SKCloudServiceController` for its capabilities: when
//  the Music services can't be reached the capability set comes back empty. This
//  is best-effort and must be verified on a real device (it does not work in the
//  Simulator).
//

import UIKit
import StoreKit

extension UIViewController {
    /// Best-effort check for whether Apple Music services are usable on this device.
    ///
    /// - Parameter completion: Called on the main thread with `true` when Apple
    ///   Music services appear available, `false` otherwise (which typically means
    ///   the Music app isn't installed or the user hasn't granted access).
    func checkAppleMusicAvailable(completion: @escaping (Bool) -> Void) {
        let requestCapabilities = {
            SKCloudServiceController().requestCapabilities { capabilities, error in
                DispatchQueue.main.async {
                    // An empty capability set (or an error) means the Apple Music
                    // services backing the Music app can't be reached.
                    completion(error == nil && !capabilities.isEmpty)
                }
            }
        }

        switch SKCloudServiceController.authorizationStatus() {
        case .authorized:
            requestCapabilities()
        case .notDetermined:
            SKCloudServiceController.requestAuthorization { status in
                if status == .authorized {
                    requestCapabilities()
                } else {
                    DispatchQueue.main.async { completion(false) }
                }
            }
        default:
            // denied or restricted
            DispatchQueue.main.async { completion(false) }
        }
    }

    /// Runs `onAvailable` when Apple Music services appear usable; otherwise
    /// presents an explanatory alert. See `checkAppleMusicAvailable(completion:)`
    /// for the caveats around detecting Apple Music availability.
    func ensureAppleMusicAvailable(onAvailable: @escaping () -> Void) {
        checkAppleMusicAvailable { [weak self] available in
            guard let self = self else { return }
            if available {
                onAvailable()
            } else {
                self.presentAppleMusicUnavailableAlert()
            }
        }
    }

    /// Presents the standard "Apple Music required" alert used across the app.
    ///
    /// This is often invoked right after another view controller (e.g. the media
    /// picker) failed to present or is being torn down. UIKit silently ignores a
    /// `present(_:)` call while the presenter is already presenting something or is
    /// mid-transition, so we first dismiss anything that is still on screen and
    /// present the alert from that controller's dismissal completion.
    func presentAppleMusicUnavailableAlert() {
        let showAlert = { [weak self] in
            guard let self = self else { return }
            let alert = UIAlertController(
                title: "Apple Music Required",
                message: "This feature needs the Apple Music app, but it doesn't appear to be available on this device. Please install Apple Music from the App Store (and make sure you're signed in), then try again.",
                preferredStyle: UIAlertControllerStyle.alert)
            alert.addAction(UIAlertAction(title: "OK", style: UIAlertActionStyle.default, handler: nil))
            self.present(alert, animated: true, completion: nil)
        }

        if let presented = presentedViewController {
            presented.dismiss(animated: false, completion: showAlert)
        } else {
            showAlert()
        }
    }
}
