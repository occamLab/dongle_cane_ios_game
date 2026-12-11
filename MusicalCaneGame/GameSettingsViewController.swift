/**
//  GameSettingsViewController.swift
//  MusicalCaneGame
//
//  Created by Anna Griffin on 10/5/18.
//  Copyright © 2018 occamlab. All rights reserved.
*/

import UIKit
import CoreBluetooth
import AVFoundation
import MediaPlayer

/**
Add sample doc for GameSetitngs
*/
class GameSettingsViewController: UIViewController {
    @IBOutlet weak var giveHapticToggle: UISwitch!
    
    @IBOutlet weak var wheelChairUserLabel: UILabel!
    // TODO: delete this
    @IBOutlet weak var giveHapticLabel: UILabel!
    @IBOutlet weak var stopImmediately: UISwitch!
    var stopImmediatelyValue = false
    var giveHapticValue = false
    /// "Keep Music Playing For" (built in code; see `addMusicPlayPeriodControls`).
    let musicPlayPeriodSlider = SteppedAccessibleSlider()
    let musicPlayPeriodTitleLabel = UILabel()
    let musicPlayPeriodValueLabel = UILabel()
    var musicPlayPeriodValue = MusicPlayPeriod.defaultSeconds

    @IBOutlet weak var newProfileButton: UIButton!
    var selectedProfile: String = "Default User"
    /// Profile pop-up button
    @IBOutlet weak var profileButton: UIButton!
    var pickerProfiles: [String] = [String]()
    /// Music Track Picker
    @IBOutlet weak var musicTrackPicker: UIButton!
    @IBOutlet weak var selectMusicText: UILabel!
    var selectedMusicTrack: String?
    var selectedSongTitle: String?
    var beepPlayer: AVAudioPlayer!
    var selectedSong: MPMediaItemCollection?
    let myMediaPlayer = MPMusicPlayerApplicationController.applicationQueuePlayer
    var mySong: [UInt64]?
    /// Set when a built-in song is chosen instead of Apple Music library songs.
    var builtInSongID: String?
    /// Set when music will come from another app (Tidal, Spotify…).
    var useOtherApp = false
    ///Beep Noise Declaration
    @IBOutlet weak var beepNoiseButton: UIButton!
    @IBOutlet weak var selectBeepNoiseText: UILabel!
    let beepNoises = ["Begin", "Rising Chime", "Falling Chime", "Calypso", "Congestion", "General Beep",                  "Positive Beep", "Negative Beep", "Keytone", "Received", "Tink", "Tock", "Tiptoes", "Tweet"]
    let beepNoiseCodes = [1110, 1113, 1114, 1022, 1071, 1052, 1054, 1053, 1075, 1013, 1103, 1104, 1034, 1016]
    var selectedBeepNoise: String?

    var beepCountValue: Int?
    ///Cane Legnth
    @IBOutlet weak var caneLengthSlider: UISlider!
    /// Numeric entry for the cane length, kept in sync with the slider.
    @IBOutlet weak var caneLengthField: UITextField!
    @IBOutlet weak var caneLengthText: UILabel!
    var caneLengthValue: Float?
    ///Sweep Range
    @IBOutlet weak var sweepRangeSlider: UISlider!
    /// Numeric entry for the sweep range, kept in sync with the slider.
    @IBOutlet weak var sweepRangeField: UITextField!
    @IBOutlet weak var sweepRangeText: UILabel!
    var sweepRangeValue: Float?

    // skill level/ sweep tolerance
    @IBOutlet weak var skillLevelLabel: UILabel!
    @IBOutlet weak var skillLevelButton: UIButton!
    let sweepTolerancePickerData = ["Level 1", "Level 2", "Level 3", "Level 4", "Level 5"]
    let skillLevelSweepToTolerance = ["Level 1": 15, "Level 2": 9, "Level 3": 6, "Level 4": 4, "Level 5": 2]
    let sweepToleranceToSkillLevel = [15: "Level 1", 9: "Level 2", 6: "Level 3", 4: "Level 4", 2: "Level 5"]
    var sweepToleranceValue = 15
    
    //Save button
    @IBOutlet weak var editSaveButton: UIButton!
    var isEdit:Bool = true
    ///Database of user information
    var dbInterface = DBInterface.shared

    @IBOutlet weak var scrollView: UIScrollView!
    
    
    @IBOutlet weak var contentView: UIView!
    
