//
//  SoundViewController.swift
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

/**
  You can't adjust the multiplier for a constraint so this reloads the constraint
*/
extension NSLayoutConstraint {
    func constraintWithMultiplier(_ multiplier: CGFloat) -> NSLayoutConstraint {
        return NSLayoutConstraint(item: self.firstItem, attribute: self.firstAttribute, relatedBy: self.relation, toItem: self.secondItem, attribute: self.secondAttribute, multiplier: multiplier, constant: self.constant)
    }
}
/**
  Sound View Controller
  `DUPLICATED` means this also appears on the Music View Controller
*/
class SoundViewController: UIViewController, UICollisionBehaviorDelegate {
    ///`DUPLICATED`
    var sensorDriver = SensorDriver.shared
    var witMotionDriver = WITMotion.shared

    let synth = AVSpeechSynthesizer()

    ///Declare db to load options `DUPLICATED`
    let dbInterface = DBInterface.shared
    ///Helpful dictionary to find path from beep string
    /// Beep names that were changed, mapped old name -> new name. Profiles
    /// saved with an old name are updated when the database opens.
    /// "Begin Record"/"End Record" sounded like a recording feature (SS-004);
    /// "Rising Chime"/"Falling Chime" are placeholders until APH's design team
    /// (Dot 6) provides final names. To rename again, add old -> new entries
    /// here (keeping the earlier ones) and update the names below.
    static let renamedBeeps = ["Begin Record": "Rising Chime",
                               "End Record": "Falling Chime"]

    static var getBeepPath = ["Begin": "/System/Library/Audio/UISounds/jbl_begin.caf",
                            "Rising Chime": "/System/Library/Audio/UISounds/begin_record.caf",
                            "Falling Chime": "/System/Library/Audio/UISounds/end_record.caf",
                            "Calypso": "/System/Library/Audio/UISounds/New/Calypso.caf",
                            "Congestion": "/System/Library/Audio/UISounds/ct-congestion.caf",
                            "General Beep": "/System/Library/Audio/UISounds/SIMToolkitGeneralBeep.caf",
                            "Positive Beep": "/System/Library/Audio/UISounds/SIMToolkitPositiveACK.caf",
                            "Negative Beep": "/System/Library/Audio/UISounds/SIMToolkitNegativeACK.caf",
                            "Keytone": "/System/Library/Audio/UISounds/ct-keytone2.caf",
                            "Received": "/System/Library/Audio/UISounds/sms-received5.caf",
                            "Tink": "/System/Library/Audio/UISounds/Tink.caf",
                            "Tock": "/System/Library/Audio/UISounds/Tock.caf",
                            "Tiptoes": "/System/Library/Audio/UISounds/New/Tiptoes.caf",
                            "Tweet": "/System/Library/Audio/UISounds/tweet_sent.caf"]
    
    ///`DUPLICATED`
    @IBOutlet weak var playerName: UILabel!
    ///`DUPLICATED` Progress bar
    var isRecordingAudio = false
    
    @IBOutlet weak var controlButton: UIButton!
    
    @objc func handleChangeInAudioRecording(notification: NSNotification) {
        if let audioRecordingNewStatus = notification.object as? Bool {
            isRecordingAudio = audioRecordingNewStatus
            // nothing to do additionally right now
        }
    }

    var animator:UIDynamicAnimator!
    var gravity:UIGravityBehavior!
    var snap:UISnapBehavior!
    var previousTouchPoint:CGPoint!
    var viewDragging = false
    var viewPinned = false

    var offset:CGFloat = 100
    var knownBeaconMinorsStrings:[String] = []
    //----------------------------
    ///Declare variables that are loaded from profile
    var selectedProfile:String = "Default User"
    var selectedBeepStr: String = "Select Beep"
    var isWheelchairUser: Bool = false

    //Other important variable(s) not explicitly loaded from db
    var selectedBeepNoisePath: String?
    var beepPlayer: AVAudioPlayer?

