//
//  ProfileDataView.swift
//  MusicalCaneGame
//
//  Created by occamlab on 12/3/24.
//  Copyright © 2024 occamlab. All rights reserved.
//

import UIKit
import SwiftUI
import Charts
import Foundation

/// Represents a single session's sweep data, target, and tolerance
struct SessionData: Identifiable {
    let id = UUID() // Unique identifier for each session
    let sweepDistances: [Float] // Recorded sweep distances for the session
    let targetDistance: Float // Target distance for sweeps
    let tolerance: Float // Tolerance distance
    var startTime: Date? = nil
    var endTime: Date? = nil

    /// Lower bound for valid sweep distances
    var lowerBound: Float {
        targetDistance - tolerance
    }

    /// Upper bound for valid sweep distances
    var upperBound: Float {
        targetDistance + tolerance
    }

    /// Sweeps shorter than the target range
    var tooNarrowCount: Int { sweepDistances.filter { $0 < lowerBound }.count }
    /// Sweeps within the target range
    var inRangeCount: Int { sweepDistances.filter { $0 >= lowerBound && $0 <= upperBound }.count }
    /// Sweeps wider than the target range
    var tooWideCount: Int { sweepDistances.filter { $0 > upperBound }.count }
}


class ProfileDataViewController: UIViewController {
    
    let profileDataView: UIHostingController<ProfileDataView>
    
    init() {
        let selectedProfile = DBInterface.shared.currentProfile
        profileDataView = UIHostingController(rootView: ProfileDataView(studentName: selectedProfile))
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder decoder: NSCoder) {
        let selectedProfile = DBInterface.shared.currentProfile
        profileDataView = UIHostingController(rootView: ProfileDataView(studentName: selectedProfile))
        super.init(coder: decoder)
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        addChildViewController(profileDataView)
        // Pin to this view's edges so the content resizes with it. A fixed frame
        // kept the storyboard/screen size, which pushed the bottom of the screen
        // (including the Export button) below the visible area.
        let hostedView = profileDataView.view!
        hostedView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hostedView)
        NSLayoutConstraint.activate([
            hostedView.topAnchor.constraint(equalTo: view.topAnchor),
            hostedView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            hostedView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostedView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        profileDataView.didMove(toParentViewController: self)
    }
}

struct NumberPickerView: View {
    @Binding var selectedNumber: Int
    var maxNumber: Int
    var label: String = "Select a session number"
    
    var body: some View {
        VStack {
            Text(label)
                .font(.headline)
            
            Picker(selection: $selectedNumber, label: Text("")) {
                ForEach(1...maxNumber, id: \.self) { number in
                    Text("\(number)").tag(number)
                }
            }
            .pickerStyle(WheelPickerStyle())
        }
        .padding()
    }
}

class ProfileDataModel: ObservableObject {
    let studentName: String
    @Published var sessionData: [SessionData] = []
    @Published var numSessions: Int = 0
    
    init(studentName: String) {
        self.studentName = studentName
    }
    