    /**
        This function runs when the user selects the `Create Profile` option.
        It will
        1. Open an alert to request the name of the profile
        2. When a name is entered, save the name with default settings in the database
        3. Reset the loaded name and options to the newly entered name
        4. Reload the pickerview to update the name and options

        - Parameter sender: The UI button itself
    */
    @IBAction func newProfilePressed(_ sender: UIButton) {
        let alert = UIAlertController(title:"New Profile",message:"Enter a Profile Name",preferredStyle: .alert)
        alert.addTextField{
            (textField) in textField.text = ""
            textField.toolTip = "Profile Name"
        }

        alert.addAction(UIAlertAction(title: "OK",style: .default, handler: {[weak alert] (_) in let textField = alert?.textFields![0]

            self.dbInterface.insertRow(u_name: textField!.text!, u_sweep_width: 30.0, u_cane_length: 40.0, u_music: "Select Music", u_beep_noise: "Rising Chime", u_music_id: "", u_sweep_tolerance: 15, u_wheelchair_user: false, u_stop_immediately: false, u_give_haptic: false)

            self.pickerProfiles = self.dbInterface.getAllUserNames()
            UserDefaults.standard.set(textField!.text!, forKey: "currentProfile")
            self.selectedProfile = textField!.text!
            self.loadOptions()
        }))
        self.present(alert, animated: true, completion: nil)
    }

    /// The music choice to save in the profile.
    var currentMusicSelection: MusicSelection {
        if useOtherApp {
            return .otherApp
        }
        if let id = builtInSongID {
            return .builtIn(id: id)
        }
        if let ids = mySong, !ids.isEmpty {
            return .appleMusicLibrary(persistentIDs: ids)
        }
        return .none
    }

