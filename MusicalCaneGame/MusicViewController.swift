//
//  MusicViewController.swift
//  MusicalCaneGame
//
//  Created by Anna Griffin on 10/5/18.
//  Copyright © 2018 occamlab. All rights reserved.
//

import UIKit
import CoreBluetooth
import AVFoundation
import MediaPlayer
import CoreLocation

let dongleSensorCBUUID = CBUUID(string: "2ea7")
let sensorFusionCharacteristicCBUUID = CBUUID(string: "2ea78970-7d44-44bb-b097-26183f402407")
let sweepNotificationKey = "cane.sweep.notification"



extension UIViewController {
    /// call on a parent VC with desired child as param
    func add(_ child: UIViewController) {
        /// add the child to the parent
        addChildViewController(child)
        /// add the view of the child to the view of the parent
        view.addSubview(child.view)
        /// notify the child that it was moved to a parent
        child.didMove(toParentViewController: self)
    }
    
    /// call on a child VC
    func remove() {
        // Just to be safe, we check that this view controller
        // is actually added to a parent before removing it.
        guard parent != nil else {
            return
        }
        /// notify the child that it’s about to be removed
        willMove(toParentViewController: nil)
        /// remove the child’s view from the parent’s
        view.removeFromSuperview()
        /// remove the child from its parent
        removeFromParentViewController()
    }
}


/// Shared wording and behaviour for the "Keep Music Playing For" setting: how
/// long music keeps playing after each good sweep before it pauses (SS-011).
/// Saved per profile; the Music Mode slider starts at the profile's value and
/// changes made there are not saved.
enum MusicPlayPeriod {
    static let defaultSeconds = 4.0
    static let minimumSeconds: Float = 1
    static let maximumSeconds: Float = 10
    /// Half-second steps keep the value easy to read and announce (SS-013).
    static let step: Float = 0.5
    static let title = "Keep Music Playing For"
    static let helpText = "After each good sweep, the music keeps playing this long. If the next good sweep doesn't come in time, the music pauses. Longer times are more forgiving."

    static func secondsText(_ seconds: Float) -> String {
        let number = SteppedAccessibleSlider.format(seconds)
        return seconds == 1 ? "\(number) second" : "\(number) seconds"
    }

    static func snapped(_ seconds: Float) -> Float {
        return min(max((seconds / step).rounded() * step, minimumSeconds), maximumSeconds)
    }

    static func configure(_ slider: SteppedAccessibleSlider) {
        slider.minimumValue = minimumSeconds
        slider.maximumValue = maximumSeconds
        slider.step = step
        slider.accessibilityLabel = "Keep music playing for"
        slider.accessibilityValueFormatter = { "\(secondsText($0)) after each good sweep" }
    }

    static func makeHelpLabel() -> UILabel {
        let help = UILabel()
        help.text = helpText
        help.font = UIFont.preferredFont(forTextStyle: .footnote)
        help.adjustsFontForContentSizeCategory = true
        help.textColor = .secondaryLabel
        help.numberOfLines = 0
        return help
    }
}

/**
  Music View Controller
  `DUPLICATED` means this also appears on the Sound View Controller
*/
class MusicViewController: UIViewController, UICollisionBehaviorDelegate {
    ///`DUPLICATED`
    var sensorDriver = SensorDriver.shared
    var witMotion = WITMotion.shared
    
    var musicPlayPeriod:Double!
    @IBOutlet weak var currentSongButton: UIButton!
    @IBAction func currentSongButtonPressed(_ sender: Any) {
        // Only Apple Music songs have somewhere to go; built-in songs live in the app.
        if musicSelection.needsAppleMusic {
            UIApplication.shared.open(URL(string: "music://")!)
        } else if case .otherApp = musicSelection {
            showOtherAppHelp()
        }
    }

    @objc func showOtherAppHelp() {
        OtherAppMusicHelpViewController.present(from: self)
    }