    /**
      Load a user profile into global memory using the global `selectedProfile`
    */
    func loadProfile(){
        let user_row = self.dbInterface.getRow(u_name: selectedProfile)
        playerName.text = selectedProfile
        isWheelchairUser = user_row![dbInterface.wheelchair_user]
        //Get beep noise
        selectedBeepStr = String(user_row![self.dbInterface.beep_noise])
        if(selectedBeepStr != "Select Beep"){
            try? AVAudioSession.sharedInstance().setCategory(AVAudioSessionCategoryPlayback)
            // The beeps are iOS system sounds. If one can't be loaded (unknown
            // name, or the file isn't there, as in the Simulator), leave beeps
            // off instead of crashing; Start then explains the problem.
            beepPlayer = nil
            selectedBeepNoisePath = nil
            if let path = SoundViewController.getBeepPath[selectedBeepStr] {
                do {
                    let player = try AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
                    player.prepareToPlay()
                    beepPlayer = player
                    selectedBeepNoisePath = path
                } catch {
                    print("Could not load beep \(selectedBeepStr) at \(path): \(error)")
                }
            } else {
                print("Unknown beep noise: \(selectedBeepStr)")
            }
        }
    }

    var activityIndicator:UIActivityIndicatorView = UIActivityIndicatorView()

    var startButtonPressed:Bool?
    var speakSweeps:Bool = true
    
    /**
      This is a function that gets activated whenever the start/stop button is pressed
      It will give feedback when it is looking for a connection and when it found one
      It should connect and init the audio player when started
      It should eset number beeps, stop the audio and disconnect when stopped
    */
    @IBAction func controlButtonPressed(_ sender: Any) {
        if controlButton.titleLabel?.text == "Start" {
            if sensorDriver.connectedDevice == nil && witMotionDriver.connectedDevice == nil {
                createAlert(title: "Error", message: "Please connect a sensor on the Manage Sensors page")
            }
            else if selectedBeepNoisePath != nil || speakSweeps {
                activityIndicator.center = self.view.center
                activityIndicator.hidesWhenStopped = true
                activityIndicator.activityIndicatorViewStyle = UIActivityIndicatorViewStyle.gray
                view.addSubview(activityIndicator)

                activityIndicator.startAnimating()
                UIApplication.shared.beginIgnoringInteractionEvents()

                let utterance = AVSpeechUtterance(string: "Starting")
                utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
                utterance.rate = 0.5
                synth.speak(utterance)
                NotificationCenter.default.post(name: Notification.Name(rawValue: connectionStatusChangeRequested), object: true)
                // temp true for sound mode
                startButtonPressed = true
                
                SweepDataManager.shared.startDataCollection()
            } else{
                createAlert(title: "Error", message: "The beep noise for this profile couldn't be loaded. Choose a different beep noise on the Manage Profiles screen.")
            }
        } else if controlButton.titleLabel?.text == "Stop" {
            numSweeps = 0
            NotificationCenter.default.post(name: Notification.Name(rawValue: connectionStatusChangeRequested), object: false)
            SweepDataManager.shared.stopAndUploadData()
        }
    }

    func createAlert (title:String, message:String) {
        let alert = UIAlertController(title:title, message:message, preferredStyle: UIAlertControllerStyle.alert)
        alert.addAction(UIAlertAction(title: "OK", style: UIAlertActionStyle.default, handler: { (action) in alert.dismiss(animated: true, completion: nil)}))

        self.present(alert, animated: true, completion: nil)
    }

    let sweep = Notification.Name(rawValue: sweepNotificationKey)
    let updateProgKey = Notification.Name(rawValue: updateProgressNotificationKey)

    var numSweeps:Int = 0

    @IBAction func segmentedControl(_ sender: UISegmentedControl) {
        self.viewContainer.bringSubview(toFront: views[sender.selectedSegmentIndex])
        if sender.selectedSegmentIndex == 1 {
            speakSweeps = false
        } else {
            speakSweeps = true
        }
    }

    @IBOutlet weak var viewContainer: UIView!
    var views: [UIView]!