    /**
        This function runs when the user elects to change the song.

        - Parameter sender: The UI button itself
    */
    @IBAction func chooseMusictrack(_ sender: Any) {
        let builtInSongs = BuiltInSongCatalog.shared.songs
        let sheet = UIAlertController(title: "Choose Music",
                                      message: "Built-in songs work without Apple Music. To use Tidal, Spotify or another app, choose \"\(MusicSelection.otherAppTitle)\" and start your music in that app before pressing Start.",
                                      preferredStyle: .actionSheet)
        for song in builtInSongs {
            let isSelected = builtInSongID == song.id
            let action = UIAlertAction(title: isSelected ? "\(song.title) ✓" : song.title, style: .default) { [weak self] _ in
                self?.selectBuiltInSong(song)
            }
            if isSelected {
                action.accessibilityLabel = "\(song.title), selected"
            }
            sheet.addAction(action)
        }
        sheet.addAction(UIAlertAction(title: "Choose from Apple Music Library…", style: .default) { [weak self] _ in
            self?.chooseAppleMusicTrack()
        })
        let otherAppSelected = useOtherApp
        let otherApp = UIAlertAction(title: otherAppSelected ? "\(MusicSelection.otherAppTitle) ✓" : MusicSelection.otherAppTitle, style: .default) { [weak self] _ in
            self?.selectOtherApp()
        }
        if otherAppSelected {
            otherApp.accessibilityLabel = "\(MusicSelection.otherAppTitle), selected"
        }
        sheet.addAction(otherApp)
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = musicTrackPicker
            popover.sourceRect = musicTrackPicker.bounds
        }
        present(sheet, animated: true, completion: nil)
    }

    func chooseAppleMusicTrack() {
        ensureAppleMusicAvailable { [weak self] in
            self?.presentMusicPicker()
        }
    }

    func selectOtherApp() {
        useOtherApp = true
        builtInSongID = nil
        mySong = nil
        selectedSong = nil
        selectedSongTitle = MusicSelection.otherAppTitle
        musicTrackPicker.setTitle(selectedSongTitle, for: .normal)
    }

    func selectBuiltInSong(_ song: BuiltInSong) {
        useOtherApp = false
        builtInSongID = song.id
        mySong = nil
        selectedSong = nil
        selectedSongTitle = song.title
        musicTrackPicker.setTitle(song.title, for: .normal)
    }

    func presentMusicPicker() {
        let picker = MPMediaPickerController(mediaTypes: .music)
        picker.allowsPickingMultipleItems = true
        picker.delegate = self

        present(picker, animated: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self, weak picker] in
            guard let self, let picker else { return }

            // If the picker is still the presented controller, it came up fine.
            guard self.presentedViewController !== picker else { return }
            picker.dismiss(animated: true)
            self.presentAppleMusicUnavailableAlert()
        }
    }

    /**
        This function runs when the user changes the sweep range slider. It will
        change the text on the screen and global variables to reflect the new value.

        - Parameter sender: The UI Slider itself
    */
    @IBAction func sweepRangeChanged(_ sender: UISlider) {
        sweepRangeValue = Float(sender.value)
        sweepRangeField.text = SteppedAccessibleSlider.format(sender.value)
    }
    /**
        This function runs when the user changes the can length slider. It will
        change the text on the screen and global variables to reflect the new value.

        - Parameter sender: The UI Slider itself
    */
    @IBAction func caneLengthChanged(_ sender: UISlider) {
        caneLengthValue = Float(sender.value)
        caneLengthField.text = SteppedAccessibleSlider.format(sender.value)
    }

    /**
        Runs when the user finishes typing in a length field. Applies the typed
        value to the matching slider, limited to the slider's range (SS-014).
    */
    @objc func lengthFieldEditingDidEnd(_ field: UITextField) {
        let isCane = field === caneLengthField
        let slider: UISlider = isCane ? caneLengthSlider : sweepRangeSlider
        guard let typed = SteppedAccessibleSlider.parse(field.text ?? "") else {
            // Not a number: put back the current value.
            field.text = SteppedAccessibleSlider.format(slider.value)
            return
        }
        let clamped = min(max(typed, slider.minimumValue), slider.maximumValue)
        slider.setValue(clamped, animated: false)
        slider.sendActions(for: .valueChanged)
        if clamped != typed {
            let name = isCane ? "Cane length" : "Sweep range"
            let message = "\(name) must be between \(SteppedAccessibleSlider.format(slider.minimumValue)) and \(SteppedAccessibleSlider.format(slider.maximumValue)) inches. Set to \(SteppedAccessibleSlider.format(clamped)) inches."
            UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message)
        }
    }

    @IBAction func stopImmediatelyStatusChanged(_ sender: UISwitch) {
        stopImmediatelyValue = sender.isOn
    }

    @IBAction func giveHapticsStatusChanged(_ sender: UISwitch) {
        giveHapticValue = sender.isOn
    }
    
    /**
        This function will disable and grey out all the user options on the screen

        - Parameter b: boolean whether or not to enable the options
    */
    func changeOptions(b:Bool){
        musicTrackPicker.isEnabled = b
        beepNoiseButton.isEnabled = b
        caneLengthSlider.isEnabled = b
        caneLengthField.isEnabled = b
        sweepRangeSlider.isEnabled = b
        sweepRangeField.isEnabled = b
        // Disabled text fields don't grey out on their own.
        caneLengthField.textColor = b ? .label : .secondaryLabel
        sweepRangeField.textColor = b ? .label : .secondaryLabel
        skillLevelButton.isEnabled = b
        skillLevelLabel.isEnabled = b
        wheelChairUserLabel.isEnabled = b
        giveHapticLabel.isEnabled = b
        stopImmediately.isEnabled = b
        musicPlayPeriodSlider.isEnabled = b
        musicPlayPeriodTitleLabel.isEnabled = b
        musicPlayPeriodValueLabel.isEnabled = b
        giveHapticToggle.isEnabled = b
        

        caneLengthText.isEnabled = b
        sweepRangeText.isEnabled = b
        selectBeepNoiseText.isEnabled = b
        selectMusicText.isEnabled = b
    }

    /**
        This function will use the global variable `selectedProfile` to load a relevant settings for the selected user and update the UI
    */
    func loadOptions(){
        let user_row = self.dbInterface.getRow(u_name: selectedProfile)

        //Change beep noise
        selectedBeepNoise = String(user_row![self.dbInterface.beep_noise])

        //Change Music Title
        selectedSongTitle = String(user_row![self.dbInterface.music])
        switch MusicSelection(musicID: user_row![self.dbInterface.music_id]) {
        case .builtIn(let id):
            builtInSongID = id
            mySong = nil
            useOtherApp = false
        case .appleMusicLibrary(let persistentIDs):
            builtInSongID = nil
            mySong = persistentIDs
            useOtherApp = false
        case .otherApp:
            builtInSongID = nil
            mySong = nil
            useOtherApp = true
        case .none:
            builtInSongID = nil
            mySong = nil
            useOtherApp = false
        }
        musicTrackPicker.setTitle(selectedSongTitle, for: .normal)

        //For the sliders
        sweepRangeValue = Float(user_row![self.dbInterface.sweep_width])
        sweepRangeSlider.setValue(sweepRangeValue!, animated: false)
        sweepRangeField.text = SteppedAccessibleSlider.format(sweepRangeSlider.value)
        caneLengthValue = Float(user_row![self.dbInterface.cane_length])
        caneLengthSlider.setValue(caneLengthValue!, animated: false)
        caneLengthField.text = SteppedAccessibleSlider.format(caneLengthSlider.value)
        
        // User skill level
        sweepToleranceValue = Int(user_row![self.dbInterface.sweep_tolerance])
        if sweepToleranceToSkillLevel[sweepToleranceValue] == nil {
            sweepToleranceValue = skillLevelSweepToTolerance["Level 1"]!
        }
        stopImmediately.isOn = user_row![self.dbInterface.stop_immediately] == true
        musicPlayPeriodValue = Double(MusicPlayPeriod.snapped(Float(user_row![self.dbInterface.music_play_period])))
        musicPlayPeriodSlider.setValue(Float(musicPlayPeriodValue), animated: false)
        musicPlayPeriodValueLabel.text = MusicPlayPeriod.secondsText(Float(musicPlayPeriodValue))
        stopImmediatelyValue = stopImmediately.isOn
        giveHapticToggle.isOn = user_row![self.dbInterface.give_haptic] == true
        giveHapticValue = giveHapticToggle.isOn

        updatePopUpButtons()
    }

    /**
        Rebuilds the profile, beep noise, and skill level pop-up menus so they show
        the current choices. These are real buttons rather than text fields with a
        picker, so VoiceOver announces them as pop-up buttons (SS-009).
    */
    func updatePopUpButtons() {
        configurePopUpButton(profileButton, name: "Profile", options: pickerProfiles, selected: selectedProfile) { [weak self] profile in
            guard let self = self else { return }
            UserDefaults.standard.set(profile, forKey: "currentProfile")
            self.selectedProfile = profile
            self.loadOptions()
        }
        configurePopUpButton(beepNoiseButton, name: "Beep noise", options: beepNoises, selected: selectedBeepNoise) { [weak self] noise in
            guard let self = self else { return }
            self.selectedBeepNoise = noise
            // Play the beep so the user can hear what they picked.
            if let path = SoundViewController.getBeepPath[noise] {
                self.beepPlayer = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
                self.beepPlayer?.play()
            }
        }
        configurePopUpButton(skillLevelButton, name: "Skill level", options: sweepTolerancePickerData, selected: sweepToleranceToSkillLevel[sweepToleranceValue]) { [weak self] level in
            guard let self = self, let tolerance = self.skillLevelSweepToTolerance[level] else { return }
            self.sweepToleranceValue = tolerance
        }
    }

    private func configurePopUpButton(_ button: UIButton, name: String, options: [String], selected: String?, onSelect: @escaping (String) -> Void) {
        let actions = options.map { option in
            UIAction(title: option, state: option == selected ? .on : .off) { [weak button] _ in
                button?.accessibilityValue = option
                onSelect(option)
            }
        }
        button.menu = UIMenu(title: name, children: actions)
        button.showsMenuAsPrimaryAction = true
        // Makes this a pop-up button: the title shows the chosen option.
        button.changesSelectionAsPrimaryAction = true
        button.accessibilityLabel = name
        button.accessibilityValue = selected ?? options.first
    }

    /**
        This function runs when the user selects the edit/save button.
        - If the button current says edit, it will ungrey and enable all the options
        - If the button says save, it will grey the boxes and save their current value in the database

        - Parameter sender: The UI button itself
    */
    @IBAction func touchEditSave(_ sender: UIButton) {
        // Commit a length that is still being typed before saving.
        view.endEditing(true)
        if(isEdit){
            //We enable the user to change values
            sender.setTitle("Save", for: .normal)
            isEdit = false
        }else{
            //We save the values the user changed
            sender.setTitle("Edit", for: .normal)
            // TODO once we have the name picker working, put it in here
            dbInterface.updateRow(u_name: selectedProfile, u_sweep_width: Double(sweepRangeValue!), u_cane_length: Double(caneLengthValue!),
                u_music: selectedSongTitle!,
                u_beep_noise: selectedBeepNoise!,
                u_music_id: currentMusicSelection.musicID,
                u_sweep_tolerance: Double(sweepToleranceValue),
                u_wheelchair_user: false,
                u_stop_immediately: stopImmediatelyValue,
                u_give_haptic: giveHapticValue,
                u_music_play_period: musicPlayPeriodValue)
            isEdit = true
        }
        changeOptions(b:!isEdit)
    }

    /**
        This function runs when the the view loads (duh).
        It will
        1. Load the superview
        2. Load the side menu
        3. Populate the potential profiles
        4. Populate the beeps
        5. Disable the current options
        6. Load the current user and their options

        - Parameter sender: The UI Slider itself
    */
    override func viewDidLoad() {
        super.viewDidLoad()
        //Declare Sweep Range

        //Populate Picker
        pickerProfiles = self.dbInterface.getAllUserNames()
        print(pickerProfiles)
        sweepRangeSlider.accessibilityLabel = "sweep range"
        caneLengthSlider.accessibilityLabel = "cane length"
        configureLengthField(caneLengthField, name: "Cane length")
        configureLengthField(sweepRangeField, name: "Sweep range")
        // The pop-up buttons and length fields carry their own names for
        // VoiceOver, so skip the labels in front of them.
        selectBeepNoiseText.isAccessibilityElement = false
        skillLevelLabel.isAccessibilityElement = false
        createToolbar()
        addMusicPlayPeriodControls()
        changeOptions(b:!isEdit)
        selectedProfile = DBInterface.shared.currentProfile
        loadOptions()
    }

    /// Adds the "Keep Music Playing For" setting just above "Stop music on bad
    /// sweep", since the two settings work together.
    func addMusicPlayPeriodControls() {
        guard let stopRow = stopImmediately.superview,
              let mainStack = stopRow.superview as? UIStackView,
              let index = mainStack.arrangedSubviews.index(of: stopRow) else { return }

        for label in [musicPlayPeriodTitleLabel, musicPlayPeriodValueLabel] {
            label.font = UIFont.preferredFont(forTextStyle: .body)
            label.adjustsFontForContentSizeCategory = true
            label.numberOfLines = 0
            // The slider announces the title and value itself.
            label.isAccessibilityElement = false
        }
        musicPlayPeriodTitleLabel.text = MusicPlayPeriod.title
        musicPlayPeriodValueLabel.setContentHuggingPriority(.required, for: .horizontal)
        let header = UIStackView(arrangedSubviews: [musicPlayPeriodTitleLabel, musicPlayPeriodValueLabel])
        header.spacing = 10

        MusicPlayPeriod.configure(musicPlayPeriodSlider)
        musicPlayPeriodSlider.addTarget(self, action: #selector(musicPlayPeriodChanged(_:)), for: .valueChanged)

        let section = UIStackView(arrangedSubviews: [header, musicPlayPeriodSlider, MusicPlayPeriod.makeHelpLabel()])
        section.axis = .vertical
        section.spacing = 6
        mainStack.insertArrangedSubview(section, at: index)
        section.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true
    }

    @objc func musicPlayPeriodChanged(_ sender: UISlider) {
        let snapped = MusicPlayPeriod.snapped(sender.value)
        if snapped != sender.value {
            sender.setValue(snapped, animated: false)
        }
        musicPlayPeriodValue = Double(snapped)
        musicPlayPeriodValueLabel.text = MusicPlayPeriod.secondsText(snapped)
    }

    func configureLengthField(_ field: UITextField, name: String) {
        field.keyboardType = .decimalPad
        field.accessibilityLabel = "\(name) in inches"
        field.addTarget(self, action: #selector(lengthFieldEditingDidEnd(_:)), for: .editingDidEnd)
        field.widthAnchor.constraint(greaterThanOrEqualToConstant: 72).isActive = true
    }
    /**
        Defines a toolbar that enables you to pick from options and exit by selecting a done key
    */
    func createToolbar() {
        let toolbar = UIToolbar()
        toolbar.sizeToFit()

        let doneButton = UIBarButtonItem(title: "Done", style: .plain, target: self, action: #selector(self.dismissKeyboard))

        toolbar.setItems([doneButton], animated: false)
        toolbar.isUserInteractionEnabled = true

        // The number pad has no return key, so give it a Done button.
        caneLengthField.inputAccessoryView = toolbar
        sweepRangeField.inputAccessoryView = toolbar
    }

    @objc func dismissKeyboard() {
        view.endEditing(true)
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        // Dispose of any resources that can be recreated.
    }
}


extension GameSettingsViewController: MPMediaPickerControllerDelegate {
    /**
      When song is selected, save the data in the appropriate global variables.
    */
    func mediaPicker(_ mediaPicker: MPMediaPickerController, didPickMediaItems mediaItemCollection: MPMediaItemCollection) {
        myMediaPlayer.setQueue(with: mediaItemCollection)
        selectedSong = mediaItemCollection
        mySong = selectedSong?.items.map { $0.persistentID }
        builtInSongID = nil
        useOtherApp = false
        selectedSongTitle = selectedSong?.items[0].title
        musicTrackPicker.setTitle(selectedSongTitle, for: .normal)
        mediaPicker.dismiss(animated: true, completion: nil)

    }

    func mediaPickerDidCancel(_ mediaPicker: MPMediaPickerController) {
        mediaPicker.dismiss(animated: true, completion: nil)
    }

}
