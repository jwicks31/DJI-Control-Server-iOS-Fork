//
//  ContentView.swift
//  DJIControlServer
//
//  Status screen showing the connected drone, its battery level and the
//  control-server address. This is the SwiftUI equivalent of the Android
//  `activity_main.xml` layout driven by the SDK callbacks.
//

import SwiftUI

struct ContentView: View {

    @ObservedObject var controller: DroneController

    var body: some View {
        ZStack {
            VStack(spacing: 24) {
                Spacer()

                VStack(spacing: 8) {
                    Text("Connected To:")
                        .font(.subheadline)
                    Text(controller.droneName)
                        .font(.title)
                        .fontWeight(.bold)
                        .multilineTextAlignment(.center)
                    Text(controller.batteryText)
                        .font(.headline)
                        .foregroundColor(.secondary)
                }

                VStack(spacing: 8) {
                    Text("Control Server IP:")
                        .font(.subheadline)
                    Text(controller.ipText)
                        .font(.title)
                        .fontWeight(.bold)
                        .monospacedDigit()
                }

                Spacer()
            }
            .padding()

            VStack {
                Spacer()
                HStack {
                    Text(controller.registrationText)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                }
            }
            .padding()
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView(controller: DroneController.shared)
    }
}