    /**
    When the sview is loaded function will (in order)
    1.Call the super view
    2. Create the side menu
    3. Choose which user profile is being used via default settings
    4. Load the profile preference
    5. Dynamically change the progress bars according to preferences
    6. Register functions for calls from other files (create observers)
    7. Handle Beacon stuff
    8. Center the text in the dynamic view
    */
    override func viewDidLoad() {
        super.viewDidLoad()
        // Let the screen scroll and the progress bars grow with large text.
        if let stack = view.subviews.first(where: { $0 is UIStackView }) as? UIStackView {
            embedMainStackInScrollView(stack, topSpacing: 15)
        }
        letEmbeddedSensorManagerGrow()
        //Load the options from the database
        loadProfile()
        numSweeps = 0

        animator = UIDynamicAnimator(referenceView: self.view)
        gravity = UIGravityBehavior()

        animator.addBehavior(gravity)
        gravity.magnitude = 4
        //-----------------
        //We define a list of potential views for the center view container and put them in a list
        //We can then index in this list to bring the desired text to the front and display it
        views = [UIView]()
        let mvc = MusicSegmentViewController()
        let svc = BeepSegmentViewController()

        views.append(mvc.view)
        views.append(svc.view)
        for v in views {
            // make sure we comply with dark mode
            if #available(iOS 13.0, *) {
                v.backgroundColor = .systemBackground
            }
            viewContainer.addSubview(v)
        }
        viewContainer.bringSubview(toFront: views[0])
        //Make sure titles are centered and populated
        svc.beepNameLabel.text = selectedBeepStr
        svc.beepNameLabel.centerXAnchor.constraint(equalTo: viewContainer.centerXAnchor).isActive = true
        svc.beepNameLabel.centerYAnchor.constraint(equalTo: viewContainer.centerYAnchor).isActive = true
        
        NotificationCenter.default.addObserver(self, selector: #selector(self.handleChangeInAudioRecording(notification:)), name: NSNotification.Name(rawValue: "handleChangeInAudioRecording"), object: nil)

    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        createObservers()
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        // TODO: this screws stuff up on smaller phones, and possibly older OSes (since the popover is presented differently)
        // it can be called even when the Beacons are being configured
        super.viewWillDisappear(animated)
        NotificationCenter.default.removeObserver(self)
    }
    
    func createObservers() {
        NotificationCenter.default.addObserver(self, selector: #selector(SoundViewController.processSweeps (notification:)), name: sweep, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(SoundViewController.processConnectionStatusChangeCompleted(notification:)), name: NSNotification.Name(rawValue: connectionStatusChangeCompleted), object: nil)
    }

    
    @objc func processConnectionStatusChangeCompleted(notification: NSNotification) {
        let connected = notification.object as! Bool
        if connected {
            readyToSweep()
        } else {
            startButtonPressed = false

            let utterance = AVSpeechUtterance(string: "Finished")
            utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
            utterance.rate = 0.5
            synth.speak(utterance)
            setControlButtonLabel(isStop: false)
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
    
    func readyToSweep() {
        activityIndicator.stopAnimating()
        setControlButtonLabel(isStop: true)
        UIApplication.shared.endIgnoringInteractionEvents()
        let utterance = AVSpeechUtterance(string: "Start " + (isWheelchairUser ? "Moving" : "Sweeping"))
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = 0.5
        synth.speak(utterance)
    }
    /**
      This function is called when the user switched cane movement directions.
    If the sweep is long enough it will beep or speak the count (depending on the mode)
    Parameter notification: Passed in container that has the length of the sweep
    */
    @objc func processSweeps(notification: NSNotification) {
        let sweepType = notification.object as? SweepNotification
        if !isRecordingAudio, sweepType == .valid && startButtonPressed == true {

            numSweeps += 1

            if speakSweeps {
                //We are saying the number rather than playing a noise
                let string = String(numSweeps)
                let utterance = AVSpeechUtterance(string: string)
                utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
                utterance.rate = 0.8
                synth.stopSpeaking(at: .immediate)
                synth.speak(utterance)
            } else {
                // beep mode
                beepPlayer?.play()
            }
        }
    }
}

extension Double {
    func roundTo(places:Int) -> Double {
        let divisor = pow(10.0, Double(places))
        return (self*divisor).rounded() / divisor
    }
}
