//
//  DroneController+Camera.swift
//  DJIControlServer
//
//  Camera and gimbal commands. Ported from the Android `cameraControl`
//  routes. DJI's iOS camera API differs slightly from Android; the flat
//  camera modes and media-manager flow used here target Mobile SDK 4.16.
//

import Foundation
import UIKit
import DJISDK

extension DroneController {

    private var camera: DJICamera? { aircraft?.camera }
    private var gimbal: DJIGimbal? { aircraft?.gimbal }

    /// Common availability checks shared by the photo/video endpoints.
    private func cameraAvailabilityError() -> String? {
        if aircraft == nil { return "Drone not Available" }
        if camera == nil { return "Camera not Available" }
        if camera?.mediaManager == nil { return "Media Manager Not Available" }
        if camera?.isFlatCameraModeSupported() == false { return "Only Flat-Camera Mode is supported" }
        return nil
    }

    func captureShot() async -> HTTPResponse {
        if let error = cameraAvailabilityError() {
            return .encode(CommandCompleted(false, error))
        }
        guard let camera = camera else { return .encode(CommandCompleted(false, "Camera not Available")) }

        _ = await awaitCompletion { camera.exitPlayback(completion: $0) }

        if let error = await awaitCompletion({ camera.setFlatMode(.photoSingle, withCompletion: $0) }) {
            return .encode(CommandCompleted(false, "Error in setting flat mode: \(error.localizedDescription)"))
        }
        if let error = await awaitCompletion({ camera.startShootPhoto(completion: $0) }) {
            return .encode(CommandCompleted(false, "Error in taking single shot\(error.localizedDescription)"))
        }
        return .encode(CommandCompleted(true, nil))
    }

    func startVideoRecording() async -> HTTPResponse {
        if let error = cameraAvailabilityError() {
            return .encode(CommandCompleted(false, error))
        }
        guard let camera = camera else { return .encode(CommandCompleted(false, "Camera not Available")) }

        _ = await awaitCompletion { camera.exitPlayback(completion: $0) }

        if let error = await awaitCompletion({ camera.setFlatMode(.videoNormal, withCompletion: $0) }) {
            return .encode(CommandCompleted(false, "Error in setting flat mode: \(error.localizedDescription)"))
        }
        if let error = await awaitCompletion({ camera.startRecordVideo(completion: $0) }) {
            return .encode(CommandCompleted(false, "Error in starting video recording\(error.localizedDescription)"))
        }
        return .encode(CommandCompleted(true, nil))
    }

    func stopVideoRecording() async -> HTTPResponse {
        if let error = cameraAvailabilityError() {
            return .encode(CommandCompleted(false, error))
        }
        guard let camera = camera else { return .encode(CommandCompleted(false, "Camera not Available")) }

        if let error = await awaitCompletion({ camera.stopRecordVideo(completion: $0) }) {
            return .encode(CommandCompleted(false, "Error in stopping video recording\(error.localizedDescription)"))
        }
        return .encode(CommandCompleted(true, nil))
    }

    func capturePanorama() async -> HTTPResponse {
        if let error = cameraAvailabilityError() {
            return .encode(CommandCompleted(false, error))
        }
        guard let camera = camera else { return .encode(CommandCompleted(false, "Camera not Available")) }

        _ = await awaitCompletion { camera.exitPlayback(completion: $0) }

        if let error = await awaitCompletion({ camera.setFlatMode(.photoPanorama, withCompletion: $0) }) {
            return .encode(CommandCompleted(false, "Error in setting flat mode: \(error.localizedDescription)"))
        }
        if let error = await awaitCompletion({ camera.setPhotoPanoramaMode(.panoramaMode3x1, withCompletion: $0) }) {
            return .encode(CommandCompleted(false, "Error in setting Panorama mode: \(error.localizedDescription)"))
        }
        if let error = await awaitCompletion({ camera.startShootPhoto(completion: $0) }) {
            return .encode(CommandCompleted(false, "Error in taking panorama shot: \(error.localizedDescription)"))
        }
        return .encode(CommandCompleted(true, nil))
    }

    func pitchGimbal(angleParam: String?) async -> HTTPResponse {
        // Android negates the supplied angle; non-numeric input defaults to 0.
        let angle: Float = {
            if let s = angleParam, let v = Float(s) { return -v }
            return 0
        }()

        if angle > 0 || angle < -90 {
            return .encode(CommandCompleted(false, "Pitch Angle Must be between 0 and 90 deg"))
        }
        if aircraft == nil { return .encode(CommandCompleted(false, "Drone not Available")) }
        guard let gimbal = gimbal else { return .encode(CommandCompleted(false, "Gimbal not Available")) }

        if let error = await awaitCompletion({ gimbal.setMode(.FPV, withCompletion: $0) }) {
            return .encode(CommandCompleted(false, "Gimbal Mode Error: \(error.localizedDescription)"))
        }

        let rotation = DJIGimbalRotation(
            pitchValue: NSNumber(value: angle),
            rollValue: nil,
            yawValue: nil,
            time: 1.0,
            mode: .absoluteAngle
        )

        if let error = await awaitCompletion({ gimbal.rotate(with: rotation, completion: $0) }) {
            return .encode(CommandCompleted(false, "Gimbal Rotation Error: \(error.localizedDescription)"))
        }
        return .encode(CommandCompleted(true, nil))
    }

    func fetchPreview(indexParam: String?) async -> HTTPResponse {
        // Parse non-negative index, defaulting to 0 on bad input.
        let n: Int = {
            if let s = indexParam, let v = Int(s), v >= 0 { return v }
            return 0
        }()

        if let error = cameraAvailabilityError() {
            return .encode(CommandCompleted(false, error))
        }
        guard let camera = camera, let mediaManager = camera.mediaManager else {
            return .encode(CommandCompleted(false, "Media Manager Not Available"))
        }

        if let error = await awaitCompletion({ camera.exitPlayback(completion: $0) }) {
            return .encode(CommandCompleted(false, "Error in initial Playback mode exit: \(error.localizedDescription)"))
        }
        if let error = await awaitCompletion({ mediaManager.refreshFileList(of: .sdCard, withCompletion: $0) }) {
            return .encode(CommandCompleted(false, "Error in Refreshing File List: \(error.localizedDescription)"))
        }

        guard var mediaFiles = mediaManager.sdCardFileListSnapshot() else {
            return .encode(CommandCompleted(false, "Error in fetching File List Snapshot"))
        }
        if n >= mediaFiles.count {
            return .encode(CommandCompleted(false, "Index \(n) greater than number of images available (\(mediaFiles.count))"))
        }

        mediaFiles.sort { $0.timeCreated > $1.timeCreated }
        let targetFile = mediaFiles[n]

        if targetFile.preview == nil {
            if let error = await awaitCompletion({ targetFile.fetchPreview(completion: $0) }) {
                return .encode(CommandCompleted(false, "Error in fetching preview: \(error.localizedDescription) Target File Name: \(targetFile.fileName)"))
            }
        }

        guard let preview = targetFile.preview else {
            return .encode(CommandCompleted(false, "Preview unavailable for \(targetFile.fileName)"))
        }
        let previewString = bitmapToBase64(preview)

        if let error = await awaitCompletion({ camera.exitPlayback(completion: $0) }) {
            return .encode(CommandCompleted(false, "Error in exiting playback mode: \(error.localizedDescription)"))
        }

        return .encode(DroneState(previewString))
    }

    private func bitmapToBase64(_ image: UIImage) -> String {
        guard let data = image.pngData() else { return "" }
        return data.base64EncodedString()
    }
}