    func fetchSessions(startDate: Date, endDate: Date) {
        sessionData = []
        DBInterface.shared.fetchSessions(user: studentName, startDate: startDate, endDate: endDate) { sessions in
            var convertedSessions: [SessionData] = []
            for session in sessions {
                convertedSessions.append(
                    SessionData(sweepDistances: session.0, targetDistance: session.1, tolerance: session.2)
                )
            }
            DispatchQueue.main.async {
                self.sessionData = convertedSessions
                self.numSessions = convertedSessions.count
            }
        }
    }
}

struct ProfileDataView: View {
    @State private var showingAlert: Bool = false
    @State private var selectedIndex: Int = 0
    @State private var selectedDate: Date = Date()
    @State private var startDate: Date = Date()
    @State private var endDate: Date = Date()
    @StateObject var dataLoader: ProfileDataModel
    @State private var selectedSession = 1
    @State private var showingExport = false

    
    init(studentName: String) {
        _dataLoader = StateObject(wrappedValue: ProfileDataModel(studentName: studentName))
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Progress Tracking Data")
                        .font(.largeTitle)
                        .bold()
                        .accessibilityAddTraits(.isHeader)
                        .lineLimit(nil)
                    Picker("", selection: $selectedIndex) {
                        Text("History").tag(0)
                        Text("Single Session").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .padding()
                    
                    if selectedIndex == 0 {
                        // History View with Bar Plot
                        VStack(alignment: .leading, spacing: 12) {
                            DatePicker(
                                "Start",
                                selection: $startDate,
                                displayedComponents: [.date]
                            )
                            DatePicker(
                                "End",
                                selection: $endDate,
                                displayedComponents: [.date]
                            )
                        }
                        .padding(.horizontal)
                        
                        Text("Session Overview")
                            .font(.headline)
                            .padding(.top)
                            .lineLimit(nil)
                        
                        BarPlotView(sessionData: dataLoader.sessionData)
                            .frame(height: 300)
                            .padding()
                    } else {
                        // Single Session View with Scatter Plot
                        if dataLoader.numSessions > 0 {
                            NumberPickerView(selectedNumber: $selectedSession, maxNumber: dataLoader.numSessions, label: "Select a session number")
                                .padding(.horizontal)
                        }
                        
                        Text("Sweep Distances")
                            .font(.headline)
                            .padding(.top)
                            .lineLimit(nil)
                        if selectedSession >= 1 && selectedSession <= dataLoader.numSessions {
                            let sessionToGraph = dataLoader.sessionData[selectedSession-1]
                            ScatterPlotView(
                                dataPoints: sessionToGraph.sweepDistances,
                                targetDistance: sessionToGraph.targetDistance,
                                distanceTolerance: sessionToGraph.tolerance
                            )
                            //.frame(height: 300)
                            .padding()
                        } else {
                            Text("No sweeps recorded yet.")
                                .foregroundColor(.gray)
                                .padding()
                        }
                        
                        Button("Delete Session") {
                            showingAlert = true
                        }
                        .padding()
                        .background(Color(.red))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                        .alert(isPresented: $showingAlert) {
                            Alert(
                                title: Text("Are you sure you want to delete this session?"),
                                message: Text("This will permanently this session's data from this profile."),
                                primaryButton: .destructive(Text("Delete")) {
                                    print("Deleting...")
                                    //TODO: Delete session logic goes here
                                },
                                secondaryButton: .cancel()
                            )
                        }
                    }
                    Button("Export PDF…") {
                        showingExport = true
                    }
                    .padding()
                    .sheet(isPresented: $showingExport) {
                        ArcWidthExportView(studentName: dataLoader.studentName,
                                           startDate: startDate,
                                           endDate: endDate)
                    }
                }
                .onChange(of: startDate) { oldValue, newValue in
                    let oneDay: TimeInterval = 60 * 60 * 24 // seconds in a day
                    let calendar = Calendar.current
                    let startOfDay = calendar.startOfDay(for: newValue)
                    let endOfDay = calendar.startOfDay(for: endDate).addingTimeInterval(TimeInterval(oneDay))
                    dataLoader.fetchSessions(startDate: startOfDay, endDate: endOfDay)
                }
                .onChange(of: endDate) { oldValue, newValue in
                    let oneDay: TimeInterval = 60 * 60 * 24 // seconds in a day
                    let calendar = Calendar.current
                    let startOfDay = calendar.startOfDay(for: startDate)
                    let endOfDay = calendar.startOfDay(for: newValue).addingTimeInterval(TimeInterval(oneDay))
                    dataLoader.fetchSessions(startDate: startOfDay, endDate: endOfDay)
                }
                .onAppear() {
                    let oneDay: TimeInterval = 60 * 60 * 24 // seconds in a day
                    let calendar = Calendar.current
                    let startOfDay = calendar.startOfDay(for: startDate)
                    let endOfDay = calendar.startOfDay(for: endDate).addingTimeInterval(TimeInterval(oneDay))
                    dataLoader.fetchSessions(startDate: startOfDay, endDate: endOfDay)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
        }
    }
}



struct BarPlotView: View {
    let sessionData: [SessionData]

    var body: some View {
        Chart {
            ForEach(sessionData.indices, id: \.self) { sessionIndex in
                let session = sessionData[sessionIndex]

                // Calculate underflow, valid, and overflow counts
                let underflow = session.sweepDistances.filter { $0 < session.lowerBound }.count
                let valid = session.sweepDistances.filter { $0 >= session.lowerBound && $0 <= session.upperBound }.count
                let overflow = session.sweepDistances.filter { $0 > session.upperBound }.count

                // Add stacked bars for each category
                BarMark(
                    x: .value("Session", "Session \(sessionIndex + 1)"),
                    y: .value("Underflow", underflow)
                )
                .foregroundStyle(Color.red)

                BarMark(
                    x: .value("Session", "Session \(sessionIndex + 1)"),
                    y: .value("Valid", valid)
                )
                .foregroundStyle(Color.green)

                BarMark(
                    x: .value("Session", "Session \(sessionIndex + 1)"),
                    y: .value("Overflow", overflow)
                )
                .foregroundStyle(Color.blue)
            }
        }
        .chartYAxisLabel("Count", position: .leading)
        .chartXAxisLabel("Session", position: .bottom)
        .padding()
    }
}


struct ScatterPlotView: View {
    let dataPoints: [Float]
    let targetDistance: Float
    let distanceTolerance: Float

    var body: some View {
        Chart {
            let lowerBound = targetDistance - distanceTolerance
            let upperBound = targetDistance + distanceTolerance
            // Scatter points
            ForEach(dataPoints.indices, id: \.self) { index in
                let distance = dataPoints[index]
                
                PointMark(
                    x: .value("Index", index),
                    y: .value("Distance", distance)
                )
                .foregroundStyle(distance >= lowerBound && distance <= upperBound ? Color.green : Color.red)
            }

            // Target line
            RuleMark(y: .value("Target", targetDistance))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [5]))
                .foregroundStyle(.blue)

            // Lower bound line
            RuleMark(y: .value("Lower Bound", lowerBound))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .foregroundStyle(.gray)

            // Upper bound line
            RuleMark(y: .value("Upper Bound", upperBound))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .foregroundStyle(.gray)
        }
        .chartYAxisLabel("Sweep Distance", position: .leading)
        .chartXAxisLabel("Index", position: .bottom)
        .padding()
    }
}


