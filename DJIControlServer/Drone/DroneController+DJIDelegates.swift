//
//  DroneController+DJIDelegates.swift
//  DJIControlServer
//
//  DJI SDK manager, flight-controller and battery delegate conformances.
//  Equivalent to the `SDKManagerCallback` overrides and the component
//  callbacks wired up in the Android `MainActivity`.
//

import Foundation
import DJISDK

extension DroneController: DJISDKManagerDelegate {

    func appRegisteredWithError(_ error: Error?) {
        if let error = error {
            DispatchQueue.main.async {
                self.registrationText = "Registration Failed!"
            }
            NSLog("onRegister Failed: \(error.localizedDescription)")
        } else {
            let version = DJISDKManager.sdkVersion()
            DispatchQueue.main.async {
                self.registrationText = "Registered! SDK Version: \(version)"
            }
            // Begin connecting to the aircraft via the remote controller.
            DJISDKManager.startConnectionToProduct()
        }
    }

    func productConnected(_ product: DJIBaseProduct?) {
        bind(product: product)
    }

    func productChanged(_ product: DJIBaseProduct?) {
        bind(product: product)
    }

    func productDisconnected() {
        aircraft?.battery?.delegate = nil
        flightController?.delegate = nil
        aircraft = nil
        latestState = nil
        refreshDroneDetails()
    }

    func componentConnected(withKey key: String?, andIndex index: Int) {}
    func componentDisconnected(withKey key: String?, andIndex index: Int) {}
    func didUpdateDatabaseDownloadProgress(_ progress: Progress) {}

    /// Wires up a freshly connected aircraft: virtual-stick coordinate system,
    /// flight-controller state delegate and battery delegate.
    private func bind(product: DJIBaseProduct?) {
        guard let aircraft = product as? DJIAircraft else {
            self.aircraft = nil
            refreshDroneDetails()
            return
        }

        self.aircraft = aircraft

        // Position commands assume a body-relative coordinate system.
        aircraft.flightController?.rollPitchCoordinateSystem = .body
        aircraft.flightController?.delegate = self
        aircraft.battery?.delegate = self

        refreshDroneDetails()
    }
}

extension DroneController: DJIFlightControllerDelegate {
    func flightController(_ fc: DJIFlightController, didUpdate state: DJIFlightControllerState) {
        latestState = state
    }
}

extension DroneController: DJIBatteryDelegate {
    func battery(_ battery: DJIBattery, didUpdate state: DJIBatteryState) {
        DispatchQueue.main.async {
            self.batteryText = "Battery: \(state.chargeRemainingInPercent)%"
        }
    }
}