    /// Shows a Help button (and tap-for-help on the song button) when the
    /// profile plays music from another app.
    private func updateHelpAffordances() {
        if case .otherApp = musicSelection {
            let help = UIBarButtonItem(title: "Help", style: .plain, target: self, action: #selector(showOtherAppHelp))
            help.accessibilityLabel = "Help with music from another app"
            navigationItem.rightBarButtonItem = help
            currentSongButton.accessibilityHint = "Shows how to use music from another app."
        } else {
            navigationItem.rightBarButtonItem = nil
            currentSongButton.accessibilityHint = nil
        }
    }
    /// Plays the profile's music, whatever its source. Nil when no song is selected.
    var musicPlayer: CaneMusicPlayer?
    
    ///Declare db to load options `DUPLICATED`
    let dbInterface = DBInterface.shared
    ///`DUPLICATED`

    var stopImmediately: Bool = false
    var isWheelchairUser: Bool = false
    @IBOutlet weak var playPeriodText: UILabel!
    ///`DUPLICATED`
    @IBOutlet weak var playerName: UILabel!

    ///For Beacons `DUPLICATED`
    let synth = AVSpeechSynthesizer()

    var animator:UIDynamicAnimator!
    var gravity:UIGravityBehavior!
    var snap:UISnapBehavior!
    var previousTouchPoint:CGPoint!
    var viewDragging = false
    var viewPinned = false

    var offset:CGFloat = 100
    var isRecordingAudio = false

    ///Declare variables that are loaded from profile `DUPLICATED`
    var selectedProfile:String = "Default User"
    var selectedSongStr: String = "Select Music"
    //Other important variable(s) not explicitly loaded from db
    var musicSelection: MusicSelection = .none
    /// Number of the profile's songs that were actually found in the on-device
    /// music library. If this is 0 for an Apple Music selection, the songs can't
    /// be played (e.g. Apple Music isn't available on this device).
    var loadedSongItemCount = 0
    /**
      `DUPLICATED`
      Load a user profile into global memory using the global `selectedProfile`
    */
    func loadProfile(){
        let user_row = self.dbInterface.getRow(u_name: selectedProfile)
        playerName.text = selectedProfile
        isWheelchairUser = user_row![dbInterface.wheelchair_user]
        stopImmediately = user_row![dbInterface.stop_immediately]
        musicPlayPeriodSlider.setValue(MusicPlayPeriod.snapped(Float(user_row![dbInterface.music_play_period])), animated: false)
        updateMusicPlayPeriod()
        //Change Music Title
        musicPlayer?.stop()
        musicPlayer = nil
        loadedSongItemCount = 0
        musicSelection = user_row![self.dbInterface.music] != "Select Music"
            ? MusicSelection(musicID: user_row![self.dbInterface.music_id])
            : .none
        switch musicSelection {
        case .appleMusicLibrary(let persistentIDs):
            let player = AppleMusicLibraryPlayer(persistentIDs: persistentIDs)
            loadedSongItemCount = player.loadedItemCount
            musicPlayer = player
        case .builtIn(let id):
            if let song = BuiltInSongCatalog.shared.song(withID: id) {
                musicPlayer = BuiltInSongPlayer(song: song)
            }
        case .otherApp:
            musicPlayer = OtherAppMusicPlayer()
        case .none:
            break
        }
        if musicPlayer != nil {
            currentSongButton.isEnabled = true
            currentSongButton.setTitle(user_row![self.dbInterface.music], for: .normal)
        } else {
            currentSongButton.isEnabled = false
            currentSongButton.setTitle("Please select song on manage profiles screen", for: .normal)
        }
        updateHelpAffordances()
    }
    
    /// "Keep Music Playing For": starts at the profile's value each time the
    /// profile is loaded. Changes here last for this visit only (not saved).
    @IBOutlet weak var musicPlayPeriodSlider: SteppedAccessibleSlider!

    @IBAction func musicPlayPeriodSlider(_ sender: UISlider) {
        let snapped = MusicPlayPeriod.snapped(sender.value)
        if snapped != sender.value {
            sender.setValue(snapped, animated: false)
        }
        updateMusicPlayPeriod()
    }

    private func updateMusicPlayPeriod() {
        musicPlayPeriod = Double(musicPlayPeriodSlider.value)
        playPeriodText.text = MusicPlayPeriod.secondsText(musicPlayPeriodSlider.value)
    }

    private func configureMusicPlayPeriodSlider() {
        MusicPlayPeriod.configure(musicPlayPeriodSlider)
        // Explain the setting under the slider (SS-011).
        (musicPlayPeriodSlider.superview as? UIStackView)?.addArrangedSubview(MusicPlayPeriod.makeHelpLabel())
    }
    
    func readyToSweep() {
        activityIndicator.stopAnimating()
        setControlButtonLabel(isStop: true)
        UIApplication.shared.endIgnoringInteractionEvents()
        let synth = AVSpeechSynthesizer()
        let utterance = AVSpeechUtterance(string: "Start " + (isWheelchairUser ? "Moving" : "Sweeping"))
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = 0.5
        synth.speak(utterance)
    }
    
    @IBOutlet weak var controlButton: UIButton!
    var activityIndicator:UIActivityIndicatorView = UIActivityIndicatorView()
    //To start the session
    
    var startButtonPressed:Bool? = false
    
    /**
      This is a function that gets activated whenever the start/stop button is pressed
      It will give feedback when it is looking for a connection and when it found one
      It should connect and init the audio player when started
      It should stop the audio and disconnect when stopped
    */
    @IBAction func controlButton(_ sender: Any) {
        if controlButton.titleLabel?.text == "Start" {
            // Best-effort Apple Music availability pre-check; the alert is presented
            // by the helper when unavailable.
            if musicSelection.needsAppleMusic {
                ensureAppleMusicAvailable { [weak self] in
                    self?.startMusicMode()
                }
            } else {
                startMusicMode()
            }
        } else if controlButton.titleLabel?.text == "Stop" {
            SweepDataManager.shared.stopAndUploadData()
            NotificationCenter.default.post(name: Notification.Name(rawValue: connectionStatusChangeRequested), object: false)
        }
    }

    /// Runs the remaining start-up checks and begins a music-mode session. Only
    /// called once Apple Music has been confirmed available.
    private func startMusicMode() {
        if sensorDriver.connectedDevice == nil && witMotion.connectedDevice == nil {
            createAlert(title: "Error", message: "Please connect a sensor on the Manage Sensors page")
        } else if musicPlayer == nil {
            createAlert(title: "Error", message: "Please select song")
        } else if musicSelection.needsAppleMusic && loadedSongItemCount == 0 {
            // Guaranteed check: the profile has songs saved, but none could be found
            // in the on-device library — typically because Apple Music isn't installed.
            createAlert(title: "Apple Music Required", message: "The selected song couldn't be found on this device. Make sure the Apple Music app is installed and the song is available on this device, then try again.")
        } else {
            activityIndicator.center = self.view.center
            activityIndicator.hidesWhenStopped = true
            activityIndicator.activityIndicatorViewStyle = UIActivityIndicatorViewStyle.medium
            view.addSubview(activityIndicator)

            activityIndicator.startAnimating()
            UIApplication.shared.beginIgnoringInteractionEvents()

            let utterance = AVSpeechUtterance(string: "Starting")
            utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
            utterance.rate = 0.5
            synth.speak(utterance)
            NotificationCenter.default.post(name: Notification.Name(rawValue: connectionStatusChangeRequested), object: true)
            startButtonPressed = true // music mode has started
            playing = -1
            musicPlayer?.prepareForSession()
            SweepDataManager.shared.startDataCollection()
        }
    }
    
    private func setControlButtonLabel(isStop: Bool) {
        var config = controlButton.configuration

        var attrs = AttributeContainer()
        attrs.font = UIFont.preferredFont(forTextStyle: .title1)
        config?.attributedTitle = AttributedString(isStop ? "Stop" : "Start", attributes: attrs)
        controlButton.configuration = config
        controlButton.accessibilityLabel = isStop ? "Stop" : "Start"
    }

    func createAlert (title:String, message:String) {
        let alert = UIAlertController(title:title, message:message, preferredStyle: UIAlertControllerStyle.alert)
        alert.addAction(UIAlertAction(title: "OK", style: UIAlertActionStyle.default, handler: { (action) in alert.dismiss(animated: true, completion: nil)}))

        self.present(alert, animated: true, completion: nil)
    }
    //Variable Declaration
    let sweep = Notification.Name(rawValue: sweepNotificationKey)
    let updateProgKey = Notification.Name(rawValue: updateProgressNotificationKey)

    /**
    When the sview is loaded function will (in order)
    1.Call the super view
    2. Create the side menu
    3. Choose which user profile is being used via default settings
    4. Load the profile preference
    5. Dynamically change the progress bars according to preferences
    6. Register functions for calls from other files (create observers)
    7. Handle Beacon stuff
    */
    override func viewDidLoad() {
        super.viewDidLoad()
        configureMusicPlayPeriodSlider()
        selectedProfile = DBInterface.shared.currentProfile
        loadProfile()
        animator = UIDynamicAnimator(referenceView: self.view)
        gravity = UIGravityBehavior()

        animator.addBehavior(gravity)
        gravity.magnitude = 4
        
        NotificationCenter.default.addObserver(self, selector: #selector(self.handleChangeInAudioRecording(notification:)), name: NSNotification.Name(rawValue: "handleChangeInAudioRecording"), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(self.nowPlayingItemChanged(notification:)), name: NSNotification.Name.MPMusicPlayerControllerNowPlayingItemDidChange, object: nil)
        MPMusicPlayerController.systemMusicPlayer.beginGeneratingPlaybackNotifications()
    }
    
    @objc func handleChangeInAudioRecording(notification: NSNotification) {
        if let audioRecordingNewStatus = notification.object as? Bool {
            isRecordingAudio = audioRecordingNewStatus
            if isRecordingAudio {
                // stop the music!!
                stopPlaying()
            }
        }
    }
    
    @objc func nowPlayingItemChanged(notification: NSNotification) {
        if let player = musicPlayer as? AppleMusicLibraryPlayer {
            currentSongButton.setTitle(player.nowPlayingTitle, for: .normal)
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        createObservers()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Explain the feature the first time it's used on this device.
        if case .otherApp = musicSelection,
           OtherAppMusicHelpViewController.shouldShowAutomatically,
           presentedViewController == nil {
            showOtherAppHelp()
        }
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        NotificationCenter.default.removeObserver(self)
    }

    func createObservers() {
        NotificationCenter.default.addObserver(self, selector: #selector(MusicViewController.processSweeps (notification:)), name: sweep, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(MusicViewController.processConnectionStatusChangeCompleted(notification:)), name: NSNotification.Name(rawValue: connectionStatusChangeCompleted), object: nil)
    }
    
    @objc func processConnectionStatusChangeCompleted(notification: NSNotification) {
        let connected = notification.object as! Bool
        if connected {
            readyToSweep()
        } else {
            startButtonPressed = false
            // stop and queue it up for next time
            musicPlayer?.stop()
            // TODO: change the playback to the default once it is done speaking?
            let utterance = AVSpeechUtterance(string: "Finished")
            utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
            utterance.rate = 0.5
            synth.speak(utterance)
            setControlButtonLabel(isStop: false)
        }
    }

    var lastGoodSweepTime = Date()
    var sweepTime:Float = 2.0

    var playing = -1
    var shouldPlay = -1

    var stopMusicTimer:Timer?
    /**
      This function is called when the user switched cane movement directions.
      If the sweep is long enough it will start or continue the music, otherwise
      it will stop the music
      Parameter notification: Passed in container that has the length of the sweep
    */
    @objc func processSweeps(notification: NSNotification) {
        if (!startButtonPressed!){ return}
        let sweepType = (notification.object as? SweepNotification ?? .valid)
        // if we've turned around and we want to play music
        if sweepType == .shepherd {
            // always stop on shepherd's pose (regardless of other settings)
            stopPlaying()
        } else if sweepType == .valid && !isRecordingAudio {
            // we should play music
            shouldPlay = 1
            // todo: why is this not enabled? create a new timer in case a sweep takes too long?
            stopMusicTimer?.invalidate()
            stopMusicTimer = Timer.scheduledTimer(timeInterval: TimeInterval(musicPlayPeriod), target: self, selector: #selector(stopPlaying), userInfo: nil, repeats: false)
            // music has stopped but we want to restart it?
            lastGoodSweepTime = Date()
            if playing != shouldPlay {
                musicPlayer?.play()
                playing = 1
            }
        } else if -lastGoodSweepTime.timeIntervalSinceNow > musicPlayPeriod || stopImmediately {
            stopPlaying()
        }
    }

    /// Stops music from playing if necessary
    @objc func stopPlaying() {
        shouldPlay = -1
        if playing >= 0 {
            musicPlayer?.pause()
            playing = -1
        }
    }
}
