//
//  AppDelegate.swift
//  DJIControlServer
//
//  Bootstraps the DJI SDK registration and the embedded HTTP server on
//  launch. The DJI SDK's product-connection machinery expects a UIKit app
//  delegate, so SwiftUI's `@main` App bridges to this via
//  `UIApplicationDelegateAdaptor`.
//

import UIKit

class AppDelegate: NSObject, UIApplicationDelegate {

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // Prevent the device sleeping while acting as a control server.
        application.isIdleTimerDisabled = true

        // Register the DJI SDK and start serving requests.
        DroneController.shared.start()
        return true
    }
}
