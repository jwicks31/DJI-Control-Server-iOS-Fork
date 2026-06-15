//
//  DJIControlServerApp.swift
//  DJIControlServer
//
//  SwiftUI application entry point.
//

import SwiftUI

@main
struct DJIControlServerApp: App {

    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView(controller: DroneController.shared)
        }
    }
}
