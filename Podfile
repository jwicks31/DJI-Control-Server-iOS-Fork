# Podfile for DJI Control Server (iOS)
#
# The DJI Mobile SDK for iOS is distributed via CocoaPods. After generating
# the Xcode project (see README), run `pod install` and open the generated
# `.xcworkspace`.

platform :ios, '13.0'

target 'DJIControlServer' do
  use_frameworks!

  # DJI Mobile SDK. 4.16.x matches the version used by the original
  # Android project (com.dji:dji-sdk:4.16.1).
  pod 'DJI-SDK-iOS', '~> 4.16'

  # Optional: DJIWidget provides the video feed decoder. Not required by the
  # control server, but commonly paired with the SDK.
  # pod 'DJIWidget', '~> 1.6.6'
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '13.0'
    end
  end
end
